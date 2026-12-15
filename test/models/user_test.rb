# frozen_string_literal: true

require 'test_helper'

class UserTest < ActiveSupport::TestCase
  def setup
    @user = User.new(email: 'new@example.com', password: 'password', password_confirmation: 'password')
  end

  test 'the truth' do
    assert true
  end

  test 'accepts common email formats and normalizes them' do
    %w[user@example.com USER@EXAMPLE.COM first.last+tag@sub.example.co.uk user_name@example.org].each do |email|
      @user.email = " #{email} "

      assert_predicate @user, :valid?, email
      assert_equal email.downcase, @user.email
    end
  end

  [nil, '', '   ', 'not-an-email', 'user@', '@example.com', 'user name@example.com', 'user@@example.com'].each do |email|
    test "rejects email #{email.inspect}" do
      @user.email = email

      assert_not @user.valid?
      assert @user.errors.of_kind?(:email, email.blank? ? :blank : :invalid)
    end
  end

  test 'rejects duplicate email regardless of case or surrounding whitespace' do
    @user.email = " #{users(:one).email.upcase} "

    assert_not @user.valid?
    assert @user.errors.of_kind?(:email, :taken)
  end

  test 'requires a password on creation' do
    @user = User.new(email: 'new@example.com')

    assert_not @user.valid?
    assert @user.errors.of_kind?(:password, :blank)
  end

  [nil, '', '      ', '12345'].each do |password|
    test "rejects new password #{password.inspect}" do
      @user = User.new(email: 'new@example.com', password: password, password_confirmation: password)
      assert_not @user.valid?
      assert_includes @user.errors.attribute_names, :password
    end
  end

  test 'accepts the six character password boundary' do
    @user.password = '123456'
    @user.password_confirmation = '123456'

    assert_predicate @user, :valid?
    assert @user.authenticate('123456')
  end

  [nil, '', '   ', 'different'].each do |confirmation|
    test "rejects password confirmation #{confirmation.inspect}" do
      @user.password_confirmation = confirmation

      assert_not @user.valid?
      assert_includes @user.errors.attribute_names, :password_confirmation
    end
  end

  test 'requires confirmation when a password is changed' do
    user = users(:one)
    user.password = 'newpassword'

    assert_not user.valid?
    assert user.errors.of_kind?(:password_confirmation, :blank)
  end

  test 'permits an email change without changing the existing password' do
    user = users(:one)
    user.update!(password: 'password', password_confirmation: 'password')
    digest = user.password_digest
    user = User.find(user.id)

    user.update!(email: 'changed@example.com', password: '', password_confirmation: '')

    assert_equal digest, user.reload.password_digest
    assert user.authenticate('password')
  end
end
