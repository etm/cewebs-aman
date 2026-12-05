# Please see the LICENSE.GPL file for copyright and distribution information
module AMan
  # Layout of the data directory
  #   services.xml                      available services
  #   partnerkeys.xml                   who is allowed to register an engine
  #   Default/                          template for new engines
  #   {engine}/Services.xml             services of an engine
  #   {engine}/{Engine|Shared}.xml      parts, configuration in the directory with the same name
  #   {engine}/Services/{service}.xml

  def self::engine?(key)
    CEWebS::key?(key) && File.directory?(CEWebS::data(key))
  end

  # parts of the configuration that belong to an engine, a service, or are shared
  class Place
    attr_reader :engine, :target, :services

    def initialize(engine,target,services=nil) #{{{
      @engine   = engine
      @target   = target.to_s
      @services = services.nil? ? CEWebS::key?(@target) : services
      raise CEWebS::Error.new('not known',404) unless AMan::engine?(engine) && (CEWebS::key?(@target) || %w{Engine Shared}.include?(@target))
      raise CEWebS::Error.new('not known',404) unless File.exist?(index)
    end #}}}

    def directory; CEWebS::data(@engine,@services ? 'Services' : '',@target); end
    def index;     directory + '.xml'; end

    def file(part,type='xml') #{{{
      raise CEWebS::Error.new('part not known',404) unless part.to_s =~ /\A[\w:][\w:.\-]*\z/ && File.exist?(File.join(directory,"#{part}.xml"))
      File.join(directory,"#{part}.#{type}")
    end #}}}

    def parts; XML::Smart.open(index).find('/parts/part'); end
    def part(id); parts.find { |e| e.attributes['id'] == id }; end

    def title #{{{
      return @target unless @services
      XML::Smart.open(CEWebS::data(@engine,'Services.xml')).sfind("/services/service[@key='#{@target}']")
    end #}}}

    # files that can be used by references in schemas
    def helper_files #{{{
      ret = parts.to_h { |e| [e.attributes['id'],file(e.attributes['id'])] }
      if @target != 'Shared' && File.exist?(CEWebS::data(@engine,'Shared.xml'))
        shared = Place.new(@engine,'Shared')
        shared.parts.each do |e|
          ret[e.attributes['id']] ||= shared.file(e.attributes['id']) if e.find('who').any? { |w| w.to_s == @target }
        end
      end
      ret
    end #}}}

    # [url,key] of everybody who uses a part
    def remotes(part) #{{{
      whos = @target == 'Shared' ? part(part).find('who').map(&:to_s) : [@target]
      whos.filter_map { |who| Place::remote(@engine,who) }
    end #}}}
    def self::remote(engine,who) #{{{
      tdoc = XML::Smart.open(CEWebS::data(engine,'Services.xml'))
      return [tdoc.find('string(/services/@engine)'),engine] if who == 'Engine'
      ser = tdoc.find("/services/service[@key='#{who}']").first or return nil
      url = XML::Smart.open(CEWebS::data('services.xml')).sfind("/services/service[@id='#{ser.attributes['id']}']/administration")
      ["#{url.sub(/\/+\z/,'')}/#{ser.attributes['instance']}",who]
    end #}}}

    # Changes a part everywhere, returns the xml that has been used.
    # except is the key of somebody who already knows.
    def change(part,operation,path,xml='',except=nil) #{{{
      fname = file(part)
      xml = CEWebS::Password::protect(operation,path,xml) if part == 'persons'
      all = remotes(part).reject { |_,key| key == except }
      failed = []
      all.each do |url,key|
        begin
          res = CEWebS::Remote.new(url,key).call(:put,"parts/#{part}",[['operation',operation],['path',path],['xml',xml]])[1]
          if operation == 'treeAddDynamic'
            xml = CEWebS::Messages::parse_list(res)[0][:xml]
            operation = 'treeAdd'
          end
        rescue => e
          puts "#{url}: #{e.message}"
          failed << e
        end
      end
      # the copy must not differ from what everybody else uses
      raise CEWebS::Error.new("Configuration not changed: #{failed.first.message}",502) if failed.any? && failed.length == all.length
      CEWebS::Configuration::apply(fname,operation,path,xml)
      xml
    end #}}}

    # copy the configuration of somebody. Shared parts that already exist are sent instead.
    def self::sync(engine,who) #{{{
      url, key = remote(engine,who)
      remote = CEWebS::Remote.new(url,key)
      own = who == 'Engine' ? 'Engine' : File.join('Services',who)
      remote.list('parts').each do |p|
        raise CEWebS::Error.new('invalid part',502) unless p[:identifier] =~ /\A[\w:][\w:.\-]*\z/
        target = CEWebS::data(engine,p[:share].to_s == '' ? own : 'Shared')
        fname  = File.join(target,p[:identifier])
        FileUtils.mkdir_p(target)
        if File.exist?(fname + '.xml')
          remote.call(:put,"parts/#{p[:identifier]}",[['operation','treeReplace'],['path','/*'],['xml',XML::Smart.open(fname + '.xml').root.dump]])
        else
          File.write(fname + '.xml',p[:xml])
          File.write(fname + '.rng',p[:schema])
        end
        XML::Smart.modify(target + '.xml','<parts/>') do |doc|
          part = doc.find("/parts/part[@id='#{p[:identifier]}']").first
          if part.nil?
            part = doc.root.add('part',{ 'id' => p[:identifier], 'share' => p[:share].to_s })
            XML::Smart.string("<d>#{p[:description]}</d>").find('/d/*').each { |d| part.add(d) }
          end
          part.add('who',who) if p[:share].to_s != '' && part.find('who').none? { |w| w.to_s == who }
        end
      end
    end #}}}
  end
end
