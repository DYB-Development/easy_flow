require "test_helper"

module EasyFlow
  class VersionTest < ActiveSupport::TestCase
    test "a flow's saved version is kept in lineage's versions table" do
      flow = Definition.create!(host: "dummy", slug: "demo")

      version = flow.definition_versions.create!(number: 1, definition: { "slug" => "demo" })

      assert_equal [ [ "EasyFlow::Definition", flow.id, 1 ] ], Lineage::Version.where(id: version.id).pluck(:record_type, :record_id, :number)
    end

    test "is valid when another record type's version with the same record id already has that number" do
      flow = Definition.create!(host: "dummy", slug: "demo")
      Lineage::Version.insert_all([ { record_type: "Customer", record_id: flow.id, public_code: "other", number: 1, document: {}, shape: 1, status: "draft", created_at: Time.current, updated_at: Time.current } ])

      version = flow.definition_versions.build(number: 1, definition: { "slug" => "demo" })

      assert version.valid?
    end

    test "is invalid when the flow already has that version number" do
      flow = Definition.create!(host: "dummy", slug: "demo")
      flow.definition_versions.create!(number: 1, definition: { "slug" => "demo" })

      duplicate = flow.definition_versions.build(number: 1, definition: { "slug" => "demo" })

      assert_not duplicate.valid?
    end

    test "is valid when a different flow already has that version number" do
      Definition.create!(host: "dummy", slug: "taken").definition_versions.create!(number: 1, definition: { "slug" => "taken" })
      flow = Definition.create!(host: "dummy", slug: "demo")

      version = flow.definition_versions.build(number: 1, definition: { "slug" => "demo" })

      assert version.valid?
    end

    test "refuses to be updated once persisted" do
      flow = Definition.create!(host: "dummy", slug: "demo")
      version = flow.definition_versions.create!(number: 1, definition: { "slug" => "demo" })

      assert_raises(ActiveRecord::ReadOnlyRecord) { version.update!(definition: { "slug" => "rewritten" }) }
    end

    test "a version that has been created but never published is a draft" do
      flow = Definition.create!(host: "dummy", slug: "demo")

      version = flow.definition_versions.create!(number: 1, definition: { "slug" => "demo" })

      assert_predicate version, :draft?
    end

    test "its status may change" do
      version = Definition.create!(host: "dummy", slug: "demo").definition_versions.create!(number: 1, definition: { "slug" => "demo" })

      version.update!(status: :live)

      assert_predicate version.reload, :live?
    end
  end
end
