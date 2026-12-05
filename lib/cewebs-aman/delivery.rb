# Please see the LICENSE.GPL file for copyright and distribution information
require 'digest/md5'
require 'open3'

module AMan
  # Everything below is called by the engine on behalf of an administrator. The key
  # is the key of the engine.
  class Delivery < CEWebS::Delivery
    def authorized?(r); AMan::engine?(r.key); end
    def changes; %w{add delete sourcesave edit new sort}; end

    def prepare(r) #{{{
      Place::catch_up
      case r.command
        when 'show'
          pars = r.parameters.map { |p| "_#{p.name}=#{p.raw}" }.join
          CEWebS::Prepare.new(:cachekey => Digest::MD5.hexdigest("show#{pars}_#{r.language.join(',')}"), :authenticate => true)
        when 'gui', 'delete', 'add', 'more', 'source', 'sourcesave'
          CEWebS::Prepare.new(:cachekey => '', :authenticate => true)
        else
          unknown(r)
      end
    end #}}}

    def document(r) #{{{
      c = Context.new(r)
      case r.command
        when 'show';       show(r,c)
        when 'gui';        gui(r,c)
        when 'more';       more(r,c)
        when 'add';        add(r,c)
        when 'delete'
          c.place.change(c.part,'treeDelete',r.decode('del').to_s)
          redirect(c.url('gui'))
        when 'source';     source(r,c)
        when 'sourcesave'; sourcesave(r,c)
        else unknown(r)
      end
    end #}}}

    def chunk(r) #{{{
      c = Context.new(r)
      set = r.decode('set').to_s
      value = r.raw('value')&.delete("\r")
      ret = case r.command
        when 'delete'
          c.place.change(c.part,'valueDelete',c.path + c.id + set)
          ''
        when 'edit', 'new'
          operation = r.command.to_sym
          if value.nil?
            c.gui.render([:set_form,operation,set])
          else
            gui = c.gui
            c.place.change(c.part,operation == :new ? 'valueAdd' : 'valueReplace',c.path + c.id + set,value)
            gui.set_value(operation,set,value)
          end
        when 'sort'
          order = r.raw('set').to_s.split(';').map { |e| CGI.unescape(e).unpack1('m').force_encoding('UTF-8') }
          xml = CEWebS::Configuration::sort(c.place.file(c.part),c.path + c.id,order)
          c.place.change(c.part,'treeReplace',c.path + c.id,xml) if xml
          ''
        else unknown(r)
      end
      CEWebS::File_.new(:content => ret, :mime => 'text/plain; charset=utf-8')
    end #}}}

    private

    def redirect(url)
      CEWebS::Document.new(:headers => [{ :name => 'Location', :value => url.gsub('&amp;','&') }])
    end

    def show(r,c) #{{{
      modified = r.newer(CEWebS::data('strings.xml'),CEWebS::data('services.xml'),CEWebS::data(r.key,'Services.xml'),c.place.index) or return nil
      CEWebS::Document.new(
        :content => ShowView.new(r,c).render(:document),
        :modified => modified,
        :breadcrumbs => c.breadcrumbs
      )
    end #}}}

    def gui(r,c) #{{{
      access = [{ :href => c.url('source'), :text => c.strings.sfind('source') }]
      if c.path =~ /.\//
        back   = CEWebS::Configuration::parent(c.path)
        backid = back[/#{CEWebS::Configuration::PREDICATE}\z/].to_s
        back   = back.delete_suffix(backid)
        access.unshift({ :href => c.url('gui',:path => back,:id => backid), :text => c.strings.sfind('back') })
        access.unshift({ :href => c.url('add'), :text => c.strings.sfind('newentry') })
      end
      CEWebS::Document.new(
        :content => c.gui.render(:to_ui,:script),
        :js => 'jquery',
        :breadcrumbs => c.breadcrumbs,
        :access => access
      )
    end #}}}

    def more(r,c) #{{{
      criteria = nil
      if r.parameter('search')
        criteria = r.parameters.filter_map { |p| [$1.to_i,p.raw] if p.name =~ /\Aspath_(\d+)\z/ }.sort.map do |i,path|
          [path,r.raw("svalue_#{i}").to_s]
        end
      end
      CEWebS::Document.new(
        :content => c.gui.render([:to_more,r.user.delete("'"),c.place.file(c.part,'search.xml'),criteria],:script),
        :js => 'jquery',
        :breadcrumbs => c.breadcrumbs,
        :access => [{ :href => c.url('gui',:path => r.decode('rpath').to_s,:id => r.decode('rid').to_s), :text => c.strings.sfind('back') }]
      )
    end #}}}

    def add(r,c) #{{{
      gui = c.gui
      xml = c.place.change(c.part,'treeAddDynamic',gui.path_pos)
      if r.parameter('optional')
        # don't show the new element, but where it belongs to
        path = CEWebS::Configuration::parent(c.path)
        redirect(c.url('gui',:path => path.sub(/#{CEWebS::Configuration::PREDICATE}\z/,''),:id => c.id))
      else
        gui.new_part(xml) unless xml == ''
        redirect(c.url('gui',:id => gui.id))
      end
    end #}}}

    # after an error the text of the user is shown again
    def source(r,c,error=nil) #{{{
      CEWebS::Document.new(
        :content => SourceView.new(r,c,error).render(:document),
        :breadcrumbs => c.breadcrumbs,
        :access => [{ :href => c.url('gui'), :text => c.strings.sfind('back') }]
      )
    end #}}}

    def sourcesave(r,c) #{{{
      path = (c.path == '/' ? '/*' : c.path) + c.id
      source = r.raw('source').to_s.delete("\r")
      doc = XML::Smart.open(c.place.file(c.part))
      src = doc.find(path).first
      error = nil
      begin
        new = XML::Smart.string(source).root
      rescue
        new = nil
      end
      if src.nil? || src.dump != r.decode('original')
        error = 'meanwhile'
      elsif new.nil?
        error = 'wellformed'
      else
        src.replace_by(new)
        _, _, status = Open3.capture3('xmllint','--noout','--relaxng',c.place.file(c.part,'rng'),'-',:stdin_data => doc.root.dump)
        error = 'schema' unless status.success?
      end
      return source(r,c,error) if error
      c.place.change(c.part,'treeReplace',path,source)
      redirect(c.url('gui'))
    end #}}}
  end

  # what a request is about
  class Context
    attr_reader :place, :part, :path, :id

    def initialize(r) #{{{
      @r     = r
      @place = Place.new(r.key,r.raw('t'),r.raw('s') == 'Services')
      @part  = r.raw('part').to_s
      @path  = r.decode('path').to_s
      @path  = '/' if @path == '' || @path == '/*'
      @id    = r.decode('id').to_s
    end #}}}

    def strings #{{{
      @strings ||= XML::Smart.open(CEWebS::data('strings.xml')).lfind('/strings/strings',@r.language)
    end #}}}

    def base(mode,command,part=true) #{{{
      CEWebS::View::link(mode,command,{ :t => @place.target, :s => @place.services ? 'Services' : nil, :part => part ? @part : nil })
    end #}}}
    def url(command,path: @path,id: @id) #{{{
      base('document',command) + "&amp;CEWebS_path=#{RelaxNGUI::path_to_send(path)}&amp;CEWebS_id=#{RelaxNGUI::path_to_send(id)}"
    end #}}}

    def gui #{{{
      RelaxNGUI.new(
        @place.file(@part),
        @place.file(@part,'rng'),
        @place.helper_files,
        strings,
        @id,
        {
          :more_list    => base('document','more'),
          :edit_child   => base('document','gui'),
          :add_child    => base('document','add'),
          :delete_child => base('document','delete'),
          :edit_value   => base('chunk','edit'),
          :new_value    => base('chunk','new'),
          :delete_value => base('chunk','delete'),
          :sort_values  => base('chunk','sort')
        },
        @path,
        @r.language
      )
    end #}}}

    def breadcrumbs #{{{
      ret = [{ :href => base('document','show',false), :text => @place.title }]
      node = @part == '' ? nil : @place.part(@part)
      ret << { :href => base('document','gui'), :text => node.lfind('description',@r.language).sfind('short') } if node
      ret
    end #}}}
  end

  class ShowView < CEWebS::View
    def initialize(r,c); @r = r; @c = c; end

    def document #{{{
      ul_ do
        @c.place.parts.each do |e|
          next unless e.attributes['share'].to_s == '' || @c.place.target == 'Shared'
          s = e.lfind('description',@r.language)
          li_ do
            div_ do
              a_ s.sfind('short'), :href => @c.base('document','gui') + "&amp;CEWebS_part=#{e.attributes['id']}"
            end
            div_ s.sfind('long')
          end
        end
        nil
      end
    end #}}}
  end

  class SourceView < CEWebS::View
    def initialize(r,c,error); @r = r; @c = c; @error = error; end

    def document #{{{
      if @error
        src, original = @r.raw('source').to_s, @r.decode('original').to_s
      else
        src = XML::Smart.open(@c.place.file(@c.part)).find((@c.path == '/' ? '/*' : @c.path) + @c.id).first
        src = original = src ? src.dump : ''
      end
      div_ :id => 'icontent' do
        div_ @c.strings.sfind(@error ? "source_error_#{@error}" : 'source_edit'), :class => 'border margin-bottom-big'
        form_ :method => 'post', :action => @c.url('sourcesave') do
          input_ :type => 'hidden', :name => 'CEWebS_original', :value => [original].pack('m0')
          textarea_ src, :id => 'CEWebS_source', :name => 'CEWebS_source', :rows => '30', :cols => '40', :class => 'size-max'
          div_ :class => 'margin-top-big' do
            input_ :type => 'submit', :value => @c.strings.sfind('set')
            space_
            input_ :type => 'reset', :value => @c.strings.sfind('reset')
          end
        end
      end
    end #}}}
  end
end
