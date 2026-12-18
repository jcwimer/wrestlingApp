# frozen_string_literal: true

require 'test_helper'

module ApplicationCable
  class ChannelTest < ActionCable::Channel::TestCase
    class TestChannel < Channel
      attr_reader :receive, :stopped

      def stream_from(_broadcasting, coder:)
        @receive = ->(message) { yield coder.decode(message) }
      end

      def stop_all_streams
        @stopped = true
      end
    end

    tests TestChannel

    test 'an open public stream stops delivering when its tournament becomes private' do
      tournament = tournaments(:one)
      stub_connection current_user: nil
      channel = TestChannel.new(connection, '{}')
      channel.send(:stream_tournament, 'test', tournament.id)
      message = ActiveSupport::JSON.encode('first update')
      channel.receive.call(message)
      assert_equal 'first update', connection.transmissions.last[:message]

      tournament.update!(is_public: false)

      assert_no_difference -> { connection.transmissions.size } do
        channel.receive.call(ActiveSupport::JSON.encode('next update'))
      end
      assert channel.stopped
    end

    test 'the same channel checks current tournament management rather than a retained grant' do
      delegation = tournament_delegates(:one)
      stub_connection current_user: delegation.user
      channel = TestChannel.new(connection, '{}')

      assert channel.send(:can_access_tournament?, :manage, delegation.tournament_id)
      delegation.destroy!
      assert_not channel.send(:can_access_tournament?, :manage, delegation.tournament_id)
    end
  end
end
