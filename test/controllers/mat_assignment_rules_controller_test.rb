# frozen_string_literal: true

require 'test_helper'

class MatAssignmentRulesControllerTest < ActionController::TestCase
  # Remove Devise helpers since we're no longer using Devise
  # include Devise::Test::ControllerHelpers

  setup do
    @tournament = tournaments(:one) # Existing fixture
    @mat = mats(:one)               # Existing fixture
  end

  # Controller actions for testing
  def index
    get :index, params: { tournament_id: @tournament.id }
  end

  def new
    get :new, params: { tournament_id: @tournament.id }
  end

  def create_rule
    post :create, params: { tournament_id: @tournament.id, mat_assignment_rule: {
      mat_id: @mat.id, weight_classes: [1, 2, 3], bracket_positions: ['1/2'], rounds: [1, 2]
    } }
  end

  def edit_rule(rule_id)
    get :edit, params: { tournament_id: @tournament.id, id: rule_id }
  end

  def update_rule(rule_id)
    patch :update, params: { tournament_id: @tournament.id, id: rule_id, mat_assignment_rule: {
      mat_id: @mat.id, weight_classes: [4, 5, 6]
    } }
  end

  def destroy_rule(rule_id)
    delete :destroy, params: { tournament_id: @tournament.id, id: rule_id }
  end

  # User sign-in helpers
  def sign_in_owner
    sign_in users(:one)
  end

  def sign_in_non_owner
    sign_in users(:two)
  end

  def sign_in_tournament_delegate
    sign_in users(:three)
  end

  def sign_in_school_delegate
    sign_in users(:four)
  end

  # Assertion helpers
  def success
    assert_response :success
  end

  def redirect
    assert_redirected_to '/static_pages/not_allowed'
  end

  # Tests
  test 'logged in tournament owner should get index' do
    sign_in_owner
    index
    success
  end

  test 'logged in tournament delegate should get index' do
    sign_in_tournament_delegate
    index
    success
  end

  test 'logged in user should not get index if not owner or delegate' do
    sign_in_non_owner
    index
    redirect
  end

  test 'logged school delegate should not get index' do
    sign_in_school_delegate
    index
    redirect
  end

  test 'logged in tournament owner should create a new rule' do
    sign_in_owner
    new
    success
    assert_difference 'MatAssignmentRule.count', 1 do
      create_rule
    end
    assert_redirected_to tournament_mat_assignment_rules_path(@tournament)
  end

  test 'logged in tournament delegate should create a new rule' do
    sign_in_tournament_delegate
    new
    success
    assert_difference 'MatAssignmentRule.count', 1 do
      create_rule
    end
    assert_redirected_to tournament_mat_assignment_rules_path(@tournament)
  end

  test 'logged in user should not create a rule if not owner or delegate' do
    sign_in_non_owner
    new
    redirect
    assert_no_difference 'MatAssignmentRule.count' do
      create_rule
    end
    redirect
  end

  test 'logged school delegate should not create a rule' do
    sign_in_school_delegate
    new
    redirect
    assert_no_difference 'MatAssignmentRule.count' do
      create_rule
    end
    redirect
  end

  test 'logged in tournament owner should edit a rule' do
    rule = MatAssignmentRule.create!(mat_id: @mat.id, tournament_id: @tournament.id, weight_classes: [1, 2, 3])
    sign_in_owner
    edit_rule(rule.id)
    success
  end

  test 'logged in tournament delegate should edit a rule' do
    rule = MatAssignmentRule.create!(mat_id: @mat.id, tournament_id: @tournament.id, weight_classes: [1, 2, 3])
    sign_in_tournament_delegate
    edit_rule(rule.id)
    success
  end

  test 'logged in user should not edit a rule if not owner or delegate' do
    rule = MatAssignmentRule.create!(mat_id: @mat.id, tournament_id: @tournament.id, weight_classes: [1, 2, 3])
    sign_in_non_owner
    edit_rule(rule.id)
    redirect
  end

  test 'logged school delegate should not edit a rule' do
    rule = MatAssignmentRule.create!(mat_id: @mat.id, tournament_id: @tournament.id, weight_classes: [1, 2, 3])
    sign_in_school_delegate
    edit_rule(rule.id)
    redirect
  end

  test 'logged in tournament owner should update a rule' do
    rule = MatAssignmentRule.create!(mat_id: @mat.id, tournament_id: @tournament.id, weight_classes: [1, 2, 3])
    sign_in_owner
    update_rule(rule.id)
    assert_redirected_to tournament_mat_assignment_rules_path(@tournament)
    rule.reload
    assert_equal [4, 5, 6], rule.weight_classes
  end

  test 'logged in tournament delegate should update a rule' do
    rule = MatAssignmentRule.create!(mat_id: @mat.id, tournament_id: @tournament.id, weight_classes: [1, 2, 3])
    sign_in_tournament_delegate
    update_rule(rule.id)
    assert_redirected_to tournament_mat_assignment_rules_path(@tournament)
    rule.reload
    assert_equal [4, 5, 6], rule.weight_classes
  end

  test 'logged in tournament owner should destroy a rule' do
    rule = MatAssignmentRule.create!(mat_id: @mat.id, tournament_id: @tournament.id, weight_classes: [1, 2, 3])
    sign_in_owner
    assert_difference 'MatAssignmentRule.count', -1 do
      destroy_rule(rule.id)
    end
    assert_redirected_to tournament_mat_assignment_rules_path(@tournament)
  end

  test 'logged in tournament delegate should destroy a rule' do
    rule = MatAssignmentRule.create!(mat_id: @mat.id, tournament_id: @tournament.id, weight_classes: [1, 2, 3])
    sign_in_tournament_delegate
    assert_difference 'MatAssignmentRule.count', -1 do
      destroy_rule(rule.id)
    end
    assert_redirected_to tournament_mat_assignment_rules_path(@tournament)
  end

  test 'logged in user should not destroy a rule if not owner or delegate' do
    rule = MatAssignmentRule.create!(mat_id: @mat.id, tournament_id: @tournament.id, weight_classes: [1, 2, 3])
    sign_in_non_owner
    assert_no_difference 'MatAssignmentRule.count' do
      destroy_rule(rule.id)
    end
    redirect
  end

  test 'logged in tournament owner should create a rule with bracket positions' do
    sign_in_owner
    assert_difference 'MatAssignmentRule.count', 1 do
      post :create, params: { tournament_id: @tournament.id, mat_assignment_rule: {
        mat_id: @mat.id, weight_classes: [1, 2, 3], bracket_positions: ['Pool', '1/2'], rounds: [1, 2]
      } }
    end
    assert_redirected_to tournament_mat_assignment_rules_path(@tournament)

    rule = MatAssignmentRule.last
    assert_equal [1, 2, 3], rule.weight_classes
    assert_equal ['Pool', '1/2'], rule.bracket_positions
    assert_equal [1, 2], rule.rounds
  end

  test 'the new rule form cannot be submitted without a mat even when weights exist' do
    sign_in_owner
    tournament = tournaments(:two)
    weight = tournament.weights.create!(max: 106)

    get :new, params: { tournament_id: tournament.id }

    assert_response :success
    assert_select 'p', text: /No mats are available/
    assert_select "select[name='mat_assignment_rule[mat_id]']", count: 0
    assert_select "input[name='mat_assignment_rule[weight_classes][]'][value='#{weight.id}']"
    assert_select "input[type='submit'][value='Submit'][disabled]"

    assert_no_difference 'MatAssignmentRule.count' do
      post :create, params: { tournament_id: tournament.id }
    end

    assert_response :unprocessable_content
    assert_select '.alert li', text: 'Mat must exist'
    assert_select '.alert li', text: /Select at least one/
    assert_select "input[type='submit'][value='Submit'][disabled]"
  end

  test 'the new rule form needs a filter option but does not require matches when weights are available' do
    sign_in_owner
    tournament = tournaments(:two)
    tournament.mats.create!(name: 'Mat 1')

    get :new, params: { tournament_id: tournament.id }

    assert_response :success
    assert_select 'p', text: /No weight classes are available/
    assert_select 'p', text: /No bracket positions are available/
    assert_select 'p', text: /No rounds are available/
    assert_select "input[type='submit'][value='Submit'][disabled]"

    weight = tournament.weights.create!(max: 106)
    get :new, params: { tournament_id: tournament.id }

    assert_response :success
    assert_select "input[name='mat_assignment_rule[weight_classes][]'][value='#{weight.id}']"
    assert_select "input[type='submit'][value='Submit']:not([disabled])"
  end

  FILTER_SELECTIONS = { weight_classes: [1], bracket_positions: ['Pool'], rounds: [2] }.freeze

  FILTER_SELECTIONS.each do |field, values|
    test "a rule can use only #{field}" do
      sign_in_owner

      assert_difference 'MatAssignmentRule.count' do
        post :create, params: { tournament_id: @tournament.id, mat_assignment_rule: {
          mat_id: @mat.id, field => ['', *values, ' ']
        } }
      end

      assert_redirected_to tournament_mat_assignment_rules_path(@tournament)
      rule = @tournament.mat_assignment_rules.last
      FILTER_SELECTIONS.each_key do |filter|
        assert_equal filter == field ? values : [], rule.public_send(filter)
      end
    end
  end

  FILTER_SELECTIONS.each_key do |field|
    test "unchecking all #{field} clears only that filter" do
      sign_in_owner
      rule = @tournament.mat_assignment_rules.create!(mat: @mat, **FILTER_SELECTIONS)

      patch :update, params: { tournament_id: @tournament.id, id: rule.id,
                               mat_assignment_rule: { mat_id: @mat.id, **FILTER_SELECTIONS.except(field) } }

      assert_redirected_to tournament_mat_assignment_rules_path(@tournament)
      rule.reload
      FILTER_SELECTIONS.each do |filter, values|
        assert_equal filter == field ? [] : values, rule.public_send(filter)
      end
    end
  end

  test 'clearing the last checked filter rejects the edit' do
    sign_in_owner
    rule = @tournament.mat_assignment_rules.create!(mat: @mat, rounds: [2])

    patch :update, params: { tournament_id: @tournament.id, id: rule.id, mat_assignment_rule: { mat_id: @mat.id } }

    assert_response :unprocessable_content
    assert_select '.alert', text: /Select at least one/
    assert_select "select[name='mat_assignment_rule[mat_id]'] option[value='#{@mat.id}'][selected]"
    assert_select "input[type='checkbox'][checked]", count: 0
    assert_equal [2], rule.reload.rounds
  end

  test 'empty or blank filter arrays do not create a rule' do
    sign_in_owner

    assert_no_difference 'MatAssignmentRule.count' do
      post :create, params: { tournament_id: @tournament.id, mat_assignment_rule: {
        mat_id: @mat.id, weight_classes: [], bracket_positions: [' '], rounds: ['']
      } }
    end

    assert_response :unprocessable_content
    assert_select '.alert', text: /Select at least one/
  end

  { omitted: { rounds: [2] }, blank: { mat_id: '', rounds: [2] } }.each do |state, rule_params|
    test "create requires a mat when #{state}" do
      sign_in_owner

      assert_no_difference 'MatAssignmentRule.count' do
        post :create, params: { tournament_id: @tournament.id, mat_assignment_rule: rule_params }
      end

      assert_response :unprocessable_content
      assert_select '.alert', text: /Mat must exist/
      assert_select "input[name='mat_assignment_rule[rounds][]'][value='2'][checked]"
    end

    test "update requires a mat when #{state}" do
      sign_in_owner
      rule = @tournament.mat_assignment_rules.create!(mat: @mat, rounds: [1])

      patch :update, params: { tournament_id: @tournament.id, id: rule.id,
                               mat_assignment_rule: rule_params }

      assert_response :unprocessable_content
      assert_select '.alert', text: /Mat must exist/
      assert_select "input[name='mat_assignment_rule[rounds][]'][value='2'][checked]"
      assert_equal [@mat.id, [1]], [rule.reload.mat_id, rule.rounds]
    end
  end

  test 'only actual options from the tournament may be submitted' do
    sign_in_owner
    other_tournament = tournaments(:two)
    other_mat = other_tournament.mats.create!(name: 'Other mat')
    other_weight = other_tournament.weights.create!(max: 106)

    assert_no_difference 'MatAssignmentRule.count' do
      post :create, params: { tournament_id: @tournament.id, mat_assignment_rule: {
        mat_id: other_mat.id, weight_classes: [other_weight.id], bracket_positions: %w[Pool Unknown], rounds: ['1,2', '2x']
      } }
    end

    assert_response :unprocessable_content
    assert_select '.alert li', count: 4
    assert_select '.alert', text: /Mat must belong to this tournament/
    assert_select '.alert', text: /Weight classes include unavailable options/
    assert_select '.alert', text: /Bracket positions include unavailable options/
    assert_select '.alert', text: /Rounds include unavailable options/
    assert_select "input[name='mat_assignment_rule[bracket_positions][]'][value='Pool'][checked]"
    assert_select "input[name='mat_assignment_rule[rounds][]'][checked]", count: 0
  end

  test 'updating with an unavailable filter preserves the stored rule and shows the submitted valid selections' do
    sign_in_owner
    rule = @tournament.mat_assignment_rules.create!(mat: @mat, **FILTER_SELECTIONS)
    other_mat = @tournament.mats.create!(name: 'Mat 2')

    patch :update, params: { tournament_id: @tournament.id, id: rule.id, mat_assignment_rule: {
      mat_id: other_mat.id, rounds: [1, 99]
    } }

    assert_response :unprocessable_content
    assert_select '.alert li', text: 'Rounds include unavailable options'
    assert_select "select[name='mat_assignment_rule[mat_id]'] option[value='#{other_mat.id}'][selected]"
    assert_select "input[name='mat_assignment_rule[rounds][]'][value='1'][checked]"
    assert_equal @mat.id, rule.reload.mat_id
    FILTER_SELECTIONS.each do |field, values|
      assert_equal values, rule.public_send(field)
    end
  end

  test 'index lists created mat assignment rule once in html' do
    sign_in_owner
    unique_mat = Mat.create!(name: "Unique Mat #{SecureRandom.hex(4)}", tournament_id: @tournament.id)
    MatAssignmentRule.create!(
      mat_id: unique_mat.id,
      tournament_id: @tournament.id,
      weight_classes: [1],
      bracket_positions: ['1/2'],
      rounds: [2]
    )

    index
    assert_response :success
    assert_equal 1, response.body.scan(unique_mat.name).size
  end
end
