# frozen_string_literal: true

class SchoolsController < ApplicationController
  before_action :set_school, only: %i[show edit update destroy stats]
  before_action :check_access_delegate, only: %i[update edit]
  before_action :check_read_access, only: %i[show stats]

  def stats
    @tournament = @school.tournament
    @school_stats_rows = Rails.cache.fetch(TournamentCacheInvalidator.school_stats_data_key(@school.id)) do
      load_school_wrestlers
      @wrestlers.flat_map do |wrestler|
        @matches_by_wrestler_id[wrestler.id].sort_by(&:bout_number).map do |match|
          {
            wrestler_name: wrestler.name,
            weight: wrestler.weight.max,
            bout_number: match.bout_number,
            bracket_position: match.bracket_position,
            w1_name: match.w1_bracket_name,
            w1_stat: match.w1_stat,
            w2_name: match.w2_bracket_name,
            w2_stat: match.w2_stat,
            result: wrestler.result_by_id(match.id)
          }
        end
      end
    end
  end

  # GET /schools/1
  # GET /schools/1.json
  def show
    session.delete(:return_path)
    @tournament = @school.tournament
  end

  # GET /schools/new
  def new
    @tournament = Tournament.find(params[:tournament]) if params[:tournament].present?
    authorize! :manage, @tournament
    @school = @tournament.schools.build
  end

  # GET /schools/1/edit
  def edit
    @tournament = @school.tournament
  end

  # POST /schools
  # POST /schools.json
  def create
    attributes = school_params
    @tournament = Tournament.find(attributes.delete(:tournament_id))
    authorize! :manage, @tournament
    @school = @tournament.schools.build(attributes)
    respond_to do |format|
      if @school.save
        format.html { redirect_to @tournament, notice: 'School was successfully created.' }
        format.json { render action: 'show', status: :created, location: @school }
      else
        format.html { render :new, status: :unprocessable_content }
        format.json { render json: @school.errors, status: :unprocessable_content }
      end
    end
  end

  # PATCH/PUT /schools/1
  # PATCH/PUT /schools/1.json
  def update
    @tournament = @school.tournament
    attributes = school_params
    tournament_id = attributes.delete(:tournament_id)
    raise CanCan::AccessDenied if tournament_id.present? && tournament_id.to_s != @tournament.id.to_s

    respond_to do |format|
      if @school.update(attributes)
        format.html { redirect_to @tournament, notice: 'School was successfully updated.' }
        format.json { head :no_content }
      else
        format.html { render :edit, status: :unprocessable_content }
        format.json { render json: @school.errors, status: :unprocessable_content }
      end
    end
  end

  # DELETE /schools/1
  # DELETE /schools/1.json
  def destroy
    @tournament = @school&.tournament
    authorize! :manage, @tournament
    @school.destroy_with_dependents!
    TournamentCacheInvalidator.generation_completed(@tournament.id)
    respond_to do |format|
      format.html { redirect_to @tournament }
      format.json { head :no_content }
    end
  end

  private

  # Use callbacks to share common setup or constraints between actions.
  def set_school
    @school = if action_name == 'stats'
                School.includes({ tournament: :delegates }, :delegates).find_by(id: params[:id])
              elsif action_name == 'show'
                School.includes({ tournament: :delegates }, :delegates, :deductedPoints).find_by(id: params[:id])
              else
                School.includes({ tournament: :delegates }, :delegates, :deductedPoints,
                                wrestlers: %i[weight deductedPoints matches_as_w1 matches_as_w2]).find_by(id: params[:id])
              end
  end

  def load_school_wrestlers
    match_associations = [:winner, { wrestler1: :school }, { wrestler2: :school }, { weight: :matches }]
    @wrestlers = @school.wrestlers.includes(
      :weight, matches_as_w1: match_associations, matches_as_w2: match_associations
    ).to_a
    @matches_by_wrestler_id = @wrestlers.to_h { |wrestler| [wrestler.id, wrestler.all_matches] }
  end

  # Never trust parameters from the scary internet, only allow the white list through.
  def school_params
    params.require(:school).permit(:name, :email, :score, :tournament_id)
  end

  def check_access_delegate
    @school_permission_key = params[:school_permission_key] if params[:school_permission_key].present?

    authorize! :manage, @school
  end

  def check_read_access
    # set @school_permission_key for use in ability
    @school_permission_key = params[:school_permission_key] if params[:school_permission_key].present?

    authorize! :read, @school
  end
end
