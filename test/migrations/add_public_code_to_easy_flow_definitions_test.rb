require "test_helper"
require EasyFlow::Engine.root.join("db/migrate/20261012210000_add_public_code_to_easy_flow_definitions").to_s

module EasyFlow
  class AddPublicCodeToEasyFlowDefinitionsTest < ActiveSupport::TestCase
    def migrate(direction)
      ActiveRecord::Migration.suppress_messages { AddPublicCodeToEasyFlowDefinitions.new.public_send(direction) }
      Definition.reset_column_information
    end

    teardown do
      migrate(:up) unless Definition.column_names.include?("public_code")
    end

    test "every flow made before the release is given its own code" do
      migrate(:down)
      flows = 2.times.map { |time| Definition.create!(host: "dummy", slug: "old-#{time}") }

      migrate(:up)

      assert_equal 2, flows.map { |record| record.reload.public_code }.grep(/\A[a-zA-Z0-9]{24}\z/).uniq.size
    end
  end
end
