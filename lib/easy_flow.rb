require "json"
require "public_code"
require "lineage"
require "easy_flow/version"
require "easy_flow/host"
require "easy_flow/unset_host"
require "easy_flow/host_routes"
require "easy_flow/engine"

module EasyFlow
  FIELD_TYPES = %i[string integer float boolean select multi_select radio_cards previous_step from_step any_step list flow flows picture].freeze

  OUTPUT_TYPES = %i[string integer float boolean].freeze
  OPTIONAL_CHECKS = %i[unrouted_value unfollowed_path dead_end].freeze

  class UnknownFieldType < ArgumentError; end
  class UnknownOutputType < ArgumentError; end
  class UnknownStepType < KeyError; end
  class UnknownCheck < ArgumentError; end
  class InvalidEdit < StandardError; end
  class NotPublished < StandardError; end
  class NotPermitted < StandardError; end
  class OutOfService < StandardError; end
  class PublishRefused < StandardError; end
  class InnerFlowError < StandardError; end
  class Withdrawn < StandardError; end
  class NoFileStore < StandardError; end
  class NoPictureStore < StandardError; end
  class PictureRefused < StandardError; end

  DRAWING = "easy_flow/steps/choosing".freeze

  class << self
    attr_writer :base_controller
    attr_accessor :file_store, :picture_store, :data_source, :on_held

    def base_controller
      @base_controller || "ActionController::Base"
    end

    def host(name)
      raise ArgumentError, "a host needs a name" if name.blank?

      hosts[name.to_s] = Host.new(name).tap { |host| yield host if block_given? }
    end

    def hosts
      @hosts ||= {}
    end

    def host_named(name)
      hosts.fetch(name.to_s) { UnsetHost.new }
    end

    def draws_with(template)
      @drawing = template
    end

    def drawing
      @drawing.presence || DRAWING
    end

    def step(id, &declaration)
      registry.register(StepType.define(id, &declaration))
    end

    def registry
      @registry ||= Registry.new
    end

    def keep_file(file)
      raise NoFileStore, "set EasyFlow.file_store to a store that keeps an uploaded file and returns a reference to it" unless file_store

      file_store.keep(file)
    end

    def keep_picture(file, flow:)
      raise NoPictureStore, "set EasyFlow.picture_store to a store that keeps a picture for a flow and gives an address for it" unless picture_store

      picture_store.keep(file, flow: flow)
    end

    def picture_url(reference)
      picture_store.url_of(reference) if reference.present?
    end

    def check(name)
      raise UnknownCheck, "#{name} is not one of #{OPTIONAL_CHECKS.join(', ')}" unless OPTIONAL_CHECKS.include?(name)

      checks << name unless checks.include?(name)
    end

    def checks
      @checks ||= []
    end
  end
end
