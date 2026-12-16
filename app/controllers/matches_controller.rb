# frozen_string_literal: true

class MatchesController < ApplicationController
  before_action :set_match,
                only: %i[show edit update stat state spectate edit_assignment update_assignment]
  before_action :check_access, only: %i[edit update stat state edit_assignment update_assignment]
  before_action :check_read_access, only: [:spectate]

  # GET /matches/1
  # GET /matches/1.json
  def show
    @tournament = @match.tournament
  end

  # GET /matches/1/edit
  def edit
    @match = Match.where(id: params[:match]).includes(:wrestlers).first if params[:match]
    if @match
      @wrestlers = @match.weight.wrestlers
      @tournament = @match.tournament
    end
    session[:return_path] = "/tournaments/#{@match.tournament.id}/matches"
  end

  def stat
    load_match_stat_context
  end

  def state
    load_match_stat_context
    @match_state_ruleset = 'folkstyle_usa'
  end

  # GET /matches/:id/spectate
  def spectate
    # Similar to stat, but potentially simplified for read-only view
    # We mainly need @match for the view to get the ID
    # and maybe initial wrestler names/schools
    if @match
      @wrestler1_name = @match.w1 ? @match.wrestler1.name : 'Not assigned'
      @wrestler1_school_name = @match.w1 ? @match.wrestler1.school.name : 'N/A'
      @wrestler2_name = @match.w2 ? @match.wrestler2.name : 'Not assigned'
      @wrestler2_school_name = @match.w2 ? @match.wrestler2.school.name : 'N/A'
      @tournament = @match.tournament
    else
      # Handle case where match isn't found, perhaps redirect or render error
      redirect_to root_path, alert: 'Match not found.'
    end
  end

  # GET /matches/1/edit_assignment
  def edit_assignment
    @tournament = @match.tournament
    @mats = @tournament.mats.sort_by(&:name)
    @current_mat = @match.mat
    @current_queue_position = @current_mat&.queue_position_for_match(@match)
    session[:return_path] = "/tournaments/#{@tournament.id}/matches"
  end

  # PATCH /matches/1/update_assignment
  def update_assignment
    @tournament = @match.tournament
    assignment = params[:match]
    return redirect_to assignment_return_path unless assignment.is_a?(ActionController::Parameters) && assignment.key?(:mat_id)

    mat_id = assignment[:mat_id]
    queue_position = assignment[:queue_position]
    if mat_id.nil? || (mat_id.is_a?(String) && mat_id.blank?)
      MatQueueOperation.new(@tournament).remove(@match.id, exclude_from_refill: true)
      return redirect_to assignment_return_path, notice: 'Match assignment cleared.'
    end

    if queue_position.blank?
      redirect_to edit_assignment_match_path(@match), alert: 'Queue position is required when selecting a mat.'
      return
    end

    unless %w[1 2 3 4].include?(queue_position.to_s)
      redirect_to edit_assignment_match_path(@match), alert: 'Queue position must be between 1 and 4.'
      return
    end

    mat = @tournament.mats.find_by(id: mat_id) if positive_id?(mat_id)
    unless mat
      redirect_to edit_assignment_match_path(@match), alert: 'Selected mat was not found.'
      return
    end

    mat.assign_match_to_queue!(@match, queue_position)
    redirect_to assignment_return_path, notice: 'Match assignment updated.'
  end

  # PATCH/PUT /matches/1
  # PATCH/PUT /matches/1.json
  def update
    respond_to do |format|
      if save_match_update
        MatchChannel.broadcast_to(@match, { w1_stat: @match.w1_stat, w2_stat: @match.w2_stat }) unless @match.result_changed_in_last_save?

        redirect_path = resolve_match_redirect_path(session[:return_path]) || "/tournaments/#{@match.tournament.id}"
        format.html { redirect_to redirect_path, notice: 'Match was successfully updated.' }
        session.delete(:return_path)
        format.json { head :no_content }
      else
        error_path = resolve_match_redirect_path(session[:error_return_path]) || "/tournaments/#{@match.tournament.id}"
        format.html { redirect_to error_path, alert: "Match did not save because: #{@match.errors.full_messages}" }
        format.json { render json: @match.errors, status: :unprocessable_content }
      end
    end
  end

  private

  def assignment_return_path
    session.delete(:return_path) || "/tournaments/#{@tournament.id}/matches"
  end

  def save_match_update
    attributes = match_params
    @match.with_lock do
      @match.assign_attributes(attributes)
      validate_participant_edit(attributes.slice(:w1, :w2))
      @match.errors.empty? && @match.save
    end
  end

  def validate_participant_edit(participant_attributes)
    participant_attributes.each do |slot, id|
      next if id.nil? || (id.is_a?(String) && id.blank?) || positive_id?(id)

      @match.errors.add(slot, 'must be a wrestler ID or blank')
    end
    return unless @match.will_save_change_to_w1? || @match.will_save_change_to_w2?

    participants = [@match.w1, @match.w2].compact
    if @match.finished_in_database == 1
      @match.errors.add(:base, 'Wrestlers cannot be changed after a match is finished.')
    elsif participants != participants.uniq
      @match.errors.add(:base, 'The two wrestlers must be different.')
    elsif @match.wrestlers.where(id: participants).count != participants.size
      @match.errors.add(:base, 'Both wrestlers must belong to this weight.')
    end
  end

  def positive_id?(value)
    /\A[1-9][0-9]*\z/.match?(value.to_s)
  end

  # Use callbacks to share common setup or constraints between actions.
  def set_match
    @match = Match.find(params.require(:id))
  end

  # Never trust parameters from the scary internet, only allow the white list through.
  def match_params
    params.require(:match).permit(:w1, :w2, :w1_stat, :w2_stat, :winner_id, :win_type, :score, :overtime_type,
                                  :finished, :round)
  end

  def check_access
    authorize! :manage, @match.tournament
  end

  def check_read_access
    authorize! :read, @match.tournament
  end

  def sanitize_redirect_path(path)
    return nil if path.blank?

    uri = URI.parse(path)
    return nil if uri.scheme.present? || uri.host.present?

    uri.to_s
  rescue URI::InvalidURIError
    nil
  end

  def resolve_match_redirect_path(fallback_path)
    sanitize_redirect_path(params[:redirect_to].presence) || sanitize_redirect_path(fallback_path)
  end

  def load_match_stat_context
    @match = Match.where(id: params[:match]).includes(:wrestlers).first if params[:match]

    @wrestlers = []
    if @match
      if @match.w1
        @wrestler1_name = @match.wrestler1.name
        @wrestler1_school_name = @match.wrestler1.school.name
        @wrestler1_last_match = @match.wrestler1.last_match
        @wrestlers.push(@match.wrestler1)
      else
        @wrestler1_name = 'Not assigned'
        @wrestler1_school_name = 'N/A'
        @wrestler1_last_match = nil
      end

      if @match.w2
        @wrestler2_name = @match.wrestler2.name
        @wrestler2_school_name = @match.wrestler2.school.name
        @wrestler2_last_match = @match.wrestler2.last_match
        @wrestlers.push(@match.wrestler2)
      else
        @wrestler2_name = 'Not assigned'
        @wrestler2_school_name = 'N/A'
        @wrestler2_last_match = nil
      end

      @tournament = @match.tournament
    end

    if @match&.mat
      @mat = @match.mat
      @mat_queue_page_path = stat_mat_path(@mat) if action_name == 'stat'
      queue_position = @mat.queue_position_for_match(@match)
      @next_match = queue_position == 1 ? @mat.queue2_match : nil
      @show_next_bout_button = queue_position == 1
    end

    default_redirect_path = "/tournaments/#{@tournament.id}/matches"
    @match_results_redirect_path = sanitize_redirect_path(params[:redirect_to].presence) || default_redirect_path
    session[:return_path] = @match_results_redirect_path
    session[:error_return_path] = request.original_fullpath
  end
end
