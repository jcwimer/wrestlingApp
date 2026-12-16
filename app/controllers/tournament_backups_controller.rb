# frozen_string_literal: true

class TournamentBackupsController < ApplicationController
  before_action :set_tournament
  before_action :set_tournament_backup, only: %i[show destroy restore]
  before_action :check_access_manage

  # GET /tournament/:tournament_id/tournament_backups
  def index
    @tournament_backups = @tournament.tournament_backups.order(created_at: :desc)
  end

  # GET /tournament/:tournament_id/tournament_backups/:id
  def show; end

  # POST /tournament/:tournament_id/tournament_backups/create
  def create
    TournamentServices::TournamentBackupService.new(@tournament, 'Manual backup').create_backup
    redirect_to tournament_tournament_backups_path(@tournament),
                notice: 'Backup was successfully created. It will show up soon, check your background jobs for status.'
  end

  # DELETE /tournament/:tournament_id/tournament_backups/:id
  def destroy
    if @tournament_backup.destroy
      redirect_to tournament_tournament_backups_path(@tournament), notice: 'Backup was successfully deleted.'
    else
      redirect_to tournament_tournament_backups_path(@tournament), alert: 'Failed to delete the backup.'
    end
  end

  # POST /tournament/:tournament_id/tournament_backups/:id/restore
  def restore
    TournamentServices::WrestlingdevImporter.new(@tournament, @tournament_backup).import
    redirect_to tournament_path(@tournament),
                notice: 'Restore has successfully been submitted, please check your background jobs to see if it has finished.'
  end

  # POST /tournament/:tournament_id/tournament_backups/import_manual
  def import_manual
    tournament_params = params[:tournament]
    import_text = tournament_params[:import_text] if tournament_params.is_a?(ActionController::Parameters)
    if import_text.nil? || (import_text.is_a?(String) && import_text.blank?)
      redirect_to tournament_tournament_backups_path(@tournament), alert: 'Import text cannot be blank.'
      return
    end
    unless import_text.is_a?(String)
      redirect_to tournament_tournament_backups_path(@tournament), alert: 'Import text must be a JSON string.'
      return
    end

    import_data = JSON.parse(import_text)
    unless tournament_backup_data?(import_data)
      redirect_to tournament_tournament_backups_path(@tournament), alert: 'Import data is not a tournament backup.'
      return
    end

    importer = TournamentServices::WrestlingdevImporter.new(@tournament)
    importer.import_data = import_data
    importer.import

    redirect_to tournament_path(@tournament),
                notice: 'Restore has successfully been submitted, please check your background jobs to see if it has finished.'
  rescue JSON::ParserError => e
    redirect_to tournament_tournament_backups_path(@tournament), alert: "Failed to parse JSON: #{e.message}"
  rescue StandardError => e
    redirect_to tournament_tournament_backups_path(@tournament), alert: "An error occurred: #{e.message}"
  end

  private

  def tournament_backup_data?(import_data)
    tournament = import_data['tournament'] if import_data.is_a?(Hash)
    return false unless tournament.is_a?(Hash) && tournament['attributes'].is_a?(Hash)

    matches = tournament['matches']
    return false unless matches.is_a?(Array)

    collections = tournament.values_at('schools', 'weights', 'mats', 'wrestlers', 'mat_assignment_rules')
    collections << Array(tournament['tournament_posts'])
    return false unless collections.all? { |rows| rows.is_a?(Array) && rows.all?(Hash) }

    tournament['wrestlers'].all? { |row| wrestler_backup_data?(row) } &&
      matches.compact.all? { |row| match_backup_data?(row) } &&
      tournament['mat_assignment_rules'].all? { |row| row['mat'].nil? || row['mat'].is_a?(Hash) }
  end

  def wrestler_backup_data?(row)
    school, weight = row.values_at('school', 'weight')
    school.is_a?(Hash) && school['name'].is_a?(String) &&
      weight.is_a?(Hash) && backup_weight_value?(weight['max'])
  end

  def match_backup_data?(row)
    return false unless row.is_a?(Hash)

    mat, weight = row.values_at('mat', 'weight')
    (mat.nil? || mat.is_a?(Hash)) &&
      (weight.nil? || (weight.is_a?(Hash) && (weight['max'].nil? || backup_weight_value?(weight['max']))))
  end

  def backup_weight_value?(value)
    value.is_a?(Numeric) || value.is_a?(String)
  end

  def set_tournament
    @tournament = Tournament.find(params.require(:tournament_id))
  end

  def set_tournament_backup
    @tournament_backup = @tournament.tournament_backups.find(params.require(:id))
  end

  def check_access_manage
    authorize! :manage, @tournament
  end
end
