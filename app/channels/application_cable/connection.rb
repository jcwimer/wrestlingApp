# frozen_string_literal: true

module ApplicationCable
  class Connection < ActionCable::Connection::Base
    identified_by :current_user, :session_id

    def connect
      self.current_user = User.find_by(id: request.session[:user_id]) if request.session[:user_id]
      self.session_id = request.session.id.public_id if current_user
    end
  end
end
