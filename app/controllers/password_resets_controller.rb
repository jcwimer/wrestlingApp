# frozen_string_literal: true

class PasswordResetsController < ApplicationController
  before_action :load_user, only: %i[edit update]
  before_action :valid_user, only: %i[edit update]
  before_action :check_expiration, only: %i[edit update]

  def new; end

  def edit; end

  def create
    email = (params[:password_reset].presence || {})[:email].to_s.strip.downcase
    @user = User.find_by(email: email) if email.present?
    if @user
      @user.create_reset_digest
      @user.send_password_reset_email
      redirect_to root_url, notice: 'Email sent with password reset instructions'
    else
      flash.now[:alert] = 'Email address not found'
      render 'new', status: :unprocessable_content
    end
  end

  def update
    if user_params[:password].blank?
      @user.errors.add(:password, "can't be empty")
      render 'edit', status: :unprocessable_content
    elsif @user.update(user_params)
      session[:user_id] = @user.id
      redirect_to root_url, notice: 'Password has been reset'
    else
      render 'edit', status: :unprocessable_content
    end
  end

  private

  def user_params
    (params[:user].presence || ActionController::Parameters.new).permit(:password, :password_confirmation)
  end

  def load_user
    @user = User.find_by(email: params[:email])
  end

  def valid_user
    return if @user&.authenticated?(:reset, params[:id])

    redirect_to root_url
  end

  def check_expiration
    return unless @user.password_reset_expired?

    redirect_to new_password_reset_url, alert: 'Password reset has expired'
  end
end
