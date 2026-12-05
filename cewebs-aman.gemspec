Gem::Specification.new do |s|
  s.name             = "cewebs-aman"
  s.version          = "2.0.3"
  s.platform         = Gem::Platform::RUBY
  s.license          = "GPL-3.0-or-later"
  s.summary          = "Administration manager of CEWebS"

  s.description      = "Subscribing to services, and configuration of services and the engine."

  s.files            = Dir['{server/**/*,tools/**/*,lib/**/*}'] + %w(LICENSE.GPL Rakefile cewebs-aman.gemspec README.md AUTHORS)
  s.require_path     = 'lib'
  s.extra_rdoc_files = ['README.md']
  s.bindir           = 'tools'
  s.executables      = ['cewebs-aman']
  s.test_files       = Dir['test/tc_*.rb']

  s.required_ruby_version = '>=3.2'

  s.authors          = ['Juergen eTM Mangler']
  s.email            = 'juergen.mangler@gmail.com'
  s.homepage         = 'http://www.cewebs.org'

  s.add_runtime_dependency 'cewebs-servicesbase', '~> 3.0', '>= 3.0.1'
end
