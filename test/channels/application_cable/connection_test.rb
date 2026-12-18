# frozen_string_literal: true

require 'test_helper'

module ApplicationCable
  class ConnectionTest < ActionCable::Connection::TestCase
    test 'connects current user from session' do
      connect session: { user_id: users(:one).id }

      assert_equal users(:one), connection.current_user
      assert_equal connection.request.session.id.public_id, connection.session_id
    end

    test 'connects anonymously without a session user' do
      connect

      assert_nil connection.current_user
      assert_nil connection.session_id
    end

    private

    def build_test_request(...)
      super.tap { |request| request.session = ActionController::TestSession.new(request.session) }
    end
  end
end
