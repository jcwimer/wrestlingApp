# frozen_string_literal: true

class Teampointadjust < ApplicationRecord
  belongs_to :wrestler, optional: true
  belongs_to :school, optional: true

  validates :points, numericality: { other_than: 0, greater_than: -(10**14), less_than: 10**14 }
  validate :one_target
  validate :points_fit_score_precision

  after_commit on: %i[create update] do
    advance_wrestlers_and_calc_team_score
  end

  after_commit on: :destroy do
    advance_wrestlers_and_calc_team_score
  end

  def advance_wrestlers_and_calc_team_score
    # Team score needs calculated
    if !wrestler_id.nil?
      wrestler = Wrestler.find_by(id: wrestler_id)
      return unless wrestler

      # In case this affects pool order
      if wrestler.last_match
        BracketAdvancement::AdvanceWrestler.new(wrestler, wrestler.last_match).advance
      else
        TournamentCacheInvalidator.wrestler_profiles([wrestler_id])
        TournamentCacheInvalidator.wrestler_listings([wrestler_id])
        wrestler.school.calculate_score
      end
    elsif !school_id.nil?
      School.find_by(id: school_id)&.calculate_score
    end
  end

  private

  def one_target
    errors.add(:base, 'Select either a wrestler or a school') unless wrestler_id.present? ^ school_id.present?
  end

  def points_fit_score_precision
    return if errors[:points].any?

    entered_points = BigDecimal(points_before_type_cast.to_s, exception: false)
    return if entered_points.nil? || entered_points == entered_points.round(1)

    errors.add(:points, 'must have at most one decimal place')
  end
end
