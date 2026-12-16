# frozen_string_literal: true

require 'test_helper'

class SwapWrestlersTest < ActionDispatch::IntegrationTest
  def setup
    create_pool_tournament_single_weight(8)
  end

  test 'Wrestlers from different pools are swapped matches correctly' do
    wrestler1 = get_wrestler_by_name('Test1')
    wrestler2 = get_wrestler_by_name('Test2')
    wrestler3 = get_wrestler_by_name('Test3')
    wrestler4 = get_wrestler_by_name('Test4')

    # Set original bracket lines
    test_line_wrestler1 = wrestler1.bracket_line
    test_line_wrestler2 = wrestler2.bracket_line

    WrestlerServices::SwapWrestlers.new.swap_wrestlers_bracket_lines(wrestler1.id, wrestler2.id)

    # Variable needs refreshed otherwise asserts fail
    wrestler1 = get_wrestler_by_name('Test1')
    wrestler2 = get_wrestler_by_name('Test2')

    assert_not_empty wrestler1.match_against(wrestler3)
    assert_equal 2, wrestler1.pool
    assert_equal test_line_wrestler2, wrestler1.bracket_line

    assert_not_empty wrestler2.match_against(wrestler4)
    assert_equal 1, wrestler2.pool
    assert_equal test_line_wrestler1, wrestler2.bracket_line
  end

  test 'a shared match is swapped once and a finished bye winner follows the bracket slot' do
    shared_match = @weight.matches.where(bracket_position: 'Pool').first!
    first = shared_match.wrestler1
    second = shared_match.wrestler2
    bye = @weight.matches.create!(tournament: @tournament, bracket_position: 'Bracket', bout_number: 999, round: 1,
                                  w1: first.id, loser2_name: 'BYE', finished: 1, winner_id: first.id, win_type: 'BYE',
                                  score: '')
    assert @weight.swap_wrestlers_bracket_lines(first.id, second.id)

    assert_equal [second.id, first.id], [shared_match.reload.w1, shared_match.w2]
    assert_equal [second.id, nil, second.id, 1, 'BYE'], bye.reload.values_at(:w1, :w2, :winner_id, :finished, :win_type)
  end

  test 'swap rolls back earlier writes when a match is invalid' do
    shared_match = @weight.matches.where(bracket_position: 'Pool').order(:id).first!
    first = shared_match.wrestler1
    second = shared_match.wrestler2
    invalid_match = @weight.matches.create!(tournament: @tournament, bracket_position: 'Bracket', bout_number: 999,
                                            w1: first.id)
    invalid_match.update_columns(bracket_position: 'Invalid')
    swap = WrestlerServices::SwapWrestlers.new

    assert_no_changes -> { @weight.matches.order(:id).pluck(:w1, :w2, :winner_id) } do
      assert_no_changes -> { @weight.wrestlers.order(:id).pluck(:bracket_line, :pool) } do
        assert_not swap.swap_wrestlers_bracket_lines(first.id, second.id)
        assert_match(/bracket position/i, swap.error)
      end
    end
  end

  test 'a weight with no pool vacancies disables the move form but still allows swaps' do
    owner = users(:one)
    sign_in(owner)
    @tournament.update!(user: owner)
    post login_path, params: { session: { email: owner.email, password: 'password' } }
    assert_redirected_to root_path

    get weight_bracket_path(@tournament, @weight)

    assert_response :success
    assert_select 'form[action="/wrestlers/update_pool"] fieldset[disabled] input[type=submit]'
    assert_select 'p', text: 'No pools with a bye are available in this weight class.'
    assert_select 'form[action=?] fieldset:not([disabled]) input[type=submit]', swap_wrestlers_path(@tournament)
  end
end
