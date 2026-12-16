# frozen_string_literal: true

module WrestlerServices
  class BulkRosterUpdate
    class InvalidRows < StandardError; end

    def initialize(weight, attribute)
      @weight = weight
      @attribute = attribute
    end

    def update!(rows)
      return if rows.nil?
      raise InvalidRows, 'Invalid wrestler rows' unless rows.respond_to?(:each_pair)

      Wrestler.transaction(requires_new: true) do
        wrestlers = @weight.wrestlers.where(id: rows.keys).order(:id).lock.index_by { |wrestler| wrestler.id.to_s }
        rows.each_pair do |id, fields|
          wrestler = wrestlers[id.to_s]
          raise InvalidRows, 'Select wrestlers from this weight class' unless wrestler
          raise InvalidRows, 'Invalid wrestler row' unless fields.respond_to?(:key?)
          next unless fields.key?(@attribute)

          value = fields[@attribute]
          raise InvalidRows, 'Enter a number or leave the field blank' unless value.nil? || value.is_a?(String) || value.is_a?(Numeric)

          wrestler.assign_attributes(@attribute => value.presence)
          wrestler.save!(context: @attribute)
        end
      end
    end
  end
end
