module EasyFlow
  VisitKey = Data.define(:step, :item, :visit, :pass) do
    def self.parse(key)
      step, *rest = key.to_s.split("@")
      item = rest.shift.delete_prefix("item").to_i if rest.first.to_s.start_with?("item")
      pass = rest.shift.delete_prefix("pass").to_i if rest.first.to_s.start_with?("pass")
      new(step: step, item: item, visit: (rest.first || 1).to_i, pass: pass || 1)
    end

    def self.latest_values(state)
      latest = {}
      state.each_key do |key|
        step, visit, written = parts_of(key)
        latest[step] = [ visit, written ] if step && !(latest[step] && latest[step].first >= visit)
      end
      latest.transform_values { |(_visit, written)| state[written] }
    end

    def self.parts_of(key)
      step, number = key.to_s.split("@", 2)
      return [ step, 1, key.to_s ] unless number
      return [ step, number.to_i, key.to_s ] if number.match?(/\A[1-9]\d*\z/) && number != "1"

      parsed = parse(key)
      [ parsed.step, parsed.visit, parsed.to_s ] unless parsed.item
    end

    def initialize(step:, item: nil, visit: 1, pass: 1)
      super
    end

    def to_s
      [ step, ("item#{item}" if item), ("pass#{pass}" if pass > 1), (visit if visit > 1) ].compact.join("@")
    end
  end
end
