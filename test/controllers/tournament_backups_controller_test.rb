# frozen_string_literal: true

require 'test_helper'

class TournamentBackupsControllerTest < ActionController::TestCase
  # Remove Devise helpers since we're no longer using Devise
  # include Devise::Test::ControllerHelpers

  setup do
    @tournament = Tournament.find(1)
    create_tournament_backup(@tournament, 'Manual backup')
    @backup = @tournament.tournament_backups.first
  end

  def sign_in_owner
    sign_in users(:one)
  end

  def sign_in_non_owner
    sign_in users(:two)
  end

  def sign_in_delegate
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

  # Index endpoint tests
  test 'logged in tournament owner can access index' do
    sign_in_owner
    get :index, params: { tournament_id: @tournament.id }
    assert_response :success
  end

  test 'logged in delegate can access index' do
    sign_in_delegate
    get :index, params: { tournament_id: @tournament.id }
    assert_response :success
  end

  test 'non-tournament owner cannot access index' do
    sign_in_non_owner
    get :index, params: { tournament_id: @tournament.id }
    redirect
  end

  test 'school delegate cannot access index' do
    sign_in_school_delegate
    get :index, params: { tournament_id: @tournament.id }
    redirect
  end

  # Show endpoint tests
  test 'tournament owner can view a backup' do
    sign_in_owner
    get :show, params: { tournament_id: @tournament.id, id: @backup.id }
    assert_response :success
  end

  test 'delegate can view a backup' do
    sign_in_delegate
    get :show, params: { tournament_id: @tournament.id, id: @backup.id }
    assert_response :success
  end

  test 'non-tournament owner cannot view a backup' do
    sign_in_non_owner
    get :show, params: { tournament_id: @tournament.id, id: @backup.id }
    redirect
  end

  test 'school delegate cannot view a backup' do
    sign_in_school_delegate
    get :show, params: { tournament_id: @tournament.id, id: @backup.id }
    redirect
  end

  # Destroy endpoint tests
  test 'tournament owner can delete a backup' do
    sign_in_owner
    assert_difference('TournamentBackup.count', -1) do
      delete :destroy, params: { tournament_id: @tournament.id, id: @backup.id }
    end
    assert_redirected_to tournament_tournament_backups_path(@tournament)
  end

  test 'delegate can delete a backup' do
    sign_in_delegate
    assert_difference('TournamentBackup.count', -1) do
      delete :destroy, params: { tournament_id: @tournament.id, id: @backup.id }
    end
    assert_redirected_to tournament_tournament_backups_path(@tournament)
  end

  test 'non-tournament owner cannot delete a backup' do
    sign_in_non_owner
    assert_no_difference('TournamentBackup.count') do
      delete :destroy, params: { tournament_id: @tournament.id, id: @backup.id }
    end
    redirect
  end

  test 'school delegate cannot delete a backup' do
    sign_in_school_delegate
    assert_no_difference('TournamentBackup.count') do
      delete :destroy, params: { tournament_id: @tournament.id, id: @backup.id }
    end
    redirect
  end

  # Restore endpoint tests
  test 'tournament owner can restore a backup' do
    sign_in_owner
    post :restore, params: { tournament_id: @tournament.id, id: @backup.id }
    assert_redirected_to tournament_path(@tournament)
  end

  test 'delegate can restore a backup' do
    sign_in_delegate
    post :restore, params: { tournament_id: @tournament.id, id: @backup.id }
    assert_redirected_to tournament_path(@tournament)
  end

  test 'non-tournament owner cannot restore a backup' do
    sign_in_non_owner
    post :restore, params: { tournament_id: @tournament.id, id: @backup.id }
    redirect
  end

  test 'school delegate cannot restore a backup' do
    sign_in_school_delegate
    post :restore, params: { tournament_id: @tournament.id, id: @backup.id }
    redirect
  end

  # Import manual tests
  test 'tournament owner can manually import a backup' do
    sign_in_owner
    post :import_manual, params: { tournament_id: @tournament.id, tournament: { import_text: Base64.decode64(@backup.backup_data) } }
    assert_redirected_to tournament_path(@tournament)
  end

  test 'delegate can manually import a backup' do
    sign_in_delegate
    post :import_manual, params: { tournament_id: @tournament.id, tournament: { import_text: Base64.decode64(@backup.backup_data) } }
    assert_redirected_to tournament_path(@tournament)
  end

  test 'non-tournament owner cannot manually import a backup' do
    sign_in_non_owner
    post :import_manual, params: { tournament_id: @tournament.id, tournament: { import_text: Base64.decode64(@backup.backup_data) } }
    redirect
  end

  test 'school delegate cannot manually import a backup' do
    sign_in_school_delegate
    post :import_manual, params: { tournament_id: @tournament.id, tournament: { import_text: Base64.decode64(@backup.backup_data) } }
    redirect
  end

  test 'index shows empty list when no backups exist' do
    @tournament.tournament_backups.destroy_all
    sign_in_owner
    get :index, params: { tournament_id: @tournament.id }
    assert_response :success
    assert_select 'tbody tr', 0 # Ensure no rows are rendered in the table
  end

  test 'manual import form is hidden outside development' do
    sign_in users(:one)

    get :index, params: { tournament_id: @tournament.id }

    assert_response :success
    assert_select 'form[action=?]', import_manual_tournament_tournament_backups_path(@tournament), count: 0
    assert_select 'a[href=?]', tournament_tournament_backup_path(@tournament, @backup, print: true)
  end

  test 'show action for non-existent backup' do
    sign_in_owner
    assert_raises(ActiveRecord::RecordNotFound) do
      get :show, params: { tournament_id: @tournament.id, id: 9999 } # Use a non-existent backup ID
    end
  end

  test 'destroy action for non-existent backup' do
    sign_in_owner
    assert_no_difference('TournamentBackup.count') do
      assert_raises(ActiveRecord::RecordNotFound) do
        delete :destroy, params: { tournament_id: @tournament.id, id: 9999 } # Use a non-existent backup ID
      end
    end
  end

  test 'restore action for non-existent backup' do
    sign_in_owner
    assert_raises(ActiveRecord::RecordNotFound) do
      post :restore, params: { tournament_id: @tournament.id, id: 9999 } # Use a non-existent backup ID
    end
  end

  test 'manual import with blank input' do
    sign_in_owner
    assert_no_enqueued_jobs only: WrestlingdevImportJob do
      post :import_manual, params: { tournament_id: @tournament.id, tournament: { import_text: '' } }
    end

    assert_redirected_to tournament_tournament_backups_path(@tournament)
    assert_equal 'Import text cannot be blank.', flash[:alert]
  end

  test 'manual import with nil or omitted text rejects the request without enqueueing' do
    sign_in_owner

    [{ tournament: { import_text: nil } }, { tournament: {} }, {}].each do |submission|
      assert_no_enqueued_jobs only: WrestlingdevImportJob do
        post :import_manual, params: { tournament_id: @tournament.id }.merge(submission)
      end

      assert_redirected_to tournament_tournament_backups_path(@tournament)
      assert_equal 'Import text cannot be blank.', flash[:alert]
    end
  end

  test 'manual import with malformed JSON rejects the request without enqueueing' do
    sign_in_owner

    assert_no_enqueued_jobs only: WrestlingdevImportJob do
      post :import_manual, params: { tournament_id: @tournament.id, tournament: { import_text: '{"tournament":' } }
    end

    assert_redirected_to tournament_tournament_backups_path(@tournament)
    assert_match(/\AFailed to parse JSON:/, flash[:alert])
  end

  test 'manual import with non-string text rejects the request without enqueueing' do
    sign_in_owner

    assert_no_enqueued_jobs only: WrestlingdevImportJob do
      post :import_manual, params: { tournament_id: @tournament.id, tournament: { import_text: { unexpected: 'data' } } }
    end

    assert_redirected_to tournament_tournament_backups_path(@tournament)
    assert_equal 'Import text must be a JSON string.', flash[:alert]
  end

  test 'manual import rejects JSON without tournament backup data without enqueueing' do
    sign_in_owner
    malformed_backup = JSON.parse(Base64.decode64(@backup.backup_data))
    malformed_backup['tournament']['schools'] = ['invalid school']

    ['null', '{}', '{"tournament":{"attributes":{}}}', malformed_backup.to_json].each do |import_text|
      assert_no_enqueued_jobs only: WrestlingdevImportJob do
        post :import_manual, params: { tournament_id: @tournament.id, tournament: { import_text: import_text } }
      end

      assert_redirected_to tournament_tournament_backups_path(@tournament)
      assert_equal 'Import data is not a tournament backup.', flash[:alert]
    end
  end

  test 'manual import rejects a wrestler missing its nested school or weight without enqueueing' do
    sign_in_owner

    %w[school weight].each do |association|
      backup_data = JSON.parse(Base64.decode64(@backup.backup_data))
      backup_data.dig('tournament', 'wrestlers').first.delete(association)

      assert_no_enqueued_jobs only: WrestlingdevImportJob do
        post :import_manual, params: { tournament_id: @tournament.id, tournament: { import_text: backup_data.to_json } }
      end

      assert_redirected_to tournament_tournament_backups_path(@tournament)
      assert_equal 'Import data is not a tournament backup.', flash[:alert]
    end
  end

  test 'manual import accepts a legacy backup without tournament posts and with an empty match slot' do
    sign_in_owner
    backup_data = JSON.parse(Base64.decode64(@backup.backup_data))
    backup_data['tournament'].delete('tournament_posts')
    backup_data.dig('tournament', 'matches') << nil

    assert_enqueued_with(job: WrestlingdevImportJob, args: [@tournament, backup_data]) do
      post :import_manual, params: { tournament_id: @tournament.id, tournament: { import_text: backup_data.to_json } }
    end

    assert_redirected_to tournament_path(@tournament)
  end

  test 'manual import restores associations' do
    schools_count = @tournament.schools.count
    wrestlers_count = @tournament.wrestlers.count
    matches_count = @tournament.matches.count
    sign_in_owner
    valid_backup_data = Base64.decode64(@backup.backup_data)
    perform_enqueued_jobs only: WrestlingdevImportJob do
      assert_performed_with(job: WrestlingdevImportJob, args: [@tournament, JSON.parse(valid_backup_data)]) do
        post :import_manual, params: { tournament_id: @tournament.id, tournament: { import_text: valid_backup_data } }
      end
    end

    @tournament.reload
    assert_equal schools_count, @tournament.schools.count
    assert_equal wrestlers_count, @tournament.wrestlers.count
    assert_equal matches_count, @tournament.matches.count
  end
end
