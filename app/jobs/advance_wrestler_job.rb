# frozen_string_literal: true

class AdvanceWrestlerJob < ApplicationJob
  queue_as :default
  limits_concurrency to: 1, key: ->(*arguments) { "tournament:#{arguments.last}" }, group: 'tournament_updates'

  def perform(match_ids, tournament_id, legacy_tournament_id = nil)
    if legacy_tournament_id
      match_ids = [tournament_id.id]
      tournament_id = legacy_tournament_id
    end

    tournament = Tournament.find(tournament_id)
    matches = Match.where(id: Array(match_ids)).to_a
    job_name = "Advancing #{matches.size == 1 ? "bout #{matches.first&.bout_number}" : 'tournament matches'}"
    job_status = TournamentJobStatus.create!(
      tournament: tournament,
      job_name: job_name,
      status: 'Running',
      details: "Match IDs: #{matches.map(&:id).join(', ')}"
    )

    begin
      tracker = { processed: Set.new, weight_ids: Set.new, wrestler_ids: Set.new, contexts: {} }
      Match.transaction do
        tournament.mats.order(:id).lock.load
        locked_matches = Match.where(weight_id: matches.map(&:weight_id).uniq).order(:id).lock.index_by(&:id)
        current_matches = matches.filter_map { |match| locked_matches[match.id] }
        wrestler_ids = current_matches.flat_map { |match| [match.w1, match.w2] }.compact.uniq
        wrestlers_by_id = Wrestler.where(id: wrestler_ids).index_by(&:id)
        current_matches.each do |match|
          wrestler_ids = [match.w1, match.w2].compact.uniq
          wrestler_ids = [nil] if wrestler_ids.empty? && match.double_bye?
          wrestler_ids.each do |wrestler_id|
            wrestler = wrestlers_by_id[wrestler_id]
            if wrestler || match.double_bye?
              BracketAdvancement::AdvanceWrestler.new(wrestler, match).advance_raw(tracker:, invalidate: false,
                                                                                   reload: false)
            end
          end
        end
      end

      Weight.where(id: matches.map(&:weight_id).uniq).find_each do |weight|
        AutomaticResultsJob.perform_now(weight)
      end

      CalculateTournamentTeamScoresJob.perform_now(tournament.id)
      TournamentCacheInvalidator.advancement_completed(tracker[:weight_ids].to_a, tracker[:wrestler_ids].to_a)
      TournamentJobStatus.complete_job(tournament.id, job_name)
    rescue StandardError => e
      job_status.update(status: 'Errored', details: "Error: #{e.message}")
      raise
    end
  end
end
