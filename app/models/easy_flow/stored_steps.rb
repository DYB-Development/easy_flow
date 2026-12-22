module EasyFlow
  class StoredSteps
    NEW_STEP = { "runs" => 0, "stored" => 0, "explicit" => 0 }.freeze

    def self.summary_after(summary, key, visit, existed:, previous: nil)
      step = key.split("@").first
      entry = counted(summary.dig("steps", step) || NEW_STEP, visit, previous)
      keep_latest(entry, key)
      keep_time(entry, key, visit["completed_at"]) if visit["completed_at"]

      summary.merge("steps" => summary.fetch("steps", {}).merge(step => entry), "last" => existed ? summary["last"] : key,
        "position" => summary["position"].to_i + (existed ? 0 : 1), "ahead" => summary["ahead"] || visit["ahead"] || false)
    end

    def self.counted(entry, visit, previous)
      entry.merge(
        "runs" => entry["runs"] + Visits.runs_of(visit) - Visits.runs_of(previous),
        "stored" => entry["stored"] + (visit["run_count"] || 1) - (previous ? previous["run_count"] || 1 : 0),
        "explicit" => entry["explicit"] + (visit.key?("run_count") ? 1 : 0) - (previous&.key?("run_count") ? 1 : 0))
    end

    def self.keep_latest(entry, key)
      _step, visit, written = VisitKey.parts_of(key)
      entry["latest"] = [ visit, written ] if written && !(entry["latest"] && entry["latest"].first >= visit)
    end

    def self.keep_time(entry, key, time)
      number = key.split("@").last.to_i
      entry["time"] = [ number, time ] unless entry["time"] && entry["time"].first > number
    end

    def initialize(run, summary)
      @run = run
      @summary = summary || {}
      @values = {}
      @known = {}
    end

    def state
      @state ||= StoredState.new(self)
    end

    def routing_state
      StoredState.new(self, latest: true)
    end

    def last_key
      @summary["last"]
    end

    def ahead?
      @summary["ahead"] || false
    end

    def run_count(step_id)
      entry(step_id)&.fetch("runs").to_i
    end

    def stored_runs(step_id)
      found = entry(step_id)
      found["stored"] if found && found["explicit"].positive?
    end

    def latest_completed_at
      @summary.fetch("steps", {}).filter_map { |step, found| [ step, Visits.time_of(found["time"].last) ] if found["time"] }.to_h
    end

    def latest_key(step_id)
      entry(step_id)&.dig("latest", 1)
    end

    def key?(key)
      key = key.to_s
      return true if key == last_key
      return false unless entry(key.split("@").first)

      return true if key == latest_key(key.split("@").first)

      @known.fetch(key) { @known[key] = !beyond_latest?(key) && @run.step_records.exists?(key: key) }
    end

    def value_at(key)
      key = key.to_s
      @values.fetch(key) { @values[key] = @run.step_records.where(key: key).pick(:outputs) }
    end

    def keys
      @keys ||= @run.step_records.order(:position).pluck(:key)
    end

    def keys_of(step_ids)
      @run.step_records.where(step: step_ids).order(:position).pluck(:key, :step).map(&:first)
    end

    def recorded
      @run.stored_visits.to_h { |key, visit| [ key.to_sym, visit["value"] ] }
    end

    private

    def entry(step_id)
      @summary.dig("steps", step_id.to_s)
    end

    def beyond_latest?(key)
      _step, visit, written = VisitKey.parts_of(key)
      latest = entry(key.split("@").first)["latest"]
      written && latest && visit > latest.first
    end
  end
end
