# frozen_string_literal: true

require 'test_helper'

class TournamentSearchControllerTest < ActionController::TestCase
  tests TournamentsController

  setup do
    @tournament = tournaments(:one)
  end

  test 'tournament list shows unfiltered results when search is blank or omitted' do
    [{}, { search: '' }, { search: '   ' }].each do |search_params|
      get :index, params: search_params

      assert_response :success
      assert_select '#tournamentList tbody tr', Tournament.count
      assert_select '#tournamentList tbody a[href=?]', tournament_path(@tournament), text: @tournament.name
    end
  end

  test 'tournament list is empty when no tournament matches the search' do
    get :index, params: { search: 'Unlisted tournament name' }

    assert_response :success
    assert_select '#tournamentList tbody tr', count: 0
  end

  test 'tournament search filters by partial name and date' do
    get :index, params: { search: "cOmEt #{@tournament.date}" }

    assert_response :success
    assert_select '#tournamentList tbody tr', count: 1
    assert_select '#tournamentList tbody a[href=?]', tournament_path(@tournament), text: @tournament.name
  end

  test 'matches page shows unfiltered results when search is blank or omitted' do
    sign_in users(:one)
    match = @tournament.matches.order(:bout_number).first

    [{}, { search: '' }, { search: '   ' }].each do |search_params|
      get :matches, params: { id: @tournament.id }.merge(search_params)

      assert_response :success
      assert_select '#matchesList tbody tr', [@tournament.matches.count, 50].min
      assert_select '#matchesList tbody a[href=?]', match_path(match), text: 'Show'
    end
  end

  test 'matches list is empty when no match meets the search' do
    sign_in users(:one)
    get :matches, params: { id: @tournament.id, search: 'Unlisted wrestler name' }

    assert_response :success
    assert_select '#matchesList tbody tr', count: 0
  end
end
