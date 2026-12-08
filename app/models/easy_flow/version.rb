module EasyFlow
  class Version < Lineage::Version
    default_scope { where(record_type: "EasyFlow::Definition") }

    belongs_to :flow, class_name: "EasyFlow::Definition", foreign_key: :record_id

    alias_attribute :flow_id, :record_id

    validates :number, uniqueness: { scope: [ :record_type, :record_id ] }

    before_validation { self.record_type = "EasyFlow::Definition" }

    def flow=(flow)
      self.record = flow
    end

    def definition
      document["definition"]
    end

    def definition=(definition)
      self.document = document.merge("definition" => definition)
    end

    def changes_captured
      document["changes"]
    end

    def changes_captured=(changes)
      self.document = document.merge("changes" => changes)
    end

    def changes
      changes_captured.to_a
    end

    before_update { raise ActiveRecord::ReadOnlyRecord if changed.intersect?(%w[document number record_id]) }
  end
end
