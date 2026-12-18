# frozen_string_literal: true

require 'test_helper'

class TournamentStreamsChannelTest < ActionCable::Channel::TestCase
  test 'a public bout board uses the authorized tournament channel' do
    tournament = tournaments(:one)
    subscribe(tournament_id: tournament.id)

    assert subscription.confirmed?
    assert_has_stream_for tournament
    assert_no_broadcasts(tournament.to_gid_param) do
      assert_broadcasts(tournament, 1) { Tournament.broadcast_up_matches_board(tournament.id) }
    end
  end

  test 'anonymous subscribers cannot join a private bout board' do
    tournament = tournaments(:one)
    tournament.update!(is_public: false)

    subscribe(tournament_id: tournament.id)

    assert subscription.rejected?
    assert_no_streams
  end

  test 'legacy mat updates require management access even for a public tournament' do
    subscribe(mat_id: mats(:one).id)

    assert subscription.rejected?
    assert_no_streams
  end

  test 'a tournament manager can receive legacy mat updates' do
    mat = mats(:one)
    stub_connection current_user: users(:one)

    subscribe(mat_id: mat.id)

    assert subscription.confirmed?
    assert_has_stream_for mat
    assert_no_broadcasts(mat.to_gid_param) do
      assert_broadcasts(mat, 1) { mat.broadcast_legacy_mat_view }
    end
  end
end
