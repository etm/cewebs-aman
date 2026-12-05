require 'rake'
require 'rubygems/package_task'
require 'rake/testtask'

Rake::TestTask.new do |t|
  t.test_files = FileList['./test/tc_*.rb']
  t.warning = false
end

spec = eval(File.read('cewebs-aman.gemspec'))
Gem::PackageTask.new(spec) do |pkg|
  FileUtils.mkdir 'pkg' rescue nil
  FileUtils.rm_rf Dir.glob('pkg/*')
  FileUtils.ln_sf "#{pkg.name}.gem", "pkg/#{spec.name}.gem"
end

task :default => :gem

task :push => :gem do |r|
  sh "gem push pkg/#{spec.name}.gem"
end

task :install => :gem do |r|
  sh "gem install pkg/#{spec.name}.gem"
end
