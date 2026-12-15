# frozen_string_literal: true

require 'test_helper'

class UsersSignupTest < ActionDispatch::IntegrationTest
  test 'invalid signup information' do
    get signup_path
    assert_no_difference 'User.count' do
      post signup_path, params: { user: { email: 'user@invalid',
                                          password: 'foo',
                                          password_confirmation: 'bar' } }
    end
    assert_response :unprocessable_content
    assert_template 'users/new'
    assert_select 'div.error_explanation'
    assert_select 'div.alert-danger'
    assert_select '.error_explanation[role=alert] li', text: 'Password is too short (minimum is 6 characters)'
    assert_select '.error_explanation[role=alert] li', text: "Password confirmation doesn't match Password"
  end

  test 'valid signup information' do
    get signup_path
    assert_difference 'User.count', 1 do
      post signup_path, params: { user: { email: 'user@example.com',
                                          password: 'password',
                                          password_confirmation: 'password' } }
    end
    follow_redirect!
    assert_template 'static_pages/home'
    assert session[:user_id].present?
  end

  test 'failed Turbo signup displays validation messages without creating or signing in a user' do
    assert_no_difference('User.count') do
      post signup_path,
           params: { user: { email: 'not-an-email', password: 'password', password_confirmation: 'different' } },
           headers: { 'Accept' => 'text/vnd.turbo-stream.html, text/html, application/xhtml+xml' }
    end

    assert_response :unprocessable_content
    assert_nil session[:user_id]
    assert_select 'form[action=?] .error_explanation[role=alert]', signup_path do
      assert_select 'li', text: 'Email is invalid'
      assert_select 'li', text: "Password confirmation doesn't match Password"
    end
    assert_select 'input[name=?][value=?]', 'user[email]', 'not-an-email'
    assert_select 'input[type=password][value]', count: 0

    get signup_path

    assert_response :success
    assert_select '.error_explanation', count: 0
  end
end
