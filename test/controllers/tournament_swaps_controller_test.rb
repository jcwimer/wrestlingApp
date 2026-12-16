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

  test 'bracket swap rejects blank duplicate cross-weight and cross-tournament requests' do
    sign_in users(:one)
    tournament = tournaments(:one)
    first, second = weights(:one).wrestlers.first(2)
    other_weight_wrestler = weights(:two).wrestlers.first!
    foreign_weight = tournaments(:two).weights.create!(max: 999)
    foreign_wrestler = foreign_weight.wrestlers.create!(
      name: 'Foreign wrestler', school: tournaments(:two).schools.first || tournaments(:two).schools.create!(name: 'Foreign school'),
      bracket_line: 1
    )

    [
      [first.id, ''], [first.id, first.id], [first.id, other_weight_wrestler.id],
      [first.id, foreign_wrestler.id], [foreign_wrestler.id, second.id]
    ].each do |original_id, swap_id|
      assert_no_changes -> { Wrestler.order(:id).pluck(:bracket_line, :pool) } do
        assert_no_changes -> { Match.order(:id).pluck(:w1, :w2, :winner_id) } do
          post :swap, params: { id: tournament.id, wrestler: { original_id:, swap_id: } }
          assert_response :redirect
          assert flash[:alert].present?
        end
      end
    end
  end

  test 'bracket forms and swaps lock only the weight with a non-bye result' do
    create_pool_tournament_single_weight(7)
    @tournament.update!(user: users(:one))
    sign_in users(:one)
    original, replacement = @weight.wrestlers.first(2)

    get :bracket, params: { id: @tournament.id, weight: @weight.id }
    assert_response :success
    assert_select "form[action='#{swap_wrestlers_path(@tournament)}'] fieldset:not([disabled])"
    assert_select "form[action='/wrestlers/update_pool'] fieldset:not([disabled])"

    match = @weight.matches.where(bracket_position: 'Pool').first!
    match.update!(finished: 1, winner_id: match.w1, win_type: 'Decision', score: '2-0')

    get :bracket, params: { id: @tournament.id, weight: @weight.id }
    assert_response :success
    assert_includes response.body, 'Bracket edits are locked'
    assert_select "form[action='#{swap_wrestlers_path(@tournament)}'] fieldset[disabled]"
    assert_select "form[action='/wrestlers/update_pool'] fieldset[disabled]"
    assert_select 'input[value="Get Pool Placement"]'
    assert_select "form[action='/weights/#{@weight.id}/pool_order'] fieldset[disabled]", count: 0

    assert_no_changes -> { original.reload.bracket_line } do
      post :swap, params: { id: @tournament.id, wrestler: { original_id: original.id, swap_id: replacement.id } }
      assert_match(/bracket edits are locked/i, flash[:alert])
    end

    other_weight = @tournament.weights.create!(max: 999)
    first = other_weight.wrestlers.create!(name: 'First', school: @school, bracket_line: 1)
    second = other_weight.wrestlers.create!(name: 'Second', school: @school, bracket_line: 2)
    post :swap, params: { id: @tournament.id, wrestler: { original_id: first.id, swap_id: second.id } }
    assert_redirected_to weight_bracket_path(@tournament, other_weight)
    assert_equal [2, 1], [first.reload.bracket_line, second.reload.bracket_line]
  end

  test 'elimination bracket swap form remains enabled after automatic byes' do
    create_double_elim_tournament_single_weight_1_6(7)
    @tournament.update!(user: users(:one))
    sign_in users(:one)
    assert @weight.matches.exists?(finished: 1, win_type: 'BYE')

    get :bracket, params: { id: @tournament.id, weight: @weight.id }
    assert_response :success
    assert_select "form[action='#{swap_wrestlers_path(@tournament)}'] fieldset:not([disabled])"

    match = @weight.matches.where(finished: [0, nil]).where.not(w1: nil).where.not(w2: nil).first!
    match.update!(finished: 1, winner_id: match.w1, win_type: 'Decision', score: '2-0')
    get :bracket, params: { id: @tournament.id, weight: @weight.id }
    assert_response :success
    assert_select "form[action='#{swap_wrestlers_path(@tournament)}'] fieldset[disabled]"
  end
end
