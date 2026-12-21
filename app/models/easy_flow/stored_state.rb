module EasyFlow
  class StoredState
    def initialize(steps, latest: false)
      @steps = steps
      @latest = latest
    end

    def [](key)
      @steps.value_at(latest_key(key) || key)
    end

    def key?(key)
      latest_key(key).present? || @steps.key?(key)
    end
    alias_method :include?, :key?
    alias_method :has_key?, :key?
    alias_method :member?, :key?

    def fetch(key, *default)
      return self[key] if key?(key)
      return yield(key) if block_given?
      return default.first unless default.empty?

      raise KeyError, "key not found: #{key.inspect}"
    end

    def dig(key, *rest)
      found = self[key]
      rest.empty? || found.nil? ? found : found.dig(*rest)
    end

    def keys
      @latest ? to_h.keys : @steps.keys
    end

    def keys_of(step_ids)
      keys = @steps.keys_of(step_ids)
      @latest ? (keys + step_ids.select { |step_id| @steps.latest_key(step_id) }).uniq : keys
    end

    def empty?
      @steps.last_key.nil?
    end

    def to_h
      @to_h ||= begin
        whole = @steps.recorded.transform_keys(&:to_s)
        @latest ? whole.merge(VisitKey.latest_values(whole)) : whole
      end
    end

    def ==(other)
      to_h == (other.respond_to?(:to_h) ? other.to_h : other)
    end

    def method_missing(name, ...)
      to_h.respond_to?(name) ? to_h.public_send(name, ...) : super
    end

    def respond_to_missing?(name, include_private = false)
      {}.respond_to?(name) || super
    end

    private

    def latest_key(key)
      @steps.latest_key(key) if @latest
    end
  end
end
