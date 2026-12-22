module EasyFlow
  class Visits
    FINISHED = %w[passed failed].freeze

    def self.runs_of(visit)
      return 0 unless visit

      visit["run_count"] || (finished?(visit["value"]) ? 1 : 0)
    end

    def self.finished?(value)
      value.is_a?(Hash) && FINISHED.include?(value["result"])
    end

    def self.time_of(text)
      Time.zone.iso8601(text)
    rescue ArgumentError
      Time.zone.parse(text)
    end

    attr_reader :state

    def initialize(stored)
      @stored = stored
      @state = stored.transform_values { |visit| visit["value"] }
      @run_counts = Hash.new(0)
      @stored_runs = Hash.new(0)
      @counted = {}
      @latest_times = {}
      stored.each { |visit_id, visit| count(visit_id.split("@"), visit) }
    end

    def of?(stored)
      @stored.equal?(stored)
    end

    def run_count(step_id)
      @run_counts[step_id.to_s]
    end

    def stored_runs(step_id)
      @stored_runs[step_id.to_s] if @counted[step_id.to_s]
    end

    def recorded
      @recorded ||= state.transform_keys(&:to_sym)
    end

    def latest_values
      @latest_values ||= VisitKey.latest_values(state)
    end

    def routing_state
      state.merge(latest_values)
    end

    def latest_key(step_id)
      latest = nil
      stored_keys = @stored.keys
      stored_keys.each do |key|
        step, visit, written = VisitKey.parts_of(key)
        latest = [ visit, written ] if step == step_id.to_s && !(latest && latest.first >= visit)
      end
      latest&.last
    end

    def last_key
      state.keys.last
    end

    def latest_completed_at
      @latest_completed_at ||= @latest_times.transform_values { |(_number, time)| self.class.time_of(time) }
      @latest_completed_at.dup
    end

    private

    def count(parts, visit)
      step_id = parts.first
      @run_counts[step_id] += self.class.runs_of(visit)
      @stored_runs[step_id] += visit["run_count"] || 1
      @counted[step_id] = true if visit["run_count"]
      keep_latest_time(step_id, parts.last.to_i, visit["completed_at"]) if visit["completed_at"]
    end

    def keep_latest_time(step_id, number, time)
      @latest_times[step_id] = [ number, time ] unless @latest_times[step_id] && @latest_times[step_id].first > number
    end
  end
end
