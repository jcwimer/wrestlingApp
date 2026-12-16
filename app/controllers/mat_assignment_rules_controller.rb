# frozen_string_literal: true

class MatAssignmentRulesController < ApplicationController
  before_action :set_tournament
  before_action :check_access_manage
  before_action :set_mat_assignment_rule, only: %i[edit update destroy]
  before_action :load_form_data, only: %i[new edit create update]

  def index
    @mat_assignment_rules = @tournament.mat_assignment_rules.includes(:mat)
    @weights_by_id = @tournament.weights.index_by(&:id) # For quick lookup
  end

  def new
    @mat_assignment_rule = @tournament.mat_assignment_rules.build
  end

  def edit; end

  def create
    @mat_assignment_rule = @tournament.mat_assignment_rules.build

    if save_rule
      redirect_to tournament_mat_assignment_rules_path(@tournament), notice: 'Mat assignment rule created successfully.'
    else
      render :new, status: :unprocessable_content
    end
  end

  def update
    if save_rule
      redirect_to tournament_mat_assignment_rules_path(@tournament), notice: 'Mat assignment rule updated successfully.'
    else
      render :edit, status: :unprocessable_content
    end
  end

  def destroy
    @mat_assignment_rule.destroy
    redirect_to tournament_mat_assignment_rules_path(@tournament),
                notice: 'Mat assignment rule was successfully deleted.'
  end

  private

  def set_tournament
    @tournament = Tournament.find(params.require(:tournament_id))
  end

  def set_mat_assignment_rule
    @mat_assignment_rule = @tournament.mat_assignment_rules.find(params.require(:id))
  end

  def check_access_manage
    authorize! :manage, @tournament
  end

  def save_rule
    submitted = params[:mat_assignment_rule]
    submitted = ActionController::Parameters.new unless submitted.is_a?(ActionController::Parameters)
    permitted = submitted.permit(:mat_id, weight_classes: [], bracket_positions: [], rounds: [])
    @mat_assignment_rule.mat_id = permitted[:mat_id]

    invalid_filters = filter_options.filter_map do |field, options|
      selections = Array(permitted[field]).compact_blank.map(&:to_s)
      available = selections & options.map(&:to_s)
      @mat_assignment_rule.public_send("#{field}=", available)
      field if (submitted[field].present? && permitted[field].nil?) || (selections - available).any?
    end

    return @mat_assignment_rule.save if invalid_filters.empty?

    @mat_assignment_rule.valid?
    invalid_filters.each { |field| @mat_assignment_rule.errors.add(field, 'include unavailable options') }
    false
  end

  def filter_options
    { weight_classes: @available_weights.map(&:id), bracket_positions: @unique_bracket_positions, rounds: @unique_rounds }
  end

  def load_form_data
    @available_mats = @tournament.mats
    @available_weights = @tournament.weights.order(:max)
    @unique_bracket_positions = @tournament.matches.distinct.pluck(:bracket_position).compact_blank
    @unique_rounds = @tournament.matches.distinct.pluck(:round).compact
  end
end
