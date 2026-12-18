# frozen_string_literal: true

class TournamentsController < ApplicationController
  before_action :set_tournament,
                only: %i[
                  all_results delete_school_keys generate_school_keys email_school_keys reset_bout_board
                  calculate_team_scores
                  bout_sheets swap weigh_in_sheet error teampointadjust remove_teampointadjust
                  remove_school_delegate remove_delegate school_delegate delegate matches weigh_in
                  weigh_in_weight create_custom_weights show edit update destroy up_matches no_matches
                  team_scores generate_matches bracket all_brackets qrcode live_scores director
                ]
  before_action :check_access_manage,
                only: %i[
                  delete_school_keys generate_school_keys email_school_keys reset_bout_board calculate_team_scores
                  swap
                  weigh_in_sheet teampointadjust remove_teampointadjust remove_school_delegate school_delegate
                  weigh_in weigh_in_weight create_custom_weights update edit generate_matches matches qrcode director
                ]
  before_action :check_access_destroy, only: %i[destroy delegate remove_delegate]
  before_action :check_tournament_errors, only: [:generate_matches]
  before_action :check_for_matches, only: %i[all_results bracket all_brackets]
  before_action :check_access_read, only: %i[all_results up_matches bracket all_brackets live_scores]

  def director; end

  def weigh_in_sheet
    @schools = @tournament.schools.includes(wrestlers: :weight)
  end

  def calculate_team_scores
    respond_to do |format|
      if @tournament.calculate_all_team_scores
        format.html { redirect_to "/tournaments/#{@tournament.id}", notice: 'Team scores are calcuating.' }
        format.json { head :no_content }
      end
    end
  end

  def swap
    selections = params.slice(:wrestler).permit(wrestler: %i[original_id swap_id]).fetch(:wrestler, {})
    swap = WrestlerServices::SwapWrestlers.new(tournament: @tournament)
    swapped = swap.swap_wrestlers_bracket_lines(selections[:original_id], selections[:swap_id])
    destination = swap.weight ? weight_bracket_path(@tournament, swap.weight) : @tournament

    respond_to do |format|
      if swapped
        format.html { redirect_to destination, notice: 'Wrestlers successfully swapped.' }
        format.json { head :no_content }
      else
        format.html { redirect_to destination, alert: swap.error }
        format.json { render json: { error: swap.error }, status: :unprocessable_content }
      end
    end
  end

  def remove_teampointadjust
    return unless params[:teampointadjust]

    @points = @tournament.point_adjustments.find(params.require(:teampointadjust))
    @points.destroy
    respond_to do |format|
      format.html do
        redirect_to "/tournaments/#{@tournament.id}/teampointadjust", notice: 'Point adjustment removed successfully'
      end
    end
  end

  def teampointadjust
    attributes = params.slice(:teampointadjust).permit(teampointadjust: %i[wrestler_id school_id points])[:teampointadjust]
    @points = Teampointadjust.new(attributes)
    @point_adjustments = @tournament.point_adjustments
    return unless request.post?

    @points.valid?
    @points.errors.add(:wrestler, 'must belong to this tournament') if @points.wrestler_id && !@tournament.wrestlers.exists?(@points.wrestler_id)
    @points.errors.add(:school, 'must belong to this tournament') if @points.school_id && !@tournament.schools.exists?(@points.school_id)

    if @points.errors.empty? && @points.save
      redirect_to "/tournaments/#{@tournament.id}/teampointadjust", notice: 'Point adjustment added successfully'
    else
      render :teampointadjust, status: :unprocessable_content
    end
  end

  def remove_delegate
    return unless params[:delegate]

    @delegate = @tournament.delegates.find(params.require(:delegate))
    @delegate.destroy
    respond_to do |format|
      format.html do
        redirect_to "/tournaments/#{@tournament.id}/delegate", notice: 'Delegated permissions removed successfully'
      end
    end
  end

  def remove_school_delegate
    return unless params[:delegate]

    @delegate = school_delegations.find(params.require(:delegate))
    @delegate.destroy
    respond_to do |format|
      format.html do
        redirect_to "/tournaments/#{@tournament.id}/school_delegate",
                    notice: 'Delegated permissions removed successfully'
      end
    end
  end

  def school_delegate
    if params.key?(:search)
      @user = delegation_search_user
    elsif request.post?
      school_id = delegation_id(:school_delegate, :school_id)
      school = @tournament.schools.find_by(id: school_id) if school_id
      @delegate = SchoolDelegate.new(user_id: delegation_id(:school_delegate, :user_id), school: school)
      respond_to do |format|
        if @delegate.save
          format.html do
            redirect_to school_delegate_path(@tournament), notice: 'Delegated permissions added successfully'
          end
        else
          format.html do
            redirect_to school_delegate_path(@tournament),
                        alert: 'Select a valid user and a school in this tournament to delegate school permissions.'
          end
        end
      end
    end
    @users_delegates = school_delegations.includes(:user, :school)
  end

  def delegate
    if params.key?(:search)
      @user = delegation_search_user
    elsif request.post?
      @delegate = @tournament.delegates.build(user_id: delegation_id(:tournament_delegate, :user_id))
      respond_to do |format|
        if @delegate.save
          format.html do
            redirect_to tournament_delegate_path(@tournament), notice: 'Delegated permissions added successfully'
          end
        else
          format.html do
            redirect_to tournament_delegate_path(@tournament), alert: 'Select a valid user to delegate tournament permissions.'
          end
        end
      end
    end
    @users_delegates = @tournament.delegates.includes(:user)
  end

  def matches
    per_page = 50
    @page = params[:page].to_i.positive? ? params[:page].to_i : 1
    offset = (@page - 1) * per_page
    matches_table = Match.arel_table

    matches_scope = @tournament.matches.order(:bout_number)

    if params[:search].present?
      wrestlers_table = Wrestler.arel_table
      schools_table = School.arel_table
      search_terms = params.require(:search).downcase.split

      search_terms.each do |term|
        escaped_term = ActiveRecord::Base.sanitize_sql_like(term)
        pattern = "%#{escaped_term}%"

        matching_wrestler_ids = Wrestler
                                .joins(:weight)
                                .left_outer_joins(:school)
                                .where(weights: { tournament_id: @tournament.id })
                                .where(
                                  wrestlers_table[:name].matches(pattern)
                                    .or(schools_table[:name].matches(pattern))
                                )
                                .distinct
                                .select(:id)

        term_scope = @tournament.matches.where(w1: matching_wrestler_ids)
                                .or(@tournament.matches.where(w2: matching_wrestler_ids))

        term_scope = term_scope.or(@tournament.matches.where(bout_number: term.to_i)) if term.match?(/\A\d+\z/)

        matches_scope = matches_scope.where(id: term_scope.select(:id))
      end
    end

    @total_count = matches_scope.count
    @total_pages = (@total_count / per_page.to_f).ceil
    @per_page = per_page

    loser1_not_bye = matches_table[:loser1_name].not_eq('BYE').or(matches_table[:loser1_name].eq(nil))
    loser2_not_bye = matches_table[:loser2_name].not_eq('BYE').or(matches_table[:loser2_name].eq(nil))

    non_bye_scope = matches_scope.where(loser1_not_bye).where(loser2_not_bye)
    @matches_without_byes_count = non_bye_scope.count
    @unfinished_matches_without_byes_count = non_bye_scope.where(finished: [nil, 0]).count

    @matches = matches_scope
               .includes({ wrestler1: :school }, { wrestler2: :school }, { weight: :matches })
               .offset(offset)
               .limit(per_page)
    return unless @match

    @w1 = @match.wrestler1
    @w2 = @match.wrestler2
    @wrestlers = [@w1, @w2]
  end

  def weigh_in_weight
    @weight = @tournament.weights.find(params.require(:weight))
    if request.post?
      WrestlerServices::BulkRosterUpdate.new(@weight, :offical_weight).update!(params[:wrestler])
      redirect_to "/tournaments/#{@tournament.id}/weigh_in/#{@weight.id}",
                  notice: 'Weights were successfully recorded.'
      return
    end

    @wrestlers = @weight.wrestlers.includes(:school).order(:original_seed)
  rescue WrestlerServices::BulkRosterUpdate::InvalidRows, ActiveRecord::RecordInvalid, ActiveRecord::RangeError => e
    redirect_to "/tournaments/#{@tournament.id}/weigh_in/#{@weight.id}", alert: e.message
  end

  def weigh_in
    return unless @tournament

    @weights = @tournament.weights
    @weights = @weights.sort_by { |x| [x.max] }
  end

  def create_custom_weights
    entries = params[:customValue].to_s.split(',', -1).map(&:strip)
    weights = entries.filter_map { |entry| entry.to_d if entry.match?(/\A\d{1,14}(?:\.\d)?\z/) }
    if weights.empty? || weights.size != entries.size || weights.uniq.size != weights.size || weights.any?(&:zero?)
      redirect_to director_tournament_path(@tournament), status: :see_other,
                                                         alert: 'Enter a list of distinct, positive weight classes.'
      return
    end

    @tournament.create_pre_defined_weights(weights)
    redirect_to @tournament, status: :see_other
  end

  def all_brackets
    @team_scores = cached_team_scores
    @weights = @tournament.weights
  end

  def bracket
    @weight = @tournament.weights.find(params.require(:weight)) if params[:weight]
  end

  def all_results
    @matches = @tournament.matches.includes(:schools, :wrestlers, :weight)
    @round = nil
    @bracket_position = nil
  end

  def live_scores
    @mats = Mat.where(tournament_id: @tournament.id).order(:name).to_a
    keys = @mats.flat_map { |mat| [mat.scoreboard_selection_cache_key, mat.last_match_result_cache_key] }
    cached = Rails.cache.read_multi(*keys)
    selected_ids = @mats.filter_map do |mat|
      selection = cached[mat.scoreboard_selection_cache_key]
      match_id = selection && (selection[:match_id] || selection['match_id'])
      match_id if mat.queue_match_ids.include?(match_id)
    end
    match_ids = (@mats.flat_map(&:queue_match_ids).compact | selected_ids)
    matches_by_id = Match.where(id: match_ids)
                         .includes(:weight, { wrestler1: :school }, { wrestler2: :school })
                         .index_by(&:id)

    @live_score_matches = {}
    @live_score_results = {}
    @mats.each do |mat|
      selection = cached[mat.scoreboard_selection_cache_key]
      selected_id = selection && (selection[:match_id] || selection['match_id'])
      @live_score_matches[mat.id] = matches_by_id[selected_id] || matches_by_id[mat.queue1]
      @live_score_results[mat.id] = cached[mat.last_match_result_cache_key]
    end
  end

  def generate_matches
    TournamentServices::GenerateTournamentMatches.new(@tournament).generate
    redirect_to @tournament, notice: 'Match generation was submitted.'
  end

  def team_scores
    @team_scores = cached_team_scores
  end

  def no_matches; end

  def qrcode
    @tournament_url = tournament_url(@tournament)
    @qrcode = RQRCode::QRCode.new(@tournament_url)
  end

  def up_matches
    @matches = @tournament.up_matches_unassigned_matches
    @mats = @tournament.up_matches_mats
  end

  def bout_sheets
    matches_scope = @tournament.matches
                               .where('loser1_name != ? OR loser1_name IS NULL', 'BYE')
                               .where('loser2_name != ? OR loser2_name IS NULL', 'BYE')

    return unless params[:round]

    round = params[:round]
    @matches = if round == 'All'
                 matches_scope
                   .includes(:weight)
                   .order(:bout_number)
               else
                 matches_scope
                   .where(round: round)
                   .includes(:weight)
                   .order(:bout_number)
               end

    wrestler_ids = @matches.flat_map { |match| [match.w1, match.w2] }.compact.uniq
    @wrestlers_by_id = Wrestler.includes(:school).where(id: wrestler_ids).index_by(&:id)
  end

  def index
    per_page = 20
    @page = params[:page].to_i.positive? ? params[:page].to_i : 1
    offset = (@page - 1) * per_page

    tournaments = if params[:search].present?
                    Tournament.search_date_name(params[:search])
                  else
                    Tournament.all
                  end

    @total_count = tournaments.count
    @total_pages = (@total_count / per_page.to_f).ceil
    @per_page = per_page

    tournaments_table = Tournament.arel_table
    date_distance = Arel::Nodes::NamedFunction.new(
      'ABS',
      [tournaments_table[:date_sort_key] - Date.current.jd]
    )

    @tournaments = tournaments
                   .order(date_distance.asc, tournaments_table[:date].asc, tournaments_table[:id].asc)
                   .offset(offset)
                   .limit(per_page)
  end

  def show
    @public_tournament_posts = @tournament.tournament_posts.where(is_public: true).order(created_at: :desc, id: :desc)
    @schools = @tournament.schools.includes(:delegates).sort_by(&:name)
    @weights = @tournament.weights.includes(:wrestlers).sort_by { |x| [x.max] }
    @mats = @tournament.mats.sort_by(&:name)
    @school_participant_counts = @tournament.wrestlers.group(:school_id).count if can?(:read, @tournament)
  end

  def new
    @tournament = Tournament.new
  end

  def edit; end

  def create
    redirect_to root_path unless user_signed_in?
    @tournament = Tournament.new(tournament_params)
    @tournament.user_id = current_user.id
    respond_to do |format|
      if @tournament.save
        format.html { redirect_to @tournament, notice: 'Tournament was successfully created.' }
        format.json { render action: 'show', status: :created, location: @tournament }
      else
        format.html { render :new, status: :unprocessable_content }
        format.json { render json: @tournament.errors, status: :unprocessable_content }
      end
    end
  end

  def update
    respond_to do |format|
      if @tournament.update(tournament_params)
        format.html { redirect_to @tournament, notice: 'Tournament was successfully updated.' }
        format.json { head :no_content }
      else
        format.html { render :edit, status: :unprocessable_content }
        format.json { render json: @tournament.errors, status: :unprocessable_content }
      end
    end
  end

  def destroy
    @tournament.destroy_with_dependents!
    respond_to do |format|
      format.html { redirect_to tournaments_url }
      format.json { head :no_content }
    end
  end

  def error; end

  def reset_bout_board
    @tournament.reset_and_fill_bout_board
    redirect_to tournament_path(@tournament),
                notice: 'Successfully reset the bout board. Please have all mat table workers refresh their page.'
  end

  def generate_school_keys
    @tournament.schools.each do |school|
      school.update(permission_key: SecureRandom.uuid)
    end
    redirect_to school_delegate_path(@tournament), notice: 'School permission keys generated successfully.'
  end

  def delete_school_keys
    @tournament.schools.update_all(permission_key: nil)
    redirect_to school_delegate_path(@tournament), notice: 'All school permission keys have been deleted.'
  end

  def email_school_keys
    schools = @tournament.schools.where.not(email: [nil, '']).where.not(permission_key: [nil, ''])
    count = schools.count
    schools.find_each do |school|
      EmailSchoolPermissionKeyJob.perform_later_with_enqueue_retry(school.id, school.permission_key, request.base_url)
    end

    notice = if count.positive?
               "Permission key emails queued for #{count} #{'school'.pluralize(count)}."
             else
               'No schools with an email address and permission key were eligible for email.'
             end
    redirect_to school_delegate_path(@tournament), notice: notice
  end

  private

  def school_delegations
    SchoolDelegate.where(school_id: @tournament.schools.select(:id))
  end

  def delegation_search_user
    email = params[:search]
    User.find_by(email: email) if email.is_a?(String) && email.present?
  end

  def delegation_id(scope, key)
    attributes = params[scope]
    return unless attributes.is_a?(ActionController::Parameters)

    value = attributes[key]
    value if /\A[1-9][0-9]*\z/.match?(value.to_s)
  end

  # Use callbacks to share common setup or constraints between actions.
  def set_tournament
    @tournament = if action_name == 'live_scores'
                    Tournament.find_by(id: params[:id])
                  elsif %w[show up_matches bracket all_brackets team_scores].include?(action_name)
                    Tournament.includes(:user, :delegates).find_by(id: params[:id])
                  else
                    Tournament.includes(:user, :delegates, :mats, :schools, :weights, :matches,
                                        wrestlers: %i[school weight matches_as_w1 matches_as_w2]).find_by(id: params[:id])
                  end
  end

  def cached_team_scores
    Rails.cache.fetch(TournamentCacheInvalidator.team_scores_data_key(@tournament.id)) do
      @tournament.schools.map do |school|
        {
          id: school.id,
          name: school.name,
          abbreviation: school.abbreviation,
          score: school.page_score_string
        }
      end.sort_by { |school| [-school[:score].to_f, school[:name]] }
    end
  end

  # Never trust parameters from the scary internet, only allow the white list through.
  def tournament_params
    params.require(:tournament).permit(:name, :address, :director, :director_email, :tournament_type, :weigh_in_ref,
                                       :date, :original_id, :swap_id, :is_public)
  end

  # Check for tournament owner
  def check_access_destroy
    authorize! :destroy, @tournament
  end

  def check_access_manage
    authorize! :manage, @tournament
  end

  def check_access_read
    authorize! :read, @tournament
  end

  def check_for_matches
    return unless @tournament
    return unless @tournament.matches.empty? || (@tournament.curently_generating_matches == 1)

    redirect_to "/tournaments/#{@tournament.id}/no_matches"
  end

  def check_tournament_errors
    return if @tournament.match_generation_error.nil?

    respond_to do |format|
      format.html { redirect_to "/tournaments/#{@tournament.id}/error" }
    end
  end
end
