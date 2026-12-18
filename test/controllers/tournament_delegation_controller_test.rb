# frozen_string_literal: true

require 'test_helper'

class TournamentDelegationControllerTest < ActionController::TestCase
  tests TournamentsController

  setup do
    @tournament = tournaments(:one)
    @school = schools(:one)
    @user = users(:two)
  end

  test 'tournament owner can delegate tournament permissions by POST' do
    sign_in users(:one)
    attributes = { user_id: @user.id, tournament_id: tournaments(:two).id }

    assert_difference -> { @tournament.delegates.where(user: @user).count }, 1 do
      post :delegate, params: { id: @tournament.id, tournament_delegate: attributes }
    end

    assert_redirected_to tournament_delegate_path(@tournament)
    assert_equal 'Delegated permissions added successfully', flash[:notice]
  end

  test 'tournament delegation rejects missing, blank, and invalid user IDs' do
    sign_in users(:one)
    invalid_users = [
      {}, { user_id: '' }, { user_id: '   ' }, { user_id: User.maximum(:id) + 1 },
      { user_id: "#{@user.id}invalid" }, { user_id: [@user.id] }
    ]

    invalid_users.each do |attributes|
      assert_no_difference 'TournamentDelegate.count' do
        post :delegate, params: { id: @tournament.id, tournament_delegate: attributes }
      end

      assert_redirected_to tournament_delegate_path(@tournament)
      assert_equal 'Select a valid user to delegate tournament permissions.', flash[:alert]
    end

    get :delegate, params: { id: @tournament.id }
    assert_select '#alert[role=alert]', text: /Select a valid user to delegate tournament permissions/
  end

  test 'tournament delegate can delegate school permissions by POST' do
    sign_in users(:three)

    assert_difference -> { SchoolDelegate.where(school: @school, user: @user).count }, 1 do
      post :school_delegate, params: { id: @tournament.id, school_delegate: { user_id: @user.id, school_id: @school.id } }
    end

    assert_redirected_to school_delegate_path(@tournament)
    assert_equal 'Delegated permissions added successfully', flash[:notice]
  end

  test 'school delegation rejects missing, blank, and invalid IDs for either selection' do
    sign_in users(:one)
    invalid_attributes = [
      { user_id: @user.id }, { user_id: @user.id, school_id: '' },
      { user_id: @user.id, school_id: School.maximum(:id) + 1 }, { user_id: @user.id, school_id: "#{@school.id}invalid" },
      { user_id: @user.id, school_id: [@school.id] },
      { school_id: @school.id }, { school_id: @school.id, user_id: '   ' },
      { school_id: @school.id, user_id: User.maximum(:id) + 1 }, { school_id: @school.id, user_id: "#{@user.id}invalid" }
    ]

    invalid_attributes.each do |attributes|
      assert_no_difference 'SchoolDelegate.count' do
        post :school_delegate, params: { id: @tournament.id, school_delegate: attributes }
      end

      assert_redirected_to school_delegate_path(@tournament)
      assert_equal 'Select a valid user and a school in this tournament to delegate school permissions.', flash[:alert]
    end

    get :school_delegate, params: { id: @tournament.id }
    assert_select '#alert[role=alert]', text: /Select a valid user and a school in this tournament/
  end

  test 'school delegation cannot add permissions to a different tournament' do
    sign_in users(:three)
    other_school = tournaments(:two).schools.create!(name: 'Another School')

    assert_no_difference 'SchoolDelegate.count' do
      post :school_delegate, params: { id: @tournament.id, school_delegate: { user_id: @user.id, school_id: other_school.id } }
    end

    assert_redirected_to school_delegate_path(@tournament)
    assert_equal 'Select a valid user and a school in this tournament to delegate school permissions.', flash[:alert]
  end

  test 'tournament delegation removal is scoped even when both tournaments have the same owner' do
    sign_in users(:one)
    other_tournament = tournaments(:two)
    other_delegate = other_tournament.delegates.create!(user: @user)
    local_delegate = tournament_delegates(:one)

    assert_difference -> { @tournament.delegates.count }, -1 do
      assert_no_difference -> { other_tournament.delegates.count } do
        delete :remove_delegate, params: { id: @tournament.id, delegate: local_delegate.id }
      end
    end
    assert_redirected_to tournament_delegate_path(@tournament)

    assert_raises(ActiveRecord::RecordNotFound) do
      delete :remove_delegate, params: { id: @tournament.id, delegate: other_delegate.id }
    end
    assert TournamentDelegate.exists?(other_delegate.id)
  end

  test 'school delegation removal is scoped even when both tournaments have the same owner' do
    sign_in users(:one)
    other_school = tournaments(:two).schools.create!(name: 'Another School')
    other_delegate = SchoolDelegate.create!(school: other_school, user: @user)
    local_delegate = school_delegates(:one)

    assert_difference -> { SchoolDelegate.where(school: @school).count }, -1 do
      assert_no_difference -> { SchoolDelegate.where(school: other_school).count } do
        delete :remove_school_delegate, params: { id: @tournament.id, delegate: local_delegate.id }
      end
    end
    assert_redirected_to school_delegate_path(@tournament)

    assert_raises(ActiveRecord::RecordNotFound) do
      delete :remove_school_delegate, params: { id: @tournament.id, delegate: other_delegate.id }
    end
    assert SchoolDelegate.exists?(other_delegate.id)
  end

  test 'a delegation POST without its parameter scope redirects with an alert' do
    sign_in users(:one)

    assert_no_difference %w[TournamentDelegate.count SchoolDelegate.count] do
      post :delegate, params: { id: @tournament.id }
      assert_redirected_to tournament_delegate_path(@tournament)
      assert_equal 'Select a valid user to delegate tournament permissions.', flash[:alert]

      post :school_delegate, params: { id: @tournament.id }
      assert_redirected_to school_delegate_path(@tournament)
      assert_equal 'Select a valid user and a school in this tournament to delegate school permissions.', flash[:alert]
    end
  end

  test 'omitted, blank, whitespace-only, and unmatched user searches offer no delegation form' do
    sign_in users(:one)
    searches = [{}, { search: '' }, { search: '   ' }, { search: 'unlisted@example.com' }]

    { delegate: tournament_delegate_path(@tournament), school_delegate: school_delegate_path(@tournament) }.each do |action, path|
      searches.each do |search|
        get action, params: { id: @tournament.id }.merge(search)

        assert_response :success
        assert_select 'form[action=?][method=get] input[name=search]', path
        assert_select 'form[action=?][method=post]', path, count: 0
      end
    end
  end

  test 'school delegation explains when a matched user cannot be assigned to a school' do
    sign_in users(:one)
    tournament = tournaments(:two)

    get :school_delegate, params: { id: tournament.id, search: @user.email }

    assert_response :success
    assert_select 'p', text: "Add a school to this tournament before delegating school permissions to #{@user.email}."
    assert_select 'form[action=?][method=post]', set_school_delegate_path(tournament), count: 0
    assert_select 'select[name="school_delegate[school_id]"]', count: 0
  end

  test 'blank user searches still take precedence over delegation fields' do
    sign_in users(:one)

    assert_no_difference %w[TournamentDelegate.count SchoolDelegate.count] do
      post :delegate, params: { id: @tournament.id, search: '', tournament_delegate: { user_id: @user.id } }
      assert_response :success
      assert_select 'form[action=?][method=post]', set_tournament_delegate_path(@tournament), count: 0

      attributes = { user_id: @user.id, school_id: @school.id }
      post :school_delegate, params: { id: @tournament.id, search: '   ', school_delegate: attributes }
      assert_response :success
      assert_select 'form[action=?][method=post]', set_school_delegate_path(@tournament), count: 0
    end
  end

  test 'user search takes precedence over tournament delegation fields' do
    sign_in users(:one)

    assert_no_difference 'TournamentDelegate.count' do
      post :delegate, params: { id: @tournament.id, search: @user.email, tournament_delegate: { user_id: @user.id } }
    end

    assert_response :success
    assert_select 'form[action=?][method=post]', set_tournament_delegate_path(@tournament) do
      assert_select 'input[name="tournament_delegate[user_id]"][value=?]', @user.id.to_s
    end
  end

  test 'user search takes precedence over school delegation fields' do
    sign_in users(:three)
    attributes = { user_id: @user.id, school_id: @school.id }

    assert_no_difference 'SchoolDelegate.count' do
      post :school_delegate, params: { id: @tournament.id, search: @user.email, school_delegate: attributes }
    end

    assert_response :success
    assert_select 'form#new_school_delegate[action=?][method=post]', set_school_delegate_path(@tournament) do
      assert_select 'input[name="school_delegate[user_id]"][value=?]', @user.id.to_s
    end
    assert_select 'select[name="school_delegate[school_id]"][form="new_school_delegate"] option[value=?]', @school.id.to_s
  end
end
