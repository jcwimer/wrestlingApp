# frozen_string_literal: true

require 'test_helper'

class TournamentSwapsControllerTest < ActionController::TestCase
  tests TournamentsController

  test 'bracket swap form accepts both wrestler selections and swaps their positions' do
    sign_in users(:one)
    tournament = Tournament.find(1)
    weight = tournament.weights.first
    school = tournament.schools.first
    original = weight.wrestlers.create!(name: 'Original wrestler', school: school, bracket_line: 1, pool: 1)
    replacement = weight.wrestlers.create!(name: 'Replacement wrestler', school: school, bracket_line: 2, pool: 2)

    post :swap, params: { id: tournament.id, wrestler: { original_id: original.id, swap_id: replacement.id } }

    assert_redirected_to "/tournaments/#{tournament.id}/brackets/#{original.weight_id}"
    assert_equal [2, 2], [original.reload.bracket_line, original.pool]
    assert_equal [1, 1], [replacement.reload.bracket_line, replacement.pool]
  end
end
