# frozen_string_literal: true

require 'test_helper'

class TournamentWeightReplacementTest < ActionDispatch::IntegrationTest
  setup do
    @tournament = tournaments(:one)
    @replacement_path = create_custom_weights_tournament_path(@tournament)
    @previous_forgery_protection = TournamentsController.allow_forgery_protection
    TournamentsController.allow_forgery_protection = true
  end

  teardown do
    TournamentsController.allow_forgery_protection = @previous_forgery_protection
  end

  test 'creating custom weights is routed only for post' do
    assert_recognizes({ controller: 'tournaments', action: 'create_custom_weights', id: @tournament.id.to_s },
                      { path: @replacement_path, method: :post })
    %i[get head].each do |method|
      assert_raises(ActionController::RoutingError) { Rails.application.routes.recognize_path(@replacement_path, method:) }
    end
  end

  test 'the owner can replace weights using the director form' do
    log_in_owner
    preset = Weight::HS_WEIGHT_CLASSES
    old_weight_ids = @tournament.weights.ids

    post @replacement_path, params: { customValue: preset, authenticity_token: director_form_token }

    assert_response :see_other
    assert_redirected_to @tournament
    assert_equal preset.split(',').map(&:to_i), @tournament.weights.order(:max).pluck(:max)
    assert_empty old_weight_ids & @tournament.weights.ids
    assert_empty @tournament.wrestlers
    assert_empty @tournament.matches
  end

  test 'creating custom weights requires an authenticity token even for the owner' do
    log_in_owner

    assert_no_changes -> { existing_ids } do
      post @replacement_path, params: { customValue: Weight::HS_WEIGHT_CLASSES }
    end
    assert_response :unprocessable_content
  end

  test 'invalid custom weight lists leave existing weights and wrestlers intact' do
    log_in_owner
    token = director_form_token

    [nil, '', '106,', '106,invalid', '106,106.0', '106,0', '106,-113'].each do |weight_classes|
      assert_no_changes -> { existing_ids } do
        post @replacement_path, params: { customValue: weight_classes, authenticity_token: token }
      end
      assert_response :see_other
      assert_redirected_to director_tournament_path(@tournament)
      assert_equal 'Enter a list of distinct, positive weight classes.', flash[:alert]
    end
  end

  private

  def log_in_owner
    owner = users(:one)
    owner.update!(password: 'password', password_confirmation: 'password')
    post login_path, params: { session: { email: owner.email, password: 'password' } }
  end

  def existing_ids
    [@tournament.weights.ids, @tournament.wrestlers.ids, @tournament.matches.ids]
  end

  def director_form_token
    get director_tournament_path(@tournament)
    assert_response :success
    form = css_select("form[action='#{@replacement_path}'][method=post][data-turbo-confirm]").sole
    presets = [Weight::HS_WEIGHT_CLASSES, Weight::HS_GIRLS_WEIGHT_CLASSES,
               Weight::MS_WEIGHT_CLASSES, Weight::MS_GIRLS_WEIGHT_CLASSES]
    assert_equal presets, form.css('button[type=submit][name=customValue]').pluck('value')
    form.css('input[name=authenticity_token]').sole['value']
  end
end
