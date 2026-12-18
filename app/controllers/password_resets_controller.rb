# frozen_string_literal: true

class PasswordResetsController < ApplicationController
  before_action :load_user, only: %i[edit update]
  before_action :verify_reset_token, only: :edit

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
    return redirect_to root_url unless @user

    updated = @user.with_lock do
      verify_reset_token
      save_password unless performed?
    end
    return if performed?

    if updated
      session[:user_id] = @user.id
      redirect_to root_url, notice: 'Password has been reset'
    else
      render 'edit', status: :unprocessable_content
    end
  end

  private

  def save_password
    attributes = user_params
    return @user.update(attributes.merge(reset_digest: nil, reset_sent_at: nil)) if attributes[:password].present?

    @user.errors.add(:password, "can't be empty")
    false
  end

  def user_params
    (params[:user].presence || ActionController::Parameters.new).permit(:password, :password_confirmation)
  end

  def load_user
    @user = User.find_by(email: params[:email])
  end

  def verify_reset_token
    if !@user&.authenticated?(:reset, params[:id])
      redirect_to root_url
    elsif @user.password_reset_expired?
      redirect_to new_password_reset_url, alert: 'Password reset has expired'
    end
  end
end
