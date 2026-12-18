# frozen_string_literal: true

class SessionsController < ApplicationController
  def new; end

  def create
    email = params.dig(:session, :email).to_s.strip.downcase
    password = params.dig(:session, :password).to_s
    user = User.find_by(email: email)
    if password.present? && user&.authenticate(password)
      session[:user_id] = user.id
      redirect_to root_path, notice: 'Logged in successfully'
    else
      flash.now[:alert] = 'Invalid email/password combination'
      render 'new', status: :unprocessable_content
    end
  end

  def destroy
    user = current_user
    session_id = session.id.public_id if user
    reset_session
    ActionCable.server.remote_connections.where(current_user: user, session_id: session_id).disconnect(reconnect: false) if user
    redirect_to root_path, notice: 'Logged out successfully'
  end
end
