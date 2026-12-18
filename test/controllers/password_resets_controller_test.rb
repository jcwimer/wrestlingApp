# frozen_string_literal: true

require 'test_helper'

class PasswordResetsControllerTest < ActionController::TestCase
  def setup
    @user = users(:one)
    @user.email = 'user@example.com'
    @user.password_digest = BCrypt::Password.create('password')
    @user.save!
    @user.reload

    # Configure email for testing
    setup_test_mailer
  end

  test 'should get new' do
    get :new
    assert_response :success
    assert_select 'h1', 'Forgot password'
    assert_select 'form[action=?]', password_resets_path
  end

  test 'should not create password reset with invalid email' do
    attributes = @user.attributes
    assert_no_difference('ActionMailer::Base.deliveries.size') do
      post :create, params: { password_reset: { email: 'invalid@example.com' } }
    end
    assert_template 'new'
    assert_select '#alert', text: /Email address not found/
    assert_equal attributes, @user.reload.attributes
    assert_nil session[:user_id]
  end

  {
    omitted_payload: {},
    nil_payload: { password_reset: nil },
    blank_payload: { password_reset: '' },
    whitespace_payload: { password_reset: '   ' },
    omitted_email: { password_reset: {} },
    nil_email: { password_reset: { email: nil } },
    blank_email: { password_reset: { email: '' } },
    whitespace_email: { password_reset: { email: " \t " } }
  }.each do |name, parameters|
    test "rejects reset request with #{name}" do
      attributes = @user.attributes

      assert_no_difference('ActionMailer::Base.deliveries.size') do
        post :create, params: parameters
      end

      assert_response :unprocessable_content
      assert_template 'new'
      assert_select '#alert', text: /Email address not found/
      assert_equal attributes, @user.reload.attributes
      assert_nil session[:user_id]
    end
  end

  test 'should create password reset with valid email' do
    post :create, params: { password_reset: { email: @user.email } }
    assert_not_equal @user.reset_digest, @user.reload.reset_digest
    assert_equal 1, ActionMailer::Base.deliveries.size
    assert_not_nil flash[:notice]
    assert_redirected_to root_url
  end

  test 'normalizes email when requesting a password reset' do
    assert_difference('ActionMailer::Base.deliveries.size', 1) do
      post :create, params: { password_reset: { email: "  #{@user.email.upcase}  " } }
    end

    assert_redirected_to root_url
    assert_not_nil @user.reload.reset_digest
    assert_equal [@user.email], ActionMailer::Base.deliveries.last.to
  end

  test 'should get edit with valid token' do
    post :create, params: { password_reset: { email: @user.email } }
    user = assigns(:user)

    # Valid token, correct email
    get :edit, params: { id: user.reset_token, email: user.email }
    assert_response :success
    assert_select 'input[name=?]', 'user[password]'
    assert_select 'input[name=?]', 'user[password_confirmation]'
  end

  test 'should update password with valid info' do
    post :create, params: { password_reset: { email: @user.email } }
    user = assigns(:user)

    # Valid token, correct email, valid info
    patch :update, params: {
      id: user.reset_token,
      email: user.email,
      user: {
        password: 'newpassword',
        password_confirmation: 'newpassword'
      }
    }

    old_digest = @user.password_digest
    assert_not_equal old_digest, @user.reload.password_digest
    assert @user.authenticate('newpassword')
    assert_not @user.authenticate('password')
    assert_nil @user.reset_digest
    assert_nil @user.reset_sent_at
    assert_not @user.authenticated?(:reset, user.reset_token)
    assert_equal @user.id, session[:user_id]
    assert_not_nil flash[:notice]
    assert_redirected_to root_url
  end

  test 'resets the password without changing a legacy email address' do
    legacy_email = '"legacy user"@example.com'
    @user.update_columns(email: legacy_email)
    @user.create_reset_digest

    patch :update, params: {
      id: @user.reset_token, email: legacy_email,
      user: { password: 'newpassword', password_confirmation: 'newpassword' }
    }

    assert_redirected_to root_url
    assert_equal legacy_email, @user.reload.email
    assert @user.authenticate('newpassword')
  end

  {
    omitted_payload: [{}, "Password can't be empty"],
    nil_payload: [{ user: nil }, "Password can't be empty"],
    blank_payload: [{ user: '' }, "Password can't be empty"],
    whitespace_payload: [{ user: '   ' }, "Password can't be empty"],
    omitted_password: [{ user: { password_confirmation: 'newpassword' } }, "Password can't be empty"],
    nil_password: [{ user: { password: nil, password_confirmation: 'newpassword' } }, "Password can't be empty"],
    blank_password: [{ user: { password: '', password_confirmation: '' } }, "Password can't be empty"],
    whitespace_password: [{ user: { password: '      ', password_confirmation: '      ' } }, "Password can't be empty"],
    short_password: [{ user: { password: 'abcde', password_confirmation: 'abcde' } }, 'Password is too short (minimum is 6 characters)'],
    omitted_confirmation: [{ user: { password: 'newpassword' } }, "Password confirmation can't be blank"],
    nil_confirmation: [{ user: { password: 'newpassword', password_confirmation: nil } }, "Password confirmation can't be blank"],
    blank_confirmation: [{ user: { password: 'newpassword', password_confirmation: '' } }, "Password confirmation can't be blank"],
    whitespace_confirmation: [{ user: { password: 'newpassword', password_confirmation: '   ' } }, "Password confirmation can't be blank"],
    mismatched_confirmation: [{ user: { password: 'newpassword', password_confirmation: 'different' } }, "Password confirmation doesn't match Password"]
  }.each do |name, (parameters, error)|
    test "rejects password update with #{name}" do
      @user.create_reset_digest
      attributes = @user.reload.attributes

      assert_no_difference('ActionMailer::Base.deliveries.size') do
        patch :update, params: { id: @user.reset_token, email: @user.email }.merge(parameters)
      end

      assert_response :unprocessable_content
      assert_template 'edit'
      assert_select '.error_explanation li', text: error
      assert_equal attributes, @user.reload.attributes
      assert @user.authenticate('password')
      assert @user.authenticated?(:reset, @user.reset_token)
      assert_nil session[:user_id]
    end
  end

  test 'accepts a six character password' do
    @user.create_reset_digest
    old_digest = @user.password_digest

    assert_no_difference('ActionMailer::Base.deliveries.size') do
      patch :update, params: {
        id: @user.reset_token, email: @user.email,
        user: { password: 'abcdef', password_confirmation: 'abcdef' }
      }
    end

    assert_redirected_to root_url
    assert_equal 'Password has been reset', flash[:notice]
    assert_not_equal old_digest, @user.reload.password_digest
    assert @user.authenticate('abcdef')
    assert_not @user.authenticate('password')
    assert_equal @user.id, session[:user_id]
  end

  test 'rejects password update with an invalid token' do
    @user.create_reset_digest
    assert_rejected_token('invalid-token', root_url)
  end

  test 'rejects password update with an expired token' do
    @user.create_reset_digest
    @user.update_columns(reset_sent_at: 3.hours.ago)
    assert_rejected_token(@user.reset_token, new_password_reset_url)
    assert_equal 'Password reset has expired', flash[:alert]
  end

  private

  def assert_rejected_token(token, destination)
    attributes = @user.reload.attributes

    assert_no_difference('ActionMailer::Base.deliveries.size') do
      patch :update, params: {
        id: token, email: @user.email,
        user: { password: 'newpassword', password_confirmation: 'newpassword' }
      }
    end

    assert_redirected_to destination
    assert_equal attributes, @user.reload.attributes
    assert @user.authenticate('password')
    assert_nil session[:user_id]
  end
end
