# frozen_string_literal: true

class WrestlersController < ApplicationController
  before_action :set_wrestler, only: %i[show edit update destroy]
  before_action :check_access, only: %i[new create update destroy edit]
  before_action :check_read_access, only: [:show]
  before_action :set_wrestler_for_pool_update, only: [:update_pool]
  before_action :check_pool_update_access, only: [:update_pool]

  # GET /wrestlers/1
  # GET /wrestlers/1.json
  def show
    wrestler_id = @wrestler.id
    @tournament = Tournament.preload(
      weights: {
        wrestlers: %i[school deductedPoints matches_as_w1 matches_as_w2]
      }
    ).find(@wrestler.tournament.id)
    @wrestler = @tournament.weights.flat_map(&:wrestlers).find { |wrestler| wrestler.id == wrestler_id }
    @school = @wrestler.school
    @matches = Match.where(w1: wrestler_id).or(Match.where(w2: wrestler_id))
                    .includes({ wrestler1: :school }, { wrestler2: :school }, { weight: :matches })
                    .order(:bout_number)
    @wrestler_points_calc = WrestlerServices::CalculateWrestlerTeamScore.new(@wrestler)
  end

  # GET /wrestlers/new
  def new
    @wrestler = Wrestler.new
    @tournament = @school.tournament
    @weights = @tournament.weights.sort_by(&:max)
  end

  # GET /wrestlers/1/edit
  def edit
    @tournament = @wrestler.tournament
    @weight = @wrestler.weight
    @school = @wrestler.school
    @weights = @school.tournament.weights.sort_by(&:max)
  end

  # POST /wrestlers
  def create
    @wrestler = Wrestler.new(wrestler_params.except(:school_permission_key))
    @tournament = @school.tournament
    @weights = @tournament.weights.sort_by(&:max)

    valid_weight_ids = @weights.map(&:id)
    @wrestler.errors.add(:weight, 'must belong to this tournament') if @wrestler.weight_id && valid_weight_ids.exclude?(@wrestler.weight_id)

    respond_to do |format|
      if @wrestler.errors.empty? && @wrestler.save
        redirect_path = session[:return_path] || school_path(@school)
        format.html { redirect_to append_permission_key(redirect_path), notice: 'Wrestler was successfully created.' }
        format.json { render :show, status: :created, location: @wrestler }
      else
        format.html { render :new, status: :unprocessable_content }
        format.json { render json: @wrestler.errors, status: :unprocessable_content }
      end
    end
  end

  # PATCH/PUT /wrestlers/1
  def update
    @tournament = @wrestler.tournament
    @weight = @wrestler.weight
    @school = @wrestler.school
    @weights = @tournament.weights.sort_by(&:max)

    respond_to do |format|
      if @wrestler.update(wrestler_params.except(:school_permission_key))
        redirect_path = session[:return_path] || school_path(@school)
        format.html { redirect_to append_permission_key(redirect_path), notice: 'Wrestler was successfully updated.' }
        format.json { render :show, status: :ok, location: @wrestler }
      else
        format.html { render :edit, status: :unprocessable_content }
        format.json { render json: @wrestler.errors, status: :unprocessable_content }
      end
    end
  end

  def update_pool
    weight = @wrestler.weight
    pool = pool_update_params[:pool].to_s[/\A[1-9]\d*\z/]&.to_i
    error = weight.with_bracket_edit_lock do |matches|
      wrestler = weight.wrestlers.lock.find_by(id: @wrestler.id)
      if wrestler.nil?
        'Select a wrestler in this weight class.'
      elsif weight.bracket_edits_locked?(matches)
        'Bracket edits are locked after the first non-BYE result in this weight class.'
      elsif pool == wrestler.pool || weight.pools_with_bye.exclude?(pool)
        'Select a different pool with a bye in this weight class.'
      elsif !wrestler.update(pool:)
        wrestler.errors.full_messages.to_sentence
      end
    end

    if error
      redirect_to weight, alert: error
    else
      redirect_to weight,
                  notice: "Wrestler was successfully updated. Please re-generate this weight class's matches."
    end
  end

  # DELETE /wrestlers/1
  def destroy
    @school = @wrestler.school
    tournament_id = @school.tournament_id
    @wrestler.destroy
    TournamentCacheInvalidator.generation_completed(tournament_id)
    message = 'Wrestler was successfully deleted. This action has removed all matches. Please re-generate matches if you already had matches.'

    respond_to do |format|
      redirect_path = session[:return_path] || school_path(@school)
      format.html { redirect_to append_permission_key(redirect_path), notice: message }
      format.json { head :no_content }
    end
  end

  private

  def set_wrestler
    @wrestler = Wrestler.includes(:school, :weight, :tournament, :matches_as_w1,
                                  :matches_as_w2).find_by(id: params[:id])

    return unless @wrestler.nil?

    redirect_to root_path, alert: 'Wrestler not found'
  end

  def set_wrestler_for_pool_update
    id = pool_update_params[:id].to_s[/\A[1-9]\d*\z/]&.to_i
    @wrestler = Wrestler.includes(:school, :weight, :tournament)
                        .find_by(id:)
    return if @wrestler

    redirect_to root_path, alert: 'Select a wrestler to move.'
  end

  def pool_update_params
    params.slice(:wrestler).permit(wrestler: %i[id pool]).fetch(:wrestler, {})
  end

  def check_pool_update_access
    authorize! :manage, @wrestler.tournament
  end

  def wrestler_params
    params.require(:wrestler).except(:pool).permit(
      :name, :school_id, :weight_id, :seed, :original_seed, :season_win, :season_loss, :criteria, :extra,
      :auto_medical_forfeit, :offical_weight, :school_permission_key
    )
  end

  def check_access
    @school_permission_key = params[:school_permission_key].presence || params.dig(:wrestler, :school_permission_key).presence
    if @wrestler
      @school = @wrestler.school
      authorize! :manage, @school
      check_update_destination if action_name == 'update'
      return
    end

    school_id = wrestler_params[:school_id] if params.dig(:wrestler, :school_id).present?
    school_id ||= params[:school].presence
    if school_id
      @school = School.find(school_id)
    elsif params.dig(:wrestler, :id).present?
      @school = Wrestler.find(params[:wrestler][:id]).school
    end

    authorize! :manage, @school
  end

  def check_update_destination
    school = @school
    school_id = wrestler_params[:school_id]
    if school_id.present? && school_id.to_i != school.id
      school = School.find(school_id)
      authorize! :manage, school
    end

    weight_id = wrestler_params[:weight_id]
    weight = weight_id.present? ? Weight.find(weight_id) : @wrestler.weight
    raise CanCan::AccessDenied unless weight.tournament_id == school.tournament_id
  end

  def check_read_access
    if params[:school]
      @school = School.find(params.require(:school))
    elsif params[:wrestler].present?
      if params[:wrestler]['school_id'].present?
        @school = School.find(wrestler_params[:school_id])
      else
        @wrestler = Wrestler.find(params.require(:wrestler)[:id])
        @school = @wrestler.school
      end
      @school_permission_key = params.dig(:wrestler, :school_permission_key).presence
    elsif @wrestler
      @school = @wrestler.school
    end

    # set @school_permission_key for use in ability
    @school_permission_key = params[:school_permission_key] if params[:school_permission_key].present?
    authorize! :read, @school
  end

  # Helper method to append school_permission_key to redirects if it exists.
  def append_permission_key(path)
    return path if @school_permission_key.blank?

    # If path is an ActiveRecord object, convert to URL.
    path = school_path(path) if path.is_a?(School)
    uri = URI.parse(path)
    query_params = Rack::Utils.parse_nested_query(uri.query || '')
    query_params['school_permission_key'] = @school_permission_key
    uri.query = query_params.to_query
    uri.to_s
  end
end
