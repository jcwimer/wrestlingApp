# frozen_string_literal: true

class AllowFractionalTournamentNumbers < ActiveRecord::Migration[8.1]
  def up
    change_column :teampointadjusts, :points, :decimal, precision: 15, scale: 1
    change_column :wrestlers, :offical_weight, :decimal, precision: 15, scale: 1
  end

  def down
    change_column :wrestlers, :offical_weight, :decimal
    change_column :teampointadjusts, :points, :integer
  end
end
