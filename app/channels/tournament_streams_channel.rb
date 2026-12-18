# frozen_string_literal: true

class TournamentStreamsChannel < ApplicationCable::Channel
  def subscribed
    if params[:mat_id].present?
      mat = Mat.find_by(id: params[:mat_id])
      return reject unless mat && can_access_tournament?(:manage, mat.tournament_id)

      stream_tournament(self.class.broadcasting_for(mat), mat.tournament_id, action: :manage)
    else
      tournament = Tournament.find_by(id: params[:tournament_id])
      return reject unless tournament && can?(:read, tournament)

      stream_tournament(self.class.broadcasting_for(tournament), tournament.id)
    end
  end
end
