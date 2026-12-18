# frozen_string_literal: true

require 'test_helper'

class WeightsControllerTest < ActionController::TestCase
  # Remove Devise helpers since we're no longer using Devise
  # include Devise::Test::ControllerHelpers

  setup do
    @tournament = Tournament.find(1)
    # @tournament.generateMatchups
    @weight = @tournament.weights.first
    @wrestler = @weight.wrestlers.first
  end

  def create
    post :create, params: { weight: { max: 60_000, tournament_id: @tournament.id } }
  end

  def new
    get :new, params: { tournament: @tournament.id }
  end

  def post_update
    patch :update, params: { id: @weight.id, weight: { max: @weight.max, tournament_id: @weight.tournament_id } }
  end

  def destroy
    delete :destroy, params: { id: @weight.id }
  end

  def get_edit
    get :edit, params: { id: @weight.id }
  end

  def get_show
    get :show, params: { id: @weight.id }
  end

  def get_pool_order
    post :pool_order, params: { pool_to_order: 1, id: @weight.id }
  end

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

  def success
    assert_response :success
  end

  def redirect
    assert_redirected_to '/static_pages/not_allowed'
  end

  def delete_wrestler_from_weight_show_page
    get :show, params: { id: @weight.id }
    old_controller = @controller
    @controller = WrestlersController.new
    delete :destroy, params: { id: @wrestler.id }
    @controller = old_controller
  end

  test 'redirect to weight show when deleting a wrestler from weight show' do
    sign_in_owner
    delete_wrestler_from_weight_show_page
    assert_redirected_to "/weights/#{@weight.id}"
  end

  test 'logged in tournament owner should get edit weight page' do
    sign_in_owner
    get_edit
    success
    assert_select 'input[name="weight[tournament_id]"]', count: 0
  end

  test 'logged in tournament delegate should get edit weight page' do
    sign_in_tournament_delegate
    get_edit
    success
  end

  test 'logged in user should not get edit weight page if not owner' do
    sign_in_non_owner
    get_edit
    redirect
  end

  test 'logged school delegate should not get edit weight page if not owner' do
    sign_in_school_delegate
    get_edit
    redirect
  end

  test 'non logged in user should not get edit weight page' do
    get_edit
    redirect
  end

  test 'non logged in user should get post update weight' do
    post_update
    redirect
  end

  test 'logged in user should not post update weight if not owner' do
    sign_in_non_owner
    post_update
    redirect
  end

  test 'logged school delegate should not post update weight if not owner' do
    sign_in_school_delegate
    post_update
    redirect
  end

  test 'logged in tournament owner should post update weight' do
    sign_in_owner
    post_update
    assert_redirected_to tournament_path(@weight.tournament_id)
  end

  test 'logged in tournament delegate should post update weight' do
    sign_in_tournament_delegate
    post_update
    assert_redirected_to tournament_path(@weight.tournament_id)
  end

  test 'logged in tournament owner can create a new weight' do
    sign_in_owner
    new
    success
    assert_select 'input[type=hidden][name="weight[tournament_id]"][value=?]', @tournament.id.to_s
    create
    assert_redirected_to tournament_path(@weight.tournament_id)
  end

  test 'tournament owner can create a weight with full form parameters' do
    sign_in_owner

    assert_difference('Weight.count') do
      post :create, params: { weight: { max: '60000', tournament_id: @tournament.id } }
    end

    assert_redirected_to tournament_path(@tournament)
    weight = @tournament.weights.find_by!(max: 60_000)
    assert_equal @tournament.id, weight.tournament_id
  end

  test 'tournament owner can update a weight without submitting its tournament' do
    sign_in_owner

    assert_no_difference 'Weight.count' do
      patch :update, params: { id: @weight.id, weight: { max: '60000' } }
    end

    assert_redirected_to tournament_path(@tournament)
    assert_equal 60_000, @weight.reload.max
    assert_equal @tournament.id, @weight.tournament_id
  end

  test 'tournament owner can update a weight with full form parameters' do
    sign_in_owner

    patch :update, params: { id: @weight.id, weight: { max: '60000', tournament_id: @tournament.id } }

    assert_redirected_to tournament_path(@tournament)
    assert_equal 60_000, @weight.reload.max
    assert_equal @tournament.id, @weight.tournament_id
  end

  test 'editing a weight cannot move it between tournaments with the same owner' do
    sign_in_owner
    destination = tournaments(:two)
    assert_equal @tournament.user_id, destination.user_id

    assert_no_changes -> { @weight.reload.attributes.slice('max', 'tournament_id') } do
      patch :update, params: { id: @weight.id, weight: { max: '60000', tournament_id: destination.id } }
    end

    redirect
  end

  test 'tournament owner can read a weight with full form parameters' do
    sign_in_owner

    get :show, params: { id: @weight.id, weight: { max: @weight.max, tournament_id: @tournament.id } }

    assert_response :success
  end

  test 'logged in tournament delegate can create a new weight' do
    sign_in_tournament_delegate
    new
    success
    create
    assert_redirected_to tournament_path(@weight.tournament_id)
  end

  test 'logged in user not tournament owner cannot create a weight' do
    sign_in_non_owner
    new
    redirect
    assert_no_difference 'Weight.count' do
      create
    end
    redirect
  end

  test 'logged school delegate not tournament owner cannot create a weight' do
    sign_in_school_delegate
    new
    redirect
    create
    redirect
  end

  test 'logged in tournament owner can destroy a weight' do
    sign_in_owner
    destroy
    assert_redirected_to tournament_path(@tournament.id)
  end

  test 'logged in tournament delegate can destroy a weight' do
    sign_in_tournament_delegate
    destroy
    assert_redirected_to tournament_path(@tournament.id)
  end

  test 'logged in user not tournament owner cannot destroy weight' do
    sign_in_non_owner
    destroy
    redirect
  end

  test 'logged school delegate not tournament owner cannot destroy weight' do
    sign_in_school_delegate
    destroy
    redirect
  end

  test 'logged in tournament owner can calculate a pool' do
    sign_in_owner
    get_pool_order
    assert_redirected_to tournament_path(@tournament.id)
  end

  test 'logged in tournament delegate can calculate a pool' do
    sign_in_tournament_delegate
    get_pool_order
    assert_redirected_to tournament_path(@tournament.id)
  end

  test 'get pool placement persists the order after a corrected result in a locked weight' do
    sign_in_owner
    weight = @tournament.weights.create!(max: 999)
    school = @tournament.schools.first
    first = weight.wrestlers.create!(name: 'First wrestler', school:, pool: 1)
    second = weight.wrestlers.create!(name: 'Second wrestler', school:, pool: 1)
    match = weight.matches.create!(tournament: @tournament, bracket_position: 'Pool', bout_number: 1, round: 1,
                                   w1: first.id, w2: second.id, finished: 1, winner_id: first.id,
                                   win_type: 'Decision', score: '2-0')
    assert_predicate weight, :bracket_edits_locked?

    post :pool_order, params: { id: weight.id, pool_to_order: 1 }
    assert_redirected_to tournament_path(@tournament)
    assert_equal [1, 2], [first.reload.pool_placement, second.reload.pool_placement]

    match.update!(winner_id: second.id, score: '3-0')
    post :pool_order, params: { id: weight.id, pool_to_order: 1 }
    assert_redirected_to tournament_path(@tournament)
    assert_equal [2, 1], [first.reload.pool_placement, second.reload.pool_placement]
  end

  test 'get pool placement rejects invalid and unfinished pools without changing placements' do
    sign_in_owner

    ['', '1junk', '0', '99'].each do |pool|
      assert_no_changes -> { @weight.wrestlers.reload.pluck(:pool_placement) } do
        post :pool_order, params: { id: @weight.id, pool_to_order: pool }
        assert_redirected_to tournament_path(@tournament)
        assert_match(/select a valid pool/i, flash[:alert])
      end
    end
    get_pool_order
    assert_match(/still has matches to finish/i, flash[:alert])
  end

  test 'logged in user not tournament owner cannot calculate a pool' do
    sign_in_non_owner
    get_pool_order
    redirect
  end

  test 'logged school delegate not tournament owner cannot calculate a pool' do
    sign_in_school_delegate
    get_pool_order
    redirect
  end

  # SHOW PAGE PERMISSIONS WHEN TOURNAMENT IS NOT PUBLIC
  test 'logged in school delegate cannot get show page when tournament is not public' do
    @tournament.is_public = false
    @tournament.save
    sign_in_school_delegate
    get_show
    redirect
  end

  test 'logged in user cannot get show page when tournament is not public' do
    @tournament.is_public = false
    @tournament.save
    sign_in_non_owner
    get_show
    redirect
  end

  test 'logged in tournament delegate can get show page when tournament is not public' do
    @tournament.is_public = false
    @tournament.save
    sign_in_tournament_delegate
    get_show
    success
  end

  test 'logged in tournament owner can get show page when tournament is not public' do
    @tournament.is_public = false
    @tournament.save
    sign_in_owner
    get_show
    success
  end

  test 'non logged in user cannot get show page when tournament is not public' do
    @tournament.is_public = false
    @tournament.save
    get_show
    redirect
  end

  # SHOW PAGE PERMISSIONS WHEN TOURNAMENT IS PUBLIC
  test 'logged in school delegate can get show page when tournament is public' do
    @tournament.is_public = true
    @tournament.save
    sign_in_school_delegate
    get_show
    success
  end

  test 'logged in user can get show page when tournament is public' do
    @tournament.is_public = true
    @tournament.save
    sign_in_non_owner
    get_show
    success
  end

  test 'logged in tournament delegate can get show page when tournament is public' do
    @tournament.is_public = true
    @tournament.save
    sign_in_tournament_delegate
    get_show
    success
  end

  test 'logged in tournament owner can get show page when tournament is public' do
    @tournament.is_public = true
    @tournament.save
    sign_in_owner
    get_show
    success
  end

  test 'non logged in user can get show page when tournament is public' do
    @tournament.is_public = true
    @tournament.save
    get_show
    success
  end
  # END SHOW PAGE PERMISSIONS

  test 'view wegiht' do
    get :show, params: { id: 1 }
    success
  end

  test 'tournament owner can update wrestler seeds' do
    @tournament.is_public = true
    @tournament.save
    sign_in_owner

    # Prepare updated seed data for wrestlers
    updated_seeds = {
      @wrestler.id.to_s => { original_seed: '5' },
      @weight.wrestlers.second.id.to_s => { original_seed: '6' },
      @weight.wrestlers.third.id.to_s => { original_seed: '7' }
    }

    # Submit the form with the updated seeds
    post :show, params: { id: @weight.id, wrestler: updated_seeds }

    # Check if response is successful
    assert_redirected_to weight_path(@weight.id)

    # Reload wrestlers to verify changes
    @wrestler.reload
    @weight.wrestlers.second.reload
    @weight.wrestlers.third.reload

    # Verify seeds are updated
    assert_equal 5, @wrestler.original_seed
    assert_equal 6, @weight.wrestlers.second.original_seed
    assert_equal 7, @weight.wrestlers.third.original_seed
  end

  test 'tournament delegate can update wrestler seeds' do
    @tournament.is_public = true
    @tournament.save
    sign_in_tournament_delegate

    # Prepare updated seed data for wrestlers
    updated_seeds = {
      @wrestler.id.to_s => { original_seed: '8' },
      @weight.wrestlers.second.id.to_s => { original_seed: '9' },
      @weight.wrestlers.third.id.to_s => { original_seed: '10' }
    }

    # Submit the form with the updated seeds
    post :show, params: { id: @weight.id, wrestler: updated_seeds }

    # Check if response is successful
    assert_redirected_to weight_path(@weight.id)

    # Reload wrestlers to verify changes
    @wrestler.reload
    @weight.wrestlers.second.reload
    @weight.wrestlers.third.reload

    # Verify seeds are updated
    assert_equal 8, @wrestler.original_seed
    assert_equal 9, @weight.wrestlers.second.original_seed
    assert_equal 10, @weight.wrestlers.third.original_seed
  end

  test 'unauthorized user cannot update wrestler seeds' do
    @tournament.is_public = true
    @tournament.save
    sign_in_non_owner

    # Prepare updated seed data for wrestlers
    updated_seeds = {
      @wrestler.id.to_s => { original_seed: '11' },
      @weight.wrestlers.second.id.to_s => { original_seed: '12' }
    }

    # Attempt to submit the form
    post :show, params: { id: @weight.id, wrestler: updated_seeds }

    # Check if user is redirected due to lack of permissions
    assert_redirected_to '/static_pages/not_allowed'

    # Verify seeds are not updated
    @wrestler.reload
    @weight.wrestlers.second.reload
    assert_not_equal 11, @wrestler.original_seed
    assert_not_equal 12, @weight.wrestlers.second.original_seed
  end

  test 'non logged in user cannot update wrestler seeds' do
    @tournament.is_public = true
    @tournament.save

    # Prepare updated seed data for wrestlers
    updated_seeds = {
      @wrestler.id.to_s => { original_seed: '11' },
      @weight.wrestlers.second.id.to_s => { original_seed: '12' }
    }

    # Attempt to submit the form
    post :show, params: { id: @weight.id, wrestler: updated_seeds }

    # Check if user is redirected due to lack of permissions
    assert_redirected_to '/static_pages/not_allowed'

    # Verify seeds are not updated
    @wrestler.reload
    @weight.wrestlers.second.reload
    assert_not_equal 11, @wrestler.original_seed
    assert_not_equal 12, @weight.wrestlers.second.original_seed
  end
end
