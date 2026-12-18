# frozen_string_literal: true

class WeightsController < ApplicationController
  before_action :set_weight, only: %i[pool_order show edit update destroy]
  before_action :check_access_manage, only: %i[new update destroy edit]
  before_action :check_access_read, only: [:show]

  # GET /weights/1
  # GET /weights/1.json
  def show
    if request.post?
      check_access_manage
      WrestlerServices::BulkRosterUpdate.new(@weight, :original_seed).update!(params[:wrestler])
      redirect_to @weight, notice: 'Seeds were successfully updated.'
      return
    end
    @wrestlers = @weight.wrestlers
    @tournament = @weight.tournament
    session[:return_path] = "/weights/#{@weight.id}"
  rescue WrestlerServices::BulkRosterUpdate::InvalidRows, ActiveRecord::RecordInvalid, ActiveRecord::RangeError => e
    redirect_to @weight, alert: e.message
  end

  # GET /weights/new
  def new
    @weight = @tournament.weights.build
  end

  # GET /weights/1/edit
  def edit
    @tournament = Tournament.find(@weight.tournament_id)
    @mats = @tournament.mats
  end

  # POST /weights
  # POST /weights.json
  def create
    attributes = weight_params
    @tournament = Tournament.find(attributes.delete(:tournament_id))
    authorize! :manage, @tournament
    @weight = @tournament.weights.build(attributes)
    respond_to do |format|
      if @weight.save
        format.html { redirect_to @tournament, notice: 'Weight was successfully created.' }
        format.json { render action: 'show', status: :created, location: @weight }
      else
        format.html { render :new, status: :unprocessable_content }
        format.json { render json: @weight.errors, status: :unprocessable_content }
      end
    end
  end

  # PATCH/PUT /weights/1
  # PATCH/PUT /weights/1.json
  def update
    attributes = weight_params
    tournament_id = attributes.delete(:tournament_id)
    raise CanCan::AccessDenied if tournament_id.present? && tournament_id.to_s != @tournament.id.to_s

    respond_to do |format|
      if @weight.update(attributes)
        format.html { redirect_to @tournament, notice: 'Weight was successfully updated.' }
        format.json { head :no_content }
      else
        format.html { render :edit, status: :unprocessable_content }
        format.json { render json: @weight.errors, status: :unprocessable_content }
      end
    end
  end

  # DELETE /weights/1
  # DELETE /weights/1.json
  def destroy
    @tournament = Tournament.find(@weight.tournament_id)
    @weight.destroy_with_dependents!
    TournamentCacheInvalidator.generation_completed(@tournament.id)
    respond_to do |format|
      format.html { redirect_to @tournament }
      format.json { head :no_content }
    end
  end

  def pool_order
    tournament = @weight.tournament
    authorize! :manage, tournament
    pool = params[:pool_to_order].to_s[/\A[1-9]\d*\z/]&.to_i
    error = @weight.with_bracket_edit_lock do
      wrestlers = @weight.wrestlers.where(pool:).includes(:school, :deductedPoints, :matches_as_w1, :matches_as_w2).to_a
      if tournament.tournament_type != 'Pool to bracket' || !(1..@weight.pools.to_i).cover?(pool) || wrestlers.empty?
        'Select a valid pool in this weight class.'
      elsif !@weight.all_pool_matches_finished?(pool, wrestlers:)
        "Pool #{pool} for weight class #{@weight.max} still has matches to finish."
      else
        BracketAdvancement::PoolOrder.new(wrestlers).pool_order
        wrestlers.each(&:save!)
        nil
      end
    end

    respond_to do |format|
      if error
        format.html { redirect_to tournament, alert: error }
        format.json { render json: { error: }, status: :unprocessable_content }
      else
        format.html { redirect_to tournament, notice: "Pool #{pool} placing was updated for weight class #{@weight.max}." }
        format.json { head :no_content }
      end
    end
  end

  private

  # Use callbacks to share common setup or constraints between actions.
  def set_weight
    scope = Weight.includes(tournament: :delegates)
    scope = scope.includes(wrestlers: %i[school matches_as_w1 matches_as_w2]) unless action_name == 'show'
    @weight = scope.find(params.require(:id))
  end

  # Never trust parameters from the scary internet, only allow the white list through.
  def weight_params
    params.require(:weight).permit(:max, :tournament_id, :mat_id)
  end

  def check_access_manage
    if @weight
      @tournament = @weight.tournament
    elsif params[:tournament]
      @tournament = Tournament.find(params.require(:tournament))
    end
    authorize! :manage, @tournament
  end

  def check_access_read
    authorize! :read, @weight.tournament
  end
end
