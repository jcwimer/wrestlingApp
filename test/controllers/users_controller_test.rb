# frozen_string_literal: true

require 'test_helper'

class UsersControllerTest < ActionController::TestCase
  def setup
    @user = users(:one)
    @user.password_digest = BCrypt::Password.create('password')
    @user.save

    @other_user = users(:two)
    @other_user.password_digest = BCrypt::Password.create('password')
    @other_user.save
  end

  test 'should get new' do
    get :new
    assert_response :success
    assert_template 'users/new'
  end

  test 'should create user with valid information' do
    assert_difference('User.count') do
      post :create, params: { user: { email: 'test@example.com',
                                      password: 'password', password_confirmation: 'password' } }
    end
    assert_redirected_to root_path
    user = User.find(session[:user_id])
    assert_equal 'test@example.com', user.email
    assert user.authenticate('password')
  end

  test 'should not create user with invalid information' do
    assert_no_difference('User.count') do
      post :create, params: { user: { email: 'invalid',
                                      password: 'pass', password_confirmation: 'word' } }
    end
    assert_response :unprocessable_content
    assert_template 'new'
    assert_nil session[:user_id]
    assert_select '.error_explanation[role=alert] li', text: 'Email is invalid'
    assert_select '.error_explanation[role=alert] li', text: 'Password is too short (minimum is 6 characters)'
    assert_select '.error_explanation[role=alert] li', text: "Password confirmation doesn't match Password"
  end

  test 'should get edit when logged in' do
    sign_in(@user)
    get :edit, params: { id: @user.id }
    assert_response :success
    assert_template 'users/edit'
  end

  test 'should redirect edit when not logged in' do
    get :edit, params: { id: @user.id }
    assert_redirected_to login_path
  end

  test 'should redirect edit when logged in as wrong user' do
    sign_in(@other_user)
    get :edit, params: { id: @user.id }
    assert_redirected_to root_path
  end

  test 'should update user with valid information' do
    sign_in(@user)
    patch :update, params: { id: @user.id, user: {
      password: 'newpassword',
      password_confirmation: 'newpassword'
    } }
    assert_redirected_to root_path
    @user.reload
    assert @user.authenticate('newpassword')
    assert_not @user.authenticate('password')
  end

  test 'should not update user with invalid information' do
    sign_in(@user)
    patch :update, params: { id: @user.id, user: {
      password: 'new',
      password_confirmation: 'password'
    } }
    assert_response :unprocessable_content
    assert_template 'edit'
    assert_select '.error_explanation[role=alert] li', text: 'Password is too short (minimum is 6 characters)'
    assert @user.reload.authenticate('password')
  end

  test 'should redirect update when not logged in' do
    patch :update, params: { id: @user.id, user: { email: 'new@example.com' } }
    assert_redirected_to login_path
  end

  test 'should redirect update when logged in as wrong user' do
    sign_in(@other_user)
    patch :update, params: { id: @user.id, user: { email: 'new@example.com' } }
    assert_redirected_to root_path
  end

  %i[populated blank omitted].repeated_permutation(3) do |email_state, password_state, confirmation_state|
    test "signup with #{email_state} email #{password_state} password and #{confirmation_state} confirmation" do
      attributes = signup_attributes
      states = { email: email_state, password: password_state, password_confirmation: confirmation_state }
      states.each do |field, state|
        attributes[field] = '' if state == :blank
        attributes.delete(field) if state == :omitted
      end

      valid = states.values.all?(:populated)
      assert_difference('User.count', valid ? 1 : 0) do
        post :create, params: { user: attributes }
      end

      if valid
        assert_redirected_to root_path
        assert User.find(session[:user_id]).authenticate('password')
      else
        assert_signup_failure
        states.each do |field, state|
          next if state == :populated || (field == :password_confirmation && password_state != :populated)

          assert_select '.error_explanation[role=alert] li', text: "#{field.to_s.humanize} can't be blank"
        end
      end
    end
  end

  {
    email: [nil, '   ', 'not-an-email'],
    password: [nil, '      ', '12345'],
    password_confirmation: [nil, '   ', 'different']
  }.each do |field, values|
    values.each do |value|
      test "signup rejects #{field} #{value.inspect} independently" do
        attributes = signup_attributes.merge(field => value)
        attributes[:password_confirmation] = value if field == :password

        assert_no_difference('User.count') do
          post :create, params: { user: attributes }
        end

        assert_signup_failure
        message = if value.blank?
                    "#{field.to_s.humanize} can't be blank"
                  elsif field == :email
                    'Email is invalid'
                  elsif field == :password
                    'Password is too short (minimum is 6 characters)'
                  else
                    "Password confirmation doesn't match Password"
                  end
        assert_select '.error_explanation[role=alert] li', text: message
      end
    end
  end

  [{}, { user: nil }].each do |signup_params|
    test "signup rejects missing user fields #{signup_params.inspect}" do
      assert_no_difference('User.count') { post :create, params: signup_params }

      assert_signup_failure
      assert_select '.error_explanation[role=alert] li', text: "Email can't be blank"
      assert_select '.error_explanation[role=alert] li', text: "Password can't be blank"
    end
  end

  test 'signup rejects case insensitive duplicate email with a visible error' do
    assert_no_difference('User.count') do
      post :create, params: { user: signup_attributes.merge(email: " #{@user.email.upcase} ") }
    end

    assert_signup_failure
    assert_select '.error_explanation[role=alert] li', text: 'Email has already been taken'
  end

  test 'signup normalizes email and accepts a six character password' do
    post :create, params: { user: {
      email: ' New+tag@Example.COM ', password: '123456', password_confirmation: '123456'
    } }

    assert_redirected_to root_path
    user = User.find(session[:user_id])
    assert_equal 'new+tag@example.com', user.email
    assert user.authenticate('123456')
  end

  %i[populated blank omitted].repeated_permutation(2) do |password_state, confirmation_state|
    test "profile update with #{password_state} password and #{confirmation_state} confirmation" do
      sign_in(@user)
      digest = @user.password_digest
      attributes = { email: 'changed@example.com', password: 'newpassword', password_confirmation: 'newpassword' }
      { password: password_state, password_confirmation: confirmation_state }.each do |field, state|
        attributes[field] = '' if state == :blank
        attributes.delete(field) if state == :omitted
      end

      patch :update, params: { id: @user.id, user: attributes }

      if password_state == :populated && confirmation_state != :populated
        assert_response :unprocessable_content
        assert_template 'edit'
        assert_select '.error_explanation[role=alert] li', text: "Password confirmation can't be blank"
        assert_equal 'test@test.com', @user.reload.email
        assert_equal digest, @user.password_digest
      else
        assert_redirected_to root_path
        assert_equal 'changed@example.com', @user.reload.email
        if password_state == :populated
          assert @user.authenticate('newpassword')
          assert_not @user.authenticate('password')
        else
          assert_equal digest, @user.password_digest
          assert @user.authenticate('password')
        end
      end
    end
  end

  {
    email: [nil, '', '   ', 'not-an-email', 'TEST2@TEST.COM'],
    password: [nil, '      ', '12345'],
    password_confirmation: [nil, '   ', 'different']
  }.each do |field, values|
    values.each do |value|
      test "profile rejects #{field} #{value.inspect} without changing saved credentials" do
        sign_in(@user)
        original_attributes = @user.reload.attributes
        attributes = signup_attributes.merge(email: 'changed@example.com', password: 'newpassword', password_confirmation: 'newpassword')
        attributes[field] = value
        attributes[:password_confirmation] = value if field == :password

        patch :update, params: { id: @user.id, user: attributes }

        assert_response :unprocessable_content
        assert_template 'edit'
        assert_select '.error_explanation[role=alert] li', text: /#{field.to_s.humanize}/
        assert_equal original_attributes, @user.reload.attributes
        assert @user.authenticate('password')
        assert_equal @user.id, session[:user_id]
      end
    end
  end

  test 'profile permits a password only update at the six character boundary' do
    sign_in(@user)
    email = @user.email

    patch :update, params: { id: @user.id, user: { password: '123456', password_confirmation: '123456' } }

    assert_redirected_to root_path
    assert_equal email, @user.reload.email
    assert @user.authenticate('123456')
  end

  private

  def signup_attributes
    { email: 'new@example.com', password: 'password', password_confirmation: 'password' }
  end

  def assert_signup_failure
    assert_response :unprocessable_content
    assert_template 'new'
    assert_nil session[:user_id]
    assert_select 'form[action=?] .error_explanation[role=alert] li', signup_path, minimum: 1
  end
end
