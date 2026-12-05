# Please see the LICENSE.GPL file for copyright and distribution information
module AMan
  class DoRepository < Riddl::Implementation
    include CEWebS::Respond

    def response #{{{
      respond do
        key = @h['CEWEBS_KEY'].to_s
        operation = @a[0]
        raise CEWebS::Error.new('not allowed',403) unless operation == :register || AMan::engine?(key)
        language = @h['CEWEBS_LANGUAGE'].to_s.split(',')
        Place::catch_up
        ret = case operation
          when :register;    register(@p[0].value.to_s.strip,@p[1].value.to_s)
          when :location;    location(key,@p[0].value.to_s)
          when :available;   available(language)
          when :service;     service(key,@p[0].value.to_i,@p[1].value.to_s.dup.force_encoding('UTF-8'))
          when :rename;      rename(key,known(key,@r[1]),@p[0].value.to_s.dup.force_encoding('UTF-8'))
          when :unregister;  unregister(key,known(key,@r[1]))
          when :entrypoints; entrypoints(key,known(key,@r[1]),language)
          when :reports;     reports(key,known(key,@r[1]))
          when :shared;      shared(key,language)
        end
        ret.nil? ? [] : xml(:list,ret)
      end
    end #}}}

    private

    def known(key,service) #{{{
      ret = CEWebS::key?(service) && XML::Smart.open(CEWebS::data(key,'Services.xml')).find("/services/service[@key='#{service}']").first
      ret || raise(CEWebS::Error.new('service not known',404))
    end #}}}
    def details(id) #{{{
      XML::Smart.open(CEWebS::data('services.xml')).find("/services/service[@id='#{id.to_i}']").first || raise(CEWebS::Error.new('service not known',404))
    end #}}}
    def url(link) #{{{
      raise CEWebS::Error.new('invalid link',400) unless link =~ /\Ahttps?:\/\//
      link
    end #}}}

    def register(key,link) #{{{
      partner = XML::Smart.open(CEWebS::data('partnerkeys.xml')).find('/keys/key').any? { |k| k.to_s == key }
      raise CEWebS::Error.new('not allowed',403) unless partner && key != ''
      url(link)
      name = CEWebS::key
      FileUtils.cp_r(CEWebS::data('Default'),CEWebS::data(name))
      XML::Smart.modify(CEWebS::data(name,'Services.xml')) do |doc|
        doc.root.attributes['engine'] = link
      end
      # the engine does not know its key yet, so it is asked when it calls back with location
      [{ :key => name }]
    end #}}}

    def location(key,link) #{{{
      url(link)
      XML::Smart.modify(CEWebS::data(key,'Services.xml')) do |doc|
        doc.root.attributes['engine'] = link
      end
      Place::sync(key,'Engine') unless File.exist?(CEWebS::data(key,'Engine.xml'))
      nil
    end #}}}

    def available(language) #{{{
      XML::Smart.open(CEWebS::data('services.xml')).find("/services/service[@visible='true']").map do |s|
        d = s.lfind('description',language)
        { :id => s.attributes['id'], :name => d.sfind('name'), :details => d.sfind('details') }
      end
    end #}}}

    def service(key,id,comment) #{{{
      node = details(id)
      ukey = CEWebS::key
      engine = XML::Smart.open(CEWebS::data(key,'Services.xml')).find('string(/services/@engine)')
      created = CEWebS::Remote.new(node.sfind('administration'),ukey).call(:post,'',[
        ['authentication',node.sfind('authentication')],
        ['key',ukey],
        ['description',"#{engine}: #{comment}"]
      ])[1]
      instance = CEWebS::Messages::parse_list(created)[0][:instance]
      XML::Smart.modify(CEWebS::data(key,'Services.xml')) do |doc|
        doc.root.add('service',comment,{ 'id' => id, 'key' => ukey, 'instance' => instance })
      end
      Place::sync(key,ukey)
      [{ :delivery => node.sfind('delivery'), :instance => instance, :key => ukey, :identifier => node.sfind('identifier') }]
    end #}}}

    def rename(key,ser,comment) #{{{
      XML::Smart.modify(CEWebS::data(key,'Services.xml')) do |doc|
        doc.find("/services/service[@key='#{ser.attributes['key']}']").first.text = comment
      end
      nil
    end #}}}

    def unregister(key,ser) #{{{
      service = ser.attributes['key']
      remote = Place::remote(key,service)
      XML::Smart.modify(CEWebS::data(key,'Services.xml')) do |doc|
        doc.find("/services/service[@key='#{service}']").delete_all!
      end
      XML::Smart.modify(CEWebS::data(key,'Shared.xml'),'<parts/>') do |doc|
        doc.find("/parts/part/who[.='#{service}']").delete_all!
        obsolete = doc.find('/parts/part[not(who)]')
        obsolete.each do |ele|
          FileUtils.rm_f(Dir.glob(CEWebS::data(key,'Shared',"#{ele.attributes['id']}.*")))
        end
        obsolete.delete_all!
      end
      FileUtils.rm_rf(CEWebS::data(key,'Services',service))
      FileUtils.rm_f(CEWebS::data(key,'Services',service + '.xml'))
      begin
        CEWebS::Remote.new(*remote).call(:delete)
      rescue CEWebS::Error => e
        # the engine also has to forget the service, otherwise nobody can remove it
        File.write(CEWebS::data('notdeleted.log'),"#{Time.now.iso8601} #{remote[0]}: #{e.message}\n",:mode => 'a')
      end
      nil
    end #}}}

    def entrypoints(key,ser,language) #{{{
      url, ukey = Place::remote(key,ser.attributes['key'])
      CEWebS::Remote.new(url,ukey,:language => language).list('entrypoints')
    end #}}}

    def reports(key,ser) #{{{
      [{ :available => details(ser.attributes['id']).sfind('report') != '' }]
    end #}}}

    def shared(key,language) #{{{
      return [] unless File.exist?(CEWebS::data(key,'Shared.xml'))
      Place.new(key,'Shared').parts.map do |e|
        s = e.lfind('description',language)
        { :id => e.attributes['id'], :short => s.sfind('short'), :long => s.sfind('long') }
      end
    end #}}}
  end

  def self::repository #{{{
    Proc.new do
      run DoRepository, :register if post 'register'
      run DoRepository, :location if put 'location'
      on resource 'available' do
        run DoRepository, :available if get 'key'
      end
      on resource 'services' do
        run DoRepository, :service if post 'service'
        on resource do
          run DoRepository, :rename if put 'rename'
          run DoRepository, :unregister if delete 'key'
          on resource 'entrypoints' do
            run DoRepository, :entrypoints if get 'key'
          end
          on resource 'reports' do
            run DoRepository, :reports if get 'key'
          end
        end
      end
      on resource 'shared' do
        run DoRepository, :shared if get 'key'
      end
    end
  end #}}}
end
