# frozen_string_literal: true

require 'test_helper'

class WrestlersControllerTest < ActionController::TestCase
  # Remove Devise helpers since we're no longer using Devise
  # include Devise::Test::ControllerHelpers

  setup do
    @tournament = Tournament.find(1)
    @tournament.update(is_public: true)
    @school = @tournament.schools.first
    @school.update(permission_key: SecureRandom.uuid)
    @wrestler = @school.wrestlers.first
  end

  def create
    post :create, params: { wrestler: { name: 'Testaasdf', weight_id: 1, school_id: 1 } }
  end

  def full_form_attributes
    {
      name: 'Full Form Wrestler', school_id: @school.id, weight_id: @wrestler.weight_id,
      season_win: '12', season_loss: '3', criteria: 'District qualifier',
      extra: '1', auto_medical_forfeit: '0'
    }
  end

  def assert_full_form_wrestler_persisted
    wrestler = @school.wrestlers.find_by!(name: 'Full Form Wrestler')
    assert_equal @wrestler.weight_id, wrestler.weight_id
    assert_equal 12, wrestler.season_win
    assert_equal 3, wrestler.season_loss
    assert_equal 'District qualifier', wrestler.criteria
    assert_predicate wrestler, :extra?
    assert_not_predicate wrestler, :auto_medical_forfeit?
  end

  def new
    get :new, params: { school: 1 }
  end

  def post_update
    patch :update, params: { id: @wrestler.id, wrestler: { name: @wrestler.name, weight_id: 1, school_id: 1 } }
  end

  def post_update_pool(pool: 2)
    post :update_pool, params: { wrestler: { id: @wrestler.id, pool: pool } }
  end

  def set_up_pool_move
    @wrestler.weight.wrestlers.last.update!(pool: 2)
    2.times { |index| @wrestler.weight.wrestlers.create!(name: "Pool Wrestler #{index}", school: @school, pool: 2) }
  end

  def destroy
    delete :destroy, params: { id: @wrestler.id }
  end

  def get_edit
    get :edit, params: { id: @wrestler.id }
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

  def assert_ads_hidden
    assert_no_match(/blocked_message/, response.body)
    assert_no_match(/adsbygoogle/, response.body)
  end

  def assert_ads_visible
    assert_match(/blocked_message/, response.body)
  end

  test 'logged in tournament owner should get edit wrestler page' do
    sign_in_owner
    get_edit
    success
    assert_select 'input[name="wrestler[auto_medical_forfeit]"]'
  end

  test 'tournament owner can update wrestler medical forfeit' do
    sign_in_owner

    patch :update, params: { id: @wrestler.id, wrestler: { school_id: @school.id, auto_medical_forfeit: '1' } }

    assert_redirected_to school_path(@school.id)
    assert_predicate @wrestler.reload, :auto_medical_forfeit?
  end

  test 'logged in tournament delegate should get edit wrestler page' do
    sign_in_tournament_delegate
    get_edit
    success
  end

  test 'logged in school delegate should get edit wrestler page' do
    sign_in_school_delegate
    get_edit
    success
  end

  test 'logged in user should not get edit wrestler page if not owner' do
    sign_in_non_owner
    get_edit
    redirect
  end

  test 'non logged in user should not get edit wrestler page' do
    get_edit
    redirect
  end

  test 'non logged in user should get post update wrestler' do
    post_update
    redirect
  end

  test 'logged in user should not post update wrestler if not owner' do
    sign_in_non_owner
    post_update
    redirect
  end

  test 'logged in tournament owner should post update wrestler' do
    sign_in_owner
    post_update
    assert_redirected_to school_path(@school.id)
  end

  test 'logged in tournament delegate should post update wrestler' do
    sign_in_tournament_delegate
    post_update
    assert_redirected_to school_path(@school.id)
  end

  test 'logged in school delegate should post update wrestler' do
    sign_in_school_delegate
    post_update
    assert_redirected_to school_path(@school.id)
  end

  test 'tournament owner can move wrestler to another pool' do
    sign_in_owner
    set_up_pool_move

    post_update_pool

    assert_redirected_to weight_path(@wrestler.weight)
    assert_equal 2, @wrestler.reload.pool
  end

  test 'tournament delegate can move wrestler to another pool' do
    sign_in_tournament_delegate
    set_up_pool_move

    post_update_pool

    assert_redirected_to weight_path(@wrestler.weight)
    assert_equal 2, @wrestler.reload.pool
  end

  test 'school delegate cannot move wrestler to another pool' do
    sign_in_school_delegate
    set_up_pool_move

    post_update_pool

    redirect
    assert_equal 1, @wrestler.reload.pool
  end

  test 'unrelated user cannot move wrestler to another pool' do
    sign_in_non_owner
    set_up_pool_move

    post_update_pool

    redirect
    assert_equal 1, @wrestler.reload.pool
  end

  test 'pool moves reject blank, malformed, out of range and current pools' do
    sign_in_owner
    set_up_pool_move

    ['', '2junk', 0, 3, 1].each do |destination|
      assert_no_changes -> { @wrestler.reload.pool } do
        post_update_pool(pool: destination)
        assert_redirected_to weight_path(@wrestler.weight)
        assert_match(/select a different pool/i, flash[:alert])
      end
    end
  end

  test 'pool moves reject a full destination' do
    sign_in_owner
    set_up_pool_move
    @wrestler.weight.wrestlers.create!(name: 'Fourth wrestler in pool 2', school: @school, pool: 2)

    assert_no_changes -> { @wrestler.reload.pool } do
      post_update_pool
      assert_match(/select a different pool/i, flash[:alert])
    end
  end

  test 'pool moves are allowed after BYEs and lock after a non-bye result in the same weight' do
    sign_in_owner
    set_up_pool_move
    other_weight_match = @tournament.matches.where.not(weight_id: @wrestler.weight_id).where.not(w1: nil).first!
    other_weight_match.update!(finished: 1, winner_id: other_weight_match.w1, win_type: 'Decision', score: '2-0')
    @wrestler.weight.matches.create!(tournament: @tournament, bracket_position: 'Pool', w1: @wrestler.id,
                                     loser2_name: 'BYE', finished: 1, winner_id: @wrestler.id, win_type: 'BYE', score: '')
    post_update_pool
    assert_equal 2, @wrestler.reload.pool

    match = @wrestler.weight.matches.find_by!(bout_number: 1000)
    match.update!(finished: 1, winner_id: match.w1, win_type: 'Decision', score: '2-0')

    assert_no_changes -> { @wrestler.reload.pool } do
      post_update_pool(pool: 1)
      assert_match(/bracket edits are locked/i, flash[:alert])
    end
  end

  test 'logged in tournament owner can create a new wrestler' do
    sign_in_owner
    new
    success
    create
    assert_redirected_to school_path(@school.id)
  end

  test 'tournament owner can create a wrestler with full form parameters' do
    sign_in_owner

    assert_difference('Wrestler.count') do
      post :create, params: { wrestler: full_form_attributes }
    end

    assert_redirected_to school_path(@school)
    assert_full_form_wrestler_persisted
  end

  test 'school permission key can create a wrestler with full form parameters' do
    assert_difference('Wrestler.count') do
      post :create, params: { wrestler: full_form_attributes.merge(school_permission_key: @school.permission_key) }
    end

    assert_redirected_to school_path(@school, school_permission_key: @school.permission_key)
    assert_full_form_wrestler_persisted
  end

  test 'school permission key can read a wrestler with full form parameters' do
    @tournament.update!(is_public: false)

    get :show, params: { id: @wrestler.id,
                         wrestler: full_form_attributes.merge(school_permission_key: @school.permission_key) }

    assert_response :success
  end

  test 'school permission key can read a wrestler using nested id and sibling parameters' do
    @tournament.update!(is_public: false)

    get :show, params: { id: @wrestler.id,
                         wrestler: { id: @wrestler.id, name: @wrestler.name, school_permission_key: @school.permission_key } }

    assert_response :success
  end

  test 'tournament owner can open new wrestler using nested id and sibling parameters' do
    sign_in_owner

    get :new, params: { wrestler: { id: @wrestler.id, name: @wrestler.name } }

    assert_response :success
  end

  test 'logged in tournament delegate can create a new wrestler' do
    sign_in_tournament_delegate
    new
    success
    create
    assert_redirected_to school_path(@school.id)
  end

  test 'logged in school delegate can create a new wrestler' do
    sign_in_school_delegate
    new
    success
    create
    assert_redirected_to school_path(@school.id)
  end

  test 'logged in user not tournament owner cannot create a wrestler' do
    sign_in_non_owner
    new
    redirect
    create
    redirect
  end

  test 'logged in tournament owner can destroy a wrestler' do
    sign_in_owner
    destroy
    assert_redirected_to school_path(@school.id)
  end

  test 'logged in tournament delegate can destroy a wrestler' do
    sign_in_tournament_delegate
    destroy
    assert_redirected_to school_path(@school.id)
  end

  test 'logged in school delegate can destroy a wrestler' do
    sign_in_school_delegate
    destroy
    assert_redirected_to school_path(@school.id)
  end

  test 'logged in user not tournament owner cannot destroy wrestler' do
    sign_in_non_owner
    destroy
    redirect
  end

  # View wrestler based on tournament.is_public

  test 'a non logged in user can view wrestler when tournament is_public is true' do
    get :show, params: { id: @wrestler.id }
    success
  end

  test 'a non logged in user cannot view wrestler when tournament is_public is false' do
    @tournament.update(is_public: false)
    get :show, params: { id: @wrestler.id }
    redirect
  end

  test 'a logged in user non tournament owner cannot view wrestler when tournament is_public is false' do
    @tournament.update(is_public: false)
    sign_in_non_owner
    get :show, params: { id: @wrestler.id }
    redirect
  end

  test 'a logged in user tournament owner can view wrestler when tournament is_public is false' do
    @tournament.update(is_public: false)
    sign_in_owner
    get :show, params: { id: @wrestler.id }
    success
  end

  test 'a logged in user school delgate can view wrestler when tournament is_public is false' do
    @tournament.update(is_public: false)
    sign_in_school_delegate
    get :show, params: { id: @wrestler.id }
    success
  end

  test 'a logged in user tournament delgate can view wrestler when tournament is_public is false' do
    @tournament.update(is_public: false)
    sign_in_tournament_delegate
    get :show, params: { id: @wrestler.id }
    success
  end

  # school permission key tests

  test 'a non logged in user with VALID school permission key can view wrestler when tournament is_public is false' do
    valid_key = @school.permission_key
    @tournament.update(is_public: false)
    get :show, params: { id: @wrestler.id, school_permission_key: valid_key }
    success
  end

  test 'a non logged in user with INVALID school permission key cannot view wrestler when tournament is_public is false' do
    @tournament.update(is_public: false)
    get :show, params: { id: @wrestler.id, school_permission_key: 'INVALID-KEY' }
    redirect
  end

  test 'non logged in user with VALID key can get edit wrestler page' do
    valid_key = @school.permission_key
    get :edit, params: { id: @wrestler.id, school_permission_key: valid_key }
    success
  end

  test 'non logged in user with INVALID key cannot get edit wrestler page' do
    get :edit, params: { id: @wrestler.id, school_permission_key: 'INVALID-KEY' }
    redirect
  end

  test 'non logged in user with VALID key can post update wrestler' do
    valid_key = @school.permission_key
    # The form includes school_permission_key as part of wrestler_params
    patch :update, params: { id: @wrestler.id, wrestler: { name: 'New Name', school_id: @school.id, school_permission_key: valid_key } }
    assert_redirected_to school_path(@school.id, school_permission_key: valid_key)
  end

  test 'non logged in user with INVALID key cannot post update wrestler' do
    patch :update, params: { id: @wrestler.id, wrestler: { name: 'New Name', school_id: @school.id }, school_permission_key: 'INVALID-KEY' }
    redirect
  end

  test 'non logged in user with VALID key can create a new wrestler' do
    valid_key = @school.permission_key

    get :new, params: { school: @school.id, school_permission_key: valid_key }
    success
    # The form includes school_permission_key as part of wrestler_params
    post :create, params: { wrestler: { name: 'Test from Key', weight_id: 1, school_id: @school.id, school_permission_key: valid_key } }
    assert_redirected_to school_path(@school.id, school_permission_key: valid_key)
  end

  test 'non logged in user with INVALID key cannot create a new wrestler' do
    get :new, params: { school: @school.id, school_permission_key: 'INVALID-KEY' }
    redirect
    post :create, params: { wrestler: { name: 'Test from Key', weight_id: 1, school_id: @school.id }, school_permission_key: 'INVALID-KEY' }
    redirect
  end

  test 'non logged in user with VALID key can destroy a wrestler' do
    valid_key = @school.permission_key
    delete :destroy, params: { id: @wrestler.id, school_permission_key: valid_key }
    assert_redirected_to school_path(@school.id, school_permission_key: valid_key)
  end

  test 'non logged in user with INVALID key cannot destroy a wrestler' do
    delete :destroy, params: { id: @wrestler.id, school_permission_key: 'INVALID-KEY' }
    redirect
  end

  test 'non logged in user with VALID key can view a wrestler' do
    valid_key = @school.permission_key
    get :show, params: { id: @wrestler.id, school_permission_key: valid_key }
    success
  end

  test 'non logged in user with INVALID key cannot view a wrestler' do
    @tournament.update(is_public: false)
    get :show, params: { id: @wrestler.id, school_permission_key: 'INVALID-KEY' }
    redirect
  end

  test "show page with valid school_permission_key includes it in 'Back to School' link" do
    valid_key = @school.permission_key
    get :show, params: { id: @wrestler.id, school_permission_key: valid_key }
    success

    # The link is typically: /schools/:id?school_permission_key=valid_key
    # 'Back to Central Crossing' or similar text
    assert_select 'a[href=?]', school_path(@school, school_permission_key: valid_key), text: /Back to/
  end

  test "show page with NO key does not include it in 'Back to School' link" do
    get :show, params: { id: @wrestler.id }
    success

    assert_select 'a[href=?]', school_path(@school), text: /Back to/
  end

  test 'ads are hidden on wrestler new' do
    sign_in_owner
    new
    success
    assert_ads_hidden
  end

  test 'ads are hidden on wrestler edit' do
    sign_in_owner
    get_edit
    success
    assert_ads_hidden
  end

  test 'ads are hidden on wrestler new with school permission key' do
    valid_key = @school.permission_key
    get :new, params: { school: @school.id, school_permission_key: valid_key }
    success
    assert_ads_hidden
  end

  test 'ads are hidden on wrestler edit with school permission key' do
    valid_key = @school.permission_key
    get :edit, params: { id: @wrestler.id, school_permission_key: valid_key }
    success
    assert_ads_hidden
  end

  test 'ads are visible on wrestler show' do
    sign_in_owner
    get :show, params: { id: @wrestler.id }
    success
    assert_ads_visible
  end
end
