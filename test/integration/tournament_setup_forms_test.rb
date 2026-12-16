# frozen_string_literal: true

require 'test_helper'

class TournamentSetupFormsTest < ActionDispatch::IntegrationTest
  TURBO_HEADERS = { 'Accept' => 'text/vnd.turbo-stream.html, text/html' }.freeze
  TOURNAMENT_FIELDS = %i[name address director director_email date tournament_type].freeze
  WRESTLER_FIELDS = %i[name school_id weight_id].freeze

  setup do
    @tournament = tournaments(:one)
    @school = schools(:one)
    @weight = weights(:one)
    @wrestler = wrestlers(:tournament_1_wrestler_1)
  end

  TOURNAMENT_FIELDS.each do |field|
    test "new and edit tournament forms reject a blank #{field}" do
      log_in_owner
      attributes = @tournament.attributes.symbolize_keys.slice(*TOURNAMENT_FIELDS).merge(field => '')
      error = "#{Tournament.human_attribute_name(field)} can't be blank"

      assert_no_difference('Tournament.count') do
        post tournaments_path, params: { tournament: attributes }, headers: TURBO_HEADERS
      end
      assert_form_error(tournaments_path, error)

      assert_no_changes -> { @tournament.reload.attributes } do
        patch tournament_path(@tournament), params: { tournament: attributes.merge(is_public: '0') }, headers: TURBO_HEADERS
      end
      assert_form_error(tournament_path(@tournament), error)
    end

    test "creating a tournament requires #{field} when that field is omitted" do
      log_in_owner
      attributes = @tournament.attributes.symbolize_keys.slice(*TOURNAMENT_FIELDS).except(field)

      assert_no_difference('Tournament.count') do
        post tournaments_path, params: { tournament: attributes }, headers: TURBO_HEADERS
      end

      assert_form_error(tournaments_path, "#{Tournament.human_attribute_name(field)} can't be blank")
    end
  end

  WRESTLER_FIELDS.each do |field|
    test "new and edit wrestler forms reject a blank #{field}" do
      log_in_owner
      get new_wrestler_path(school: @school.id)
      assert_response :success
      school_context = css_select('form input[name="school"]').sole['value']
      attributes = @wrestler.attributes.symbolize_keys.slice(*WRESTLER_FIELDS).merge(field => '')
      error = "#{Wrestler.human_attribute_name(field)} can't be blank"

      assert_no_difference('Wrestler.count') do
        post wrestlers_path, params: { school: school_context, wrestler: attributes }, headers: TURBO_HEADERS
      end
      assert_form_error(wrestlers_path, error)
      assert_select 'input[name=school][value=?]', @school.id.to_s
      assert_select 'select[name="wrestler[weight_id]"] option[value=?]', @weight.id.to_s, text: @weight.max.to_s

      assert_no_changes -> { @wrestler.reload.attributes } do
        patch wrestler_path(@wrestler), params: { wrestler: attributes.merge(criteria: 'Unsaved') }, headers: TURBO_HEADERS
      end
      assert_form_error(wrestler_path(@wrestler), error)
      assert_select 'select[name="wrestler[school_id]"] option[value=?]', @school.id.to_s, text: @school.name
    end

    test "creating a wrestler requires #{field} when that field is omitted" do
      log_in_owner
      attributes = @wrestler.attributes.symbolize_keys.slice(*WRESTLER_FIELDS).except(field)

      assert_no_difference('Wrestler.count') do
        post wrestlers_path, params: { school: @school.id, wrestler: attributes }, headers: TURBO_HEADERS
      end

      assert_form_error(wrestlers_path, "#{Wrestler.human_attribute_name(field)} can't be blank")
    end
  end

  test 'tournament visibility is public only while checked and changes guest access' do
    log_in_owner
    guest = open_session

    patch tournament_path(@tournament), params: { tournament: { is_public: '0' } }
    assert_redirected_to tournament_path(@tournament)
    assert_equal false, @tournament.reload.is_public
    guest.get up_matches_path(@tournament)
    guest.assert_redirected_to '/static_pages/not_allowed'

    patch tournament_path(@tournament), params: { tournament: { is_public: '1' } }
    assert_redirected_to tournament_path(@tournament)
    assert_equal true, @tournament.reload.is_public
    guest.get up_matches_path(@tournament)
    guest.assert_response :success

    patch tournament_path(@tournament), params: { tournament: { name: 'Renamed tournament' } }
    assert_redirected_to tournament_path(@tournament)
    assert_equal true, @tournament.reload.is_public
  end

  test 'the tournament form rejects an invalid date' do
    log_in_owner
    attributes = @tournament.attributes.symbolize_keys.slice(*TOURNAMENT_FIELDS).merge(date: '2026-02-30')

    assert_no_difference('Tournament.count') do
      post tournaments_path, params: { tournament: attributes }, headers: TURBO_HEADERS
    end
    assert_form_error(tournaments_path, "Date can't be blank")
  end

  %i[extra auto_medical_forfeit].each do |flag|
    test "wrestler form checks and unchecks #{flag}, and omission preserves it" do
      log_in_owner

      patch wrestler_path(@wrestler), params: { wrestler: { flag => '1' } }
      assert_redirected_to school_path(@school)
      assert_equal true, @wrestler.reload.public_send(flag)

      patch wrestler_path(@wrestler), params: { wrestler: { name: 'Renamed wrestler' } }
      assert_redirected_to school_path(@school)
      assert_equal true, @wrestler.reload.public_send(flag)

      patch wrestler_path(@wrestler), params: { wrestler: { flag => '0' } }
      assert_redirected_to school_path(@school)
      assert_equal false, @wrestler.reload.public_send(flag)
    end
  end

  test 'wrestler form distinguishes omitted optional details from blank details' do
    log_in_owner
    original_details = @wrestler.attributes.slice('season_win', 'season_loss', 'criteria')

    patch wrestler_path(@wrestler), params: { wrestler: { name: 'Renamed wrestler' } }
    assert_redirected_to school_path(@school)
    assert_equal original_details, @wrestler.reload.attributes.slice(*original_details.keys)

    patch wrestler_path(@wrestler), params: { wrestler: { season_win: '', season_loss: '', criteria: '' } }
    assert_redirected_to school_path(@school)
    assert_nil @wrestler.reload.season_win
    assert_nil @wrestler.season_loss
    assert_equal '', @wrestler.criteria
  end

  test 'wrestler form accepts one season record field set to zero' do
    log_in_owner
    attributes = { name: 'New wrestler', school_id: @school.id, weight_id: @weight.id, season_win: '0' }

    assert_difference 'Wrestler.count', 1 do
      post wrestlers_path, params: { wrestler: attributes }
    end
    wrestler = @weight.wrestlers.find_by!(name: attributes[:name])
    assert_equal 0, wrestler.season_win
    assert_nil wrestler.season_loss
  end

  test 'wrestler form cannot change a pool through the ordinary profile update' do
    log_in_owner
    @wrestler.update!(pool: 1)
    patch wrestler_path(@wrestler), params: { wrestler: { name: 'Renamed wrestler', pool: '2' } }

    assert_redirected_to school_path(@school)
    assert_equal 'Renamed wrestler', @wrestler.reload.name
    assert_equal 1, @wrestler.pool
  end

  test 'school permission key still grants access after invalid wrestler create and update' do
    key = 'school+permission/key'
    @tournament.update!(is_public: false)
    @school.update!(permission_key: key)
    school_url = school_path(@school, school_permission_key: key)
    attributes = { name: '', school_id: @school.id, weight_id: @weight.id, school_permission_key: key }

    assert_no_difference('Wrestler.count') do
      post wrestlers_path, params: { wrestler: attributes }, headers: TURBO_HEADERS
    end
    assert_form_error(wrestlers_path, "Name can't be blank")
    assert_select 'a[href=?]', school_url, text: "Back to #{@school.name}"
    attributes[:school_permission_key] = css_select('input[name="wrestler[school_permission_key]"]').sole['value']

    assert_difference('Wrestler.count', 1) do
      post wrestlers_path, params: { wrestler: attributes.merge(name: 'New wrestler') }, headers: TURBO_HEADERS
    end
    assert_redirected_to school_url
    follow_redirect!
    assert_response :success

    assert_no_changes -> { @wrestler.reload.attributes } do
      patch wrestler_path(@wrestler), params: { wrestler: attributes }, headers: TURBO_HEADERS
    end
    assert_form_error(wrestler_path(@wrestler), "Name can't be blank")
    assert_select 'a[href=?]', school_url, text: "Back to #{@school.name}"
    attributes[:school_permission_key] = css_select('input[name="wrestler[school_permission_key]"]').sole['value']

    patch wrestler_path(@wrestler), params: { wrestler: attributes.merge(name: 'Updated wrestler') }, headers: TURBO_HEADERS
    assert_redirected_to school_url
    assert_equal 'Updated wrestler', @wrestler.reload.name
  end

  test 'new and edit school forms reject a blank name and retain the entered email' do
    log_in_owner
    attributes = { name: '', email: 'coach@example.com', tournament_id: @tournament.id }

    assert_no_difference('School.count') do
      post schools_path, params: { school: attributes }, headers: TURBO_HEADERS
    end
    assert_form_error(schools_path, "Name can't be blank")
    assert_select 'input[name="school[email]"][value=?]', attributes[:email]

    assert_no_changes -> { @school.reload.attributes } do
      patch school_path(@school), params: { school: attributes }, headers: TURBO_HEADERS
    end
    assert_form_error(school_path(@school), "Name can't be blank")
    assert_select 'input[name="school[email]"][value=?]', attributes[:email]
  end

  test 'school email remains unchanged when omitted and can be cleared explicitly' do
    log_in_owner
    @school.update!(email: 'coach@example.com')

    patch school_path(@school), params: { school: { name: 'Renamed school' } }
    assert_redirected_to tournament_path(@tournament)
    assert_equal 'coach@example.com', @school.reload.email

    patch school_path(@school), params: { school: { email: '' } }
    assert_redirected_to tournament_path(@tournament)
    assert_equal '', @school.reload.email
  end

  test 'a school can be created with the optional email blank or omitted' do
    log_in_owner

    [{}, { email: '' }].each_with_index do |optional_fields, index|
      name = "New school #{index}"
      assert_difference('School.count', 1) do
        post schools_path, params: { school: { name: name, tournament_id: @tournament.id }.merge(optional_fields) }
      end

      assert_redirected_to tournament_path(@tournament)
      assert_predicate @tournament.schools.find_by!(name: name).email, :blank?
    end
  end

  test 'a school permission key cannot move the school to another tournament' do
    @school.update!(permission_key: 'school+permission/key')
    destination = tournaments(:two)

    assert_no_changes -> { @school.reload.attributes } do
      patch school_path(@school), params: {
        school_permission_key: @school.permission_key,
        school: { tournament_id: destination.id, email: 'coach@example.com' }
      }
    end

    assert_redirected_to '/static_pages/not_allowed'
  end

  test 'the new wrestler form rejects a weight from another tournament' do
    log_in_owner
    other_weight = tournaments(:two).weights.create!(max: 107)

    assert_no_difference('Wrestler.count') do
      post wrestlers_path, params: { wrestler: { name: 'New wrestler', school_id: @school.id, weight_id: other_weight.id } },
                           headers: TURBO_HEADERS
    end

    assert_form_error(wrestlers_path, 'Weight must belong to this tournament')
    assert_select 'select[name="wrestler[weight_id]"] option[value=?]', other_weight.id.to_s, count: 0
  end

  test 'the new wrestler form explains why it cannot be submitted without weight classes' do
    log_in_owner
    school = tournaments(:two).schools.create!(name: 'School with no weight classes')

    get new_wrestler_path(school: school.id)

    assert_response :success
    assert_select 'form[action=?]', wrestlers_path do
      assert_select 'p', text: 'Add a weight class before adding a wrestler.'
      assert_select 'select[name="wrestler[weight_id]"][disabled]'
      assert_select 'input[type=submit][disabled]'
    end
  end

  test 'new and edit weight forms reject a blank limit and retain the tournament' do
    log_in_owner
    attributes = { max: '', tournament_id: @tournament.id }

    assert_no_difference('Weight.count') do
      post weights_path, params: { weight: attributes }, headers: TURBO_HEADERS
    end
    assert_form_error(weights_path, "Max can't be blank")
    assert_select 'input[name="weight[tournament_id]"][value=?]', @tournament.id.to_s

    assert_no_changes -> { @weight.reload.attributes } do
      patch weight_path(@weight), params: { weight: attributes }, headers: TURBO_HEADERS
    end
    assert_form_error(weight_path(@weight), "Max can't be blank")
    assert_select 'input[name="weight[tournament_id]"][value=?]', @tournament.id.to_s
  end

  test 'new and edit weight forms preserve decimal limits' do
    log_in_owner
    get new_weight_path(tournament: @tournament.id)
    assert_response :success
    assert_select 'input[type=number][name="weight[max]"][step=any]'

    post weights_path, params: { weight: { max: '101.5', tournament_id: @tournament.id } }
    assert_redirected_to tournament_path(@tournament)
    weight = @tournament.weights.find_by!(max: BigDecimal('101.5'))

    patch weight_path(weight), params: { weight: { max: '103.7', tournament_id: @tournament.id } }
    assert_redirected_to tournament_path(@tournament)
    assert_equal BigDecimal('103.7'), weight.reload.max
  end

  test 'new and edit mat forms reject a blank name and retain the tournament' do
    log_in_owner
    mat = mats(:one)
    attributes = { name: '', tournament_id: @tournament.id }

    assert_no_difference('Mat.count') do
      post mats_path, params: { mat: attributes }, headers: TURBO_HEADERS
    end
    assert_form_error(mats_path, "Name can't be blank")
    assert_select 'input[name="mat[tournament_id]"][value=?]', @tournament.id.to_s

    assert_no_changes -> { mat.reload.attributes } do
      patch mat_path(mat), params: { mat: attributes }, headers: TURBO_HEADERS
    end
    assert_form_error(mat_path(mat), "Name can't be blank")
    assert_select 'input[name="mat[tournament_id]"][value=?]', @tournament.id.to_s
  end

  test 'school, weight, and mat creation require their visible fields when omitted' do
    log_in_owner
    [
      [School, schools_path, :name],
      [Weight, weights_path, :max],
      [Mat, mats_path, :name]
    ].each do |model, path, field|
      assert_no_difference -> { model.count } do
        post path, params: { model.model_name.param_key => { tournament_id: @tournament.id } }, headers: TURBO_HEADERS
      end

      assert_form_error(path, "#{model.human_attribute_name(field)} can't be blank")
    end
  end

  test 'partial school, weight, and mat edits keep their required fields and tournament' do
    log_in_owner
    mat = mats(:one)
    school_name = @school.name
    patch school_path(@school), params: { school: { email: 'coach@example.com' } }
    assert_redirected_to tournament_path(@tournament)
    assert_equal [school_name, @tournament.id], @school.reload.values_at(:name, :tournament_id)

    patch weight_path(@weight), params: { weight: { max: '111.5' } }
    assert_redirected_to tournament_path(@tournament)
    assert_equal [BigDecimal('111.5'), @tournament.id], @weight.reload.values_at(:max, :tournament_id)

    patch mat_path(mat), params: { mat: { name: '2B' } }
    assert_redirected_to tournament_path(@tournament)
    assert_equal ['2B', @tournament.id], mat.reload.values_at(:name, :tournament_id)
  end

  test 'weigh-in referee can be entered and cleared, and omitted tournament updates preserve it' do
    log_in_owner
    get "/tournaments/#{@tournament.id}/weigh_in"
    assert_response :success
    assert_select 'form[action=?] input[name="tournament[weigh_in_ref]"]', tournament_path(@tournament)

    patch tournament_path(@tournament), params: { tournament: { weigh_in_ref: 'Referee Smith' } }
    assert_redirected_to tournament_path(@tournament)
    assert_equal 'Referee Smith', @tournament.reload.weigh_in_ref

    patch tournament_path(@tournament), params: { tournament: { name: 'Renamed tournament' } }
    assert_redirected_to tournament_path(@tournament)
    assert_equal 'Referee Smith', @tournament.reload.weigh_in_ref

    patch tournament_path(@tournament), params: { tournament: { weigh_in_ref: '' } }
    assert_redirected_to tournament_path(@tournament)
    assert_equal '', @tournament.reload.weigh_in_ref
  end

  private

  def log_in_owner
    owner = users(:one)
    sign_in(owner)
    post login_path, params: { session: { email: owner.email, password: 'password' } }
  end

  def assert_form_error(action, error)
    assert_response :unprocessable_content
    assert_select 'form[action=?] #error_explanation li', action, text: error
  end
end
