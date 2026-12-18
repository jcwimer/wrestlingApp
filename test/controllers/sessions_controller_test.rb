# frozen_string_literal: true

require 'test_helper'

class SessionsControllerTest < ActionController::TestCase
  include ActionCable::TestHelper

  def setup
    @user = users(:one)
    @user.email = 'user@example.com'
    @user.password_digest = BCrypt::Password.create('password')
    @user.save
  end

  test 'should get new' do
    get :new
    assert_response :success
    assert_select 'h1', 'Log in'
    assert_select 'form[action=?][novalidate] input[type=email]', login_path
    assert_select 'a[href=?]', new_password_reset_path, text: 'Forgot password?'
  end

  test 'login page should have forgot password link' do
    get :new
    assert_response :success
    assert_select 'a[href=?]', new_password_reset_path, text: 'Forgot password?'
  end

  test 'should create session with valid credentials' do
    post :create, params: { session: { email: @user.email, password: 'password' } }
    assert_redirected_to root_path
    assert_equal @user.id, session[:user_id]
    assert_not_nil flash[:notice]
  end

  test 'should create session with trimmed case insensitive email' do
    post :create, params: { session: { email: "  #{@user.email.upcase}  ", password: 'password' } }
    assert_redirected_to root_path
    assert_equal @user.id, session[:user_id]
    assert_equal 'Logged in successfully', flash[:notice]
  end

  email_inputs = {
    populated: { email: 'user@example.com' },
    blank: { email: '' },
    whitespace: { email: '   ' },
    nil: { email: nil },
    omitted: {}
  }
  password_inputs = {
    populated: { password: 'password' },
    blank: { password: '' },
    whitespace: { password: '   ' },
    nil: { password: nil },
    omitted: {}
  }
  email_inputs.each do |email_state, email_params|
    password_inputs.each do |password_state, password_params|
      next if email_state == :populated && password_state == :populated

      test "should reject #{email_state} email and #{password_state} password" do
        post :create, params: { session: email_params.merge(password_params) }
        assert_response :unprocessable_content
        assert_template 'new'
        assert_nil session[:user_id]
        assert_select '#alert.wd-alert--danger[role=alert]', text: %r{Invalid email/password combination}
      end
    end
  end

  [{}, { session: nil }].each do |login_params|
    test "should reject missing session credentials #{login_params.inspect}" do
      post :create, params: login_params
      assert_response :unprocessable_content
      assert_template 'new'
      assert_nil session[:user_id]
      assert_select '#alert.wd-alert--danger[role=alert]', text: %r{Invalid email/password combination}
    end
  end

  test 'should not create session with invalid email' do
    post :create, params: { session: { email: 'wrong@example.com', password: 'password' } }
    assert_response :unprocessable_content
    assert_template 'new'
    assert_nil session[:user_id]
    assert_select '#alert.wd-alert--danger[role=alert]', text: %r{Invalid email/password combination}
  end

  test 'should show the login error for a malformed email address' do
    post :create, params: { session: { email: 'not-an-email', password: 'wrong-password' } }

    assert_response :unprocessable_content
    assert_nil session[:user_id]
    assert_select '#alert[role=alert]', text: %r{Invalid email/password combination}
    assert_select 'form[action=?][novalidate]', login_path
  end

  test 'should not create session with invalid password' do
    post :create, params: { session: { email: @user.email, password: 'wrongpassword' } }
    assert_response :unprocessable_content
    assert_template 'new'
    assert_nil session[:user_id]
    assert_select '#alert.wd-alert--danger[role=alert]', text: %r{Invalid email/password combination}
  end

  test 'should destroy session' do
    session[:user_id] = @user.id
    session_id = session.id.public_id
    stream = "action_cable/#{[@user.to_gid_param, session_id].sort.join(':')}"

    assert_broadcast_on(stream, { type: 'disconnect', reconnect: false }) do
      delete :destroy
    end

    assert_redirected_to root_path
    assert_nil session[:user_id]
    assert_not_nil flash[:notice]
  end

  test 'should redirect to root after login' do
    target_url = edit_user_path(@user)
    session[:forwarding_url] = target_url
    post :create, params: { session: { email: @user.email, password: 'password' } }
    assert_redirected_to root_path
  end
end
