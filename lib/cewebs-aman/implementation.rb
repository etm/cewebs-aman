# Please see the LICENSE.GPL file for copyright and distribution information
require 'cewebs-servicesbase/service'
require_relative 'helpers/relaxngui_1_2'
require_relative 'helpers/place'
require_relative 'delivery'
require_relative 'repository'
require_relative 'notification'

module AMan
  SERVER = CEWebS::declaration(File.join(__dir__,'implementation.xml'))

  def self::implementation(opts) #{{{
    CEWebS::data_dir = File.expand_path(opts[:data_dir] || 'data',opts[:basepath])

    Proc.new do
      interface 'delivery', &CEWebS::delivery(AMan::Delivery.new)
      interface 'repository', &AMan::repository
      interface 'notification', &AMan::notification
    end
  end #}}}
end
