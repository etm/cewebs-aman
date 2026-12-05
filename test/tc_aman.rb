require 'minitest/autorun'
require 'tmpdir'
require_relative '../lib/cewebs-aman/implementation'

# answers instead of the engine and the services
module FakeRemote
  DOWN  = []
  CALLS = []
  def call(method,path='',parameters=[],headers={})
    key = @headers['CEWEBS-KEY']
    raise CEWebS::Remote::Unavailable.new('not reachable',502) if DOWN.include?(key)
    CALLS << [key,method,path,parameters.to_h]
    [200,'',{}]
  end
end
CEWebS::Remote.prepend FakeRemote

class TestAMan < Minitest::Test
  ENGINE  = 'a' * 32
  SERVICE = 'b' * 32
  SCHEMA  = <<~END
    <element name="names" cewebs:uiversion="1.2" datatypeLibrary="http://www.w3.org/2001/XMLSchema-datatypes" xmlns="http://relaxng.org/ns/structure/1.0" xmlns:cewebs="http://www.cewebs.org">
      <cewebs:ui><cewebs:heading>Names</cewebs:heading></cewebs:ui>
      <zeroOrMore>
        <cewebs:ui><cewebs:list><cewebs:column label="Name">@id</cewebs:column></cewebs:list></cewebs:ui>
        <element name="name">
          <cewebs:ui><cewebs:heading>Name</cewebs:heading></cewebs:ui>
          <attribute name="id"><cewebs:ui><cewebs:label>Value:</cewebs:label><cewebs:unique/></cewebs:ui><data type="string"/></attribute>
        </element>
      </zeroOrMore>
    </element>
  END

  def setup
    @dir = Dir.mktmpdir
    CEWebS::data_dir = @dir
    FakeRemote::DOWN.clear
    FakeRemote::CALLS.clear
    FileUtils.cp(File.join(__dir__,'..','server','data','strings.xml'),@dir)
    write 'services.xml', '<services><service id="1"><administration>http://s/administration</administration></service></services>'
    write "#{ENGINE}/Services.xml", %(<services engine="http://e"><service id="1" key="#{SERVICE}" instance="7">Wiki</service></services>)
    write "#{ENGINE}/Services/#{SERVICE}.xml", '<parts/>'
    write "#{ENGINE}/Shared.xml", %(<parts><part id="names" share="x"><description><short>Names</short></description><who>Engine</who><who>#{SERVICE}</who></part></parts>)
    write "#{ENGINE}/Shared/names.xml", '<names><name id="old"/></names>'
    write "#{ENGINE}/Shared/names.rng", SCHEMA
    @place = AMan::Place.new(ENGINE,'Shared')
  end
  # nothing may run in the background when the directory is removed
  def teardown
    AMan::Place.instance_variable_get(:@catch_up)&.kill&.join
    FileUtils.rm_rf(@dir)
  end

  def write(name,text)
    FileUtils.mkdir_p(File.dirname(File.join(@dir,name)))
    File.write(File.join(@dir,name),text)
  end
  def id; XML::Smart.open(@place.file('names')).find('string(/names/name/@id)'); end
  def change(except=nil) @place.change('names','valueReplace','/names/name/@id','new',except); end

  def test_service_down
    FakeRemote::DOWN << SERVICE
    change
    assert_equal 'new', id
    assert_equal [SERVICE], @place.pending('names')
    FakeRemote::DOWN.clear
    AMan::Place.resend
    assert_empty @place.pending('names')
    key, _, path, parameters = FakeRemote::CALLS.last
    assert_equal [SERVICE,'parts/names','treeReplace'], [key,path,parameters['operation']]
    assert_includes parameters['xml'], 'id="new"'
  end

  def test_resent_in_background
    FakeRemote::DOWN << SERVICE
    change
    AMan::Place.instance_variable_get(:@catch_up).kill.join
    FakeRemote::DOWN.clear
    AMan::Place.catch_up(0.01)
    AMan::Place.instance_variable_get(:@catch_up).join(5)
    assert_empty @place.pending('names')
  end

  def test_engine_already_changed
    FakeRemote::DOWN << SERVICE
    change(ENGINE)
    assert_equal 'new', id
    assert_equal [SERVICE], @place.pending('names')
  end

  def test_everybody_down
    FakeRemote::DOWN.push(ENGINE,SERVICE)
    assert_raises(CEWebS::Error) { change }
    assert_equal 'old', id
    assert_empty @place.pending('names')
  end

  def test_unregister
    FakeRemote::DOWN << SERVICE
    service = XML::Smart.open(CEWebS::data(ENGINE,'Services.xml')).find('/services/service').first
    AMan::DoRepository.allocate.send(:unregister,ENGINE,service)
    assert_empty XML::Smart.open(CEWebS::data(ENGINE,'Services.xml')).find('/services/service')
    assert_includes File.read(CEWebS::data('notdeleted.log')), 'http://s/administration/7'
  end

  def request(command,parameters)
    paras = { 't' => 'Shared', 'part' => 'names' }.merge(parameters).map { |k,v| Riddl::Parameter::Simple.new(k,v) }
    CEWebS::Request.new({ 'CEWEBS_KEY' => ENGINE, 'CEWEBS_LANGUAGE' => 'en' },paras,'0',command)
  end

  def test_names
    ["O'Neill",'Say "hi"','a [b','a ] b',%q{both " and '}].each do |name|
      XML::Smart.modify(@place.file('names')) { |doc| doc.find('/names/name').first.attributes['id'] = name }
      assert_includes AMan::Delivery.new.document(request('gui',{})).content, 'edit_child', name
      id = "[@id=#{CEWebS::Configuration::literal(name)}]"
      page = AMan::Delivery.new.document(request('gui','path' => ['names/name'].pack('m0'),'id' => [id].pack('m0')))
      assert_includes page.content, 'Value:', name
    end
  end

  def test_source_error
    original = XML::Smart.open(@place.file('names')).root.dump
    page = AMan::Delivery.new.document(request('sourcesave','source' => '<names><mine</names>','original' => [original].pack('m0')))
    assert_includes page.content, 'not well-formed'
    assert_includes page.content, '&lt;mine'
    assert_includes page.content, [original].pack('m0')
    assert_equal 'old', id
  end
end
