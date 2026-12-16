# frozen_string_literal: true

class MatAssignmentRule < ApplicationRecord
  belongs_to :mat
  belongs_to :tournament

  validate :mat_belongs_to_tournament
  validate :filter_selected, except_on: :tournament_backup_import

  # Convert comma-separated values to arrays
  def weight_classes
    split_filters(super).map(&:to_i)
  end

  def weight_classes=(value)
    super(serialize_filters(value))
  end

  def bracket_positions
    split_filters(super)
  end

  def bracket_positions=(value)
    super(serialize_filters(value))
  end

  def rounds
    split_filters(super).map(&:to_i)
  end

  def rounds=(value)
    super(serialize_filters(value))
  end

  private

  def split_filters(value)
    value.to_s.split(',').compact_blank
  end

  def serialize_filters(value)
    value.is_a?(Array) ? value.compact_blank.join(',') : value
  end

  def mat_belongs_to_tournament
    errors.add(:mat, 'must belong to this tournament') if mat && mat.tournament_id != tournament_id
  end

  def filter_selected
    return if weight_classes.any? || bracket_positions.any? || rounds.any?

    errors.add(:base, 'Select at least one weight class, bracket position, or round.')
  end
end
