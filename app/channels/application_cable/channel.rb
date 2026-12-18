# frozen_string_literal: true

module ApplicationCable
  class Channel < ActionCable::Channel::Base
    private

    def current_ability
      @current_ability ||= Ability.new(connection_current_user)
    end

    def can?(action, subject)
      current_ability.can?(action, subject)
    end

    def can_access_tournament?(action, tournament_id)
      tournament = Tournament.select(:id, :user_id, :is_public).find_by(id: tournament_id)
      tournament && can?(action, tournament)
    end

    def stream_tournament(broadcasting, tournament_id, action: :read)
      stream_from(broadcasting, coder: ActiveSupport::JSON) do |message|
        if can_access_tournament?(action, tournament_id)
          transmit(message)
        else
          stop_all_streams
        end
      end
    end

    def connection_current_user
      connection.current_user if connection.respond_to?(:current_user)
    end
  end
end
