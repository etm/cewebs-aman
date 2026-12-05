# Please see the LICENSE.GPL file for copyright and distribution information
module AMan
  # somebody changed its own configuration
  class DoNotification < Riddl::Implementation
    include CEWebS::Respond

    def response #{{{
      respond do
        key = @h['CEWEBS_KEY'].to_s
        raise CEWebS::Error.new('not allowed',403) unless CEWebS::key?(key)
        operation, path, xml = @p.map { |e| e.value.to_s.dup.force_encoding('UTF-8') }
        operation = 'treeAdd' if operation == 'treeAddDynamic'
        if AMan::engine?(key)
          engine, target = key, 'Engine'
        else
          engine = Dir.glob(CEWebS::data('*','Services',"#{key}.xml")).map { |f| File.basename(File.dirname(f,2)) }.first
          target = key
        end
        raise CEWebS::Error.new('not allowed',403) if engine.nil?
        place = [target,'Shared'].lazy.filter_map { |t| p = (Place.new(engine,t) rescue nil); p if p && p.part(@r[0]) }.first
        raise CEWebS::Error.new('part not known',404) if place.nil?
        place.change(@r[0],operation,path,xml,key)
        []
      end
    end #}}}
  end

  def self::notification #{{{
    Proc.new do
      on resource do
        run DoNotification if put 'change'
      end
    end
  end #}}}
end
