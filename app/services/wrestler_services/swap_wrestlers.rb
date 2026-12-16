# frozen_string_literal: true

module WrestlerServices
  class SwapWrestlers
    class SwapError < StandardError; end

    attr_reader :weight, :error

    def initialize(weight: nil, tournament: nil)
      @scope_weight = weight
      @tournament = tournament
    end

    def swap_wrestlers_bracket_lines(wrestler1_id, wrestler2_id)
      @error = nil
      @weight = nil
      ids = [wrestler1_id, wrestler2_id].map { |id| id.to_s[/\A[1-9]\d*\z/]&.to_i }
      raise SwapError, 'Select two different wrestlers to swap.' if ids.any?(&:nil?) || ids.uniq.one?

      scope = @tournament ? @tournament.wrestlers : Wrestler.all
      weight = @scope_weight || scope.find_by(id: ids.first)&.weight
      raise SwapError, 'Both wrestlers must belong to the same weight class in this tournament.' unless weight

      @weight = weight
      weight.with_bracket_edit_lock do |matches|
        raise SwapError, 'The weight class no longer belongs to this tournament.' if @tournament && weight.tournament_id != @tournament.id

        wrestlers = weight.wrestlers.where(id: ids).order(:id).lock.to_a
        raise SwapError, 'Both wrestlers must belong to the same weight class in this tournament.' unless wrestlers.size == 2
        raise SwapError, 'Bracket edits are locked after the first non-BYE result in this weight class.' if weight.bracket_edits_locked?(matches)

        swap(wrestlers, matches)
      end
      true
    rescue SwapError, ActiveRecord::RecordInvalid => e
      @error = e.message
      false
    end

    private

    def swap(wrestlers, matches)
      first, second = wrestlers
      bracket_lines = wrestlers.map(&:bracket_line).reverse
      pools = wrestlers.map(&:pool).reverse
      replacements = { first.id => second.id, second.id => first.id }

      matches.each do |match|
        next unless replacements.key?(match.w1) || replacements.key?(match.w2)

        match.update!(
          w1: replacements.fetch(match.w1, match.w1),
          w2: replacements.fetch(match.w2, match.w2),
          winner_id: replacements.fetch(match.winner_id, match.winner_id)
        )
      end
      wrestlers.each_with_index do |wrestler, index|
        wrestler.update!(bracket_line: bracket_lines[index], pool: pools[index])
      end
    end
  end
end
