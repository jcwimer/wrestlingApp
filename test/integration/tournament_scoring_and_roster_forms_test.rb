# frozen_string_literal: true

require 'test_helper'

class TournamentScoringAndRosterFormsTest < ActionDispatch::IntegrationTest
  setup do
    @tournament = tournaments(:one)
    @weight = weights(:one)
    @wrestler, @second_wrestler, @omitted_wrestler = @weight.wrestlers.order(:id).first(3)
    @point_path = "/tournaments/#{@tournament.id}/teampointadjust"
    @weigh_in_path = "/tournaments/#{@tournament.id}/weigh_in/#{@weight.id}"
    user = users(:one)
    user.update_column(:password_digest, User.digest('password'))
    post login_path, params: { session: { email: user.email, password: 'password' } }
    assert_redirected_to root_path
  end

  test 'subtracts a fractional adjustment from a school score' do
    school = @wrestler.school
    school.calculate_score_raw
    original_score = school.reload.score

    assert_difference 'Teampointadjust.count', 1 do
      perform_enqueued_jobs(only: CalculateSchoolScoreJob) do
        post @point_path, params: { teampointadjust: { wrestler_id: '', school_id: school.id, points: '2.5' } }
      end
    end

    assert_redirected_to @point_path
    assert_equal BigDecimal('2.5'), @tournament.point_adjustments.last.points
    assert_equal original_score - BigDecimal('2.5'), school.reload.score
    follow_redirect!
    assert_select 'td', text: '2.5'
  end

  test 'adds points to the wrestler and their school through a negative adjustment' do
    school = @wrestler.school
    school.calculate_score_raw
    original_score = school.reload.score
    original_wrestler_points = @wrestler.total_team_points

    assert_difference 'Teampointadjust.count', 1 do
      perform_enqueued_jobs(only: CalculateSchoolScoreJob) do
        post @point_path, params: { teampointadjust: { wrestler_id: @wrestler.id, points: '-1.5' } }
      end
    end

    assert_redirected_to @point_path
    assert_equal BigDecimal('-1.5'), @tournament.point_adjustments.last.points
    assert_equal original_wrestler_points + 1.5, @wrestler.reload.total_team_points
    assert_equal original_score + BigDecimal('1.5'), school.reload.score
  end

  test 'requires exactly one target and retains both selections on a failed submission' do
    [
      { wrestler_id: '', school_id: '' },
      { wrestler_id: @wrestler.id, school_id: @wrestler.school_id }
    ].each do |targets|
      assert_no_difference 'Teampointadjust.count' do
        assert_no_enqueued_jobs(only: CalculateSchoolScoreJob) do
          post @point_path, params: { teampointadjust: targets.merge(points: '2.5') }
        end
      end

      assert_response :unprocessable_content
      assert_select '[role=alert]', text: /Select either a wrestler or a school/
      assert_select 'input[name="teampointadjust[points]"][value="2.5"][step="0.1"]'
      if targets[:wrestler_id].present?
        assert_select 'select[name="teampointadjust[wrestler_id]"] option[selected][value=?]', @wrestler.id.to_s
        assert_select 'select[name="teampointadjust[school_id]"] option[selected][value=?]', @wrestler.school_id.to_s
      end
    end
  end

  [nil, '', '0', '2.5 points', '100000000000000'].each do |points|
    test "rejects points #{points.inspect} without changing a school score" do
      school = @wrestler.school
      school.calculate_score_raw
      original_score = school.reload.score
      attributes = { school_id: school.id }
      attributes[:points] = points unless points.nil?

      assert_no_difference 'Teampointadjust.count' do
        assert_no_enqueued_jobs(only: CalculateSchoolScoreJob) do
          post @point_path, params: { teampointadjust: attributes }
        end
      end

      assert_response :unprocessable_content
      assert_select '[role=alert]', text: /Points (is not a number|must be other than 0|must be less than)/
      assert_equal original_score, school.reload.score
    end
  end

  test 'rejects point adjustments that would round to one decimal place' do
    assert_no_difference 'Teampointadjust.count' do
      assert_no_enqueued_jobs(only: CalculateSchoolScoreJob) do
        post @point_path, params: { teampointadjust: { school_id: @wrestler.school_id, points: '2.25' } }
      end
    end

    assert_response :unprocessable_content
    assert_select '[role=alert]', text: /Points must have at most one decimal place/
  end

  test 'rejects a point adjustment outside the tournament' do
    school = tournaments(:two).schools.create!(name: 'Other school')

    assert_no_difference 'Teampointadjust.count' do
      post @point_path, params: { teampointadjust: { school_id: school.id, points: '1' } }
    end

    assert_response :unprocessable_content
    assert_select '[role=alert]', text: /School must belong to this tournament/
  end

  test 'bulk seeds can be changed and cleared while omitted rows and attributes are retained' do
    previous_seed = @omitted_wrestler.original_seed
    post weight_path(@weight), params: {
      wrestler: {
        @wrestler.id.to_s => { original_seed: '9', name: 'Ignored' },
        @second_wrestler.id.to_s => { original_seed: '' }
      }
    }

    assert_redirected_to weight_path(@weight)
    assert_equal 9, @wrestler.reload.original_seed
    assert_not_equal 'Ignored', @wrestler.name
    assert_nil @second_wrestler.reload.original_seed
    assert_equal previous_seed, @omitted_wrestler.reload.original_seed
  end

  %w[0 -1 1.5 two].each do |seed|
    test "an invalid seed #{seed.inspect} rolls back other rows" do
      original_seeds = [@wrestler.original_seed, @second_wrestler.original_seed]
      post weight_path(@weight), params: {
        wrestler: { @wrestler.id.to_s => { original_seed: '9' }, @second_wrestler.id.to_s => { original_seed: seed } }
      }

      assert_redirected_to weight_path(@weight)
      follow_redirect!
      assert_select '#alert', text: /Original seed/
      assert_equal original_seeds, [@wrestler.reload.original_seed, @second_wrestler.reload.original_seed]
    end
  end

  test 'bulk weigh in saves positive decimal weights and clears only submitted blank fields' do
    [@wrestler, @second_wrestler, @omitted_wrestler].each { |wrestler| wrestler.update!(offical_weight: '106.2') }

    post @weigh_in_path, params: {
      wrestler: { @wrestler.id.to_s => { offical_weight: '107.1' }, @second_wrestler.id.to_s => { offical_weight: '' } }
    }

    assert_redirected_to @weigh_in_path
    assert_equal BigDecimal('107.1'), @wrestler.reload.offical_weight
    assert_nil @second_wrestler.reload.offical_weight
    assert_equal BigDecimal('106.2'), @omitted_wrestler.reload.offical_weight
    follow_redirect!
    assert_select 'input[name=?][value="107.1"][step="0.1"]', "wrestler[#{@wrestler.id}][offical_weight]"
  end

  %w[0 -1 invalid 100000000000000 107.25].each do |weight|
    test "an invalid weigh in value #{weight.inspect} rolls back other rows" do
      @wrestler.update!(offical_weight: '106.2')
      post @weigh_in_path, params: {
        wrestler: { @wrestler.id.to_s => { offical_weight: '' }, @second_wrestler.id.to_s => { offical_weight: weight } }
      }

      assert_redirected_to @weigh_in_path
      follow_redirect!
      assert_select '#alert', text: /Offical weight/
      assert_equal BigDecimal('106.2'), @wrestler.reload.offical_weight
      assert_nil @second_wrestler.reload.offical_weight
    end
  end

  test 'both bulk forms reject athletes outside the selected weight class and roll back changes' do
    outside = @tournament.wrestlers.where.not(weight_id: @weight.id).first
    assert_not_nil outside
    { original_seed: [weight_path(@weight), '9'], offical_weight: [@weigh_in_path, '107.2'] }.each do |field, (path, value)|
      original = @wrestler.public_send(field)
      outside_value = outside.public_send(field)

      post path, params: { wrestler: { @wrestler.id.to_s => { field => value }, outside.id.to_s => { field => value } } }

      assert_redirected_to path
      follow_redirect!
      assert_select '#alert', text: /Select wrestlers from this weight class/
      assert_equal [original, outside_value], [@wrestler.reload.public_send(field), outside.reload.public_send(field)]
    end
  end

  test 'bulk submissions without any rows do not change the roster' do
    seeds = @weight.wrestlers.pluck(:id, :original_seed).to_h
    @wrestler.update!(offical_weight: '106.2')

    post weight_path(@weight)
    assert_redirected_to weight_path(@weight)
    post @weigh_in_path
    assert_redirected_to @weigh_in_path

    assert_equal seeds, @weight.wrestlers.pluck(:id, :original_seed).to_h
    assert_equal BigDecimal('106.2'), @wrestler.reload.offical_weight
  end

  test 'bulk seed updates require permission on the selected weight class' do
    other_tournament = tournaments(:two)
    other_tournament.update!(is_public: true, user: users(:two))
    weight = other_tournament.weights.create!(max: 115)
    school = other_tournament.schools.create!(name: 'Other school')
    wrestler = weight.wrestlers.create!(school: school, name: 'Other wrestler', original_seed: 1)

    post weight_path(weight), params: { tournament: @tournament.id, wrestler: { wrestler.id.to_s => { original_seed: '2' } } }

    assert_redirected_to '/static_pages/not_allowed'
    assert_equal 1, wrestler.reload.original_seed
  end
end
