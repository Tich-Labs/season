require "test_helper"

# M1 — Sign Up
class RegistrationsControllerTest < ActionDispatch::IntegrationTest
  test "GET /registration/new renders sign-up form" do
    get new_registration_path
    assert_response :success
  end

  test "POST /registration with valid params signs in and redirects" do
    post registration_path, params: {
      email: "newuser@example.com",
      password: "securepassword1",
      password_confirmation: "securepassword1",
      terms_accepted: "1",
      policy_version: Legal::Versions.current
    }
    assert_response :redirect
  end

  test "POST /registration creates a User record" do
    assert_difference("User.count", 1) do
      post registration_path, params: {
        email: "newuser2@example.com",
        password: "securepassword1",
        password_confirmation: "securepassword1",
        terms_accepted: "1",
        policy_version: Legal::Versions.current
      }
    end
  end

  test "POST /registration with duplicate email renders 422" do
    post registration_path, params: {
      email: users(:alice).email,
      password: "securepassword1",
      password_confirmation: "securepassword1"
    }
    assert_response :unprocessable_entity
  end

  test "POST /registration with blank email renders 422" do
    post registration_path, params: {email: "", password: "securepassword1"}
    assert_response :unprocessable_entity
  end

  test "a duplicate email explains that it is registered and links to sign in" do
    post registration_path, params: {
      email: users(:alice).email,
      password: "securepassword1",
      password_confirmation: "securepassword1",
      terms_accepted: "1",
      policy_version: Legal::Versions.current
    }
    assert_response :unprocessable_entity
    doc = Nokogiri::HTML(response.body)
    assert_includes doc.at_css("#reg-error").text, I18n.t("registrations.new.errors.already_registered")
    assert doc.at_css("#reg-error a[href='#{new_session_path}']"), "expected a sign-in link"
  end

  test "every field problem is listed, not only the first" do
    post registration_path, params: {
      email: "",
      password: "short",
      password_confirmation: "short",
      terms_accepted: "1",
      policy_version: Legal::Versions.current
    }
    assert_response :unprocessable_entity
    items = Nokogiri::HTML(response.body).css("#reg-error li").map { |li| li.text.strip }
    assert_operator items.size, :>=, 2, "expected one message per problem, got #{items.inspect}"
  end

  test "a failed save with no field error still tells the user what happened" do
    failed = Struct.new(:success?, :error).new(false, :save_failed)
    original = PolicyAcceptanceRecorder.method(:call)
    PolicyAcceptanceRecorder.define_singleton_method(:call) { |**| failed }
    begin
      assert_no_difference -> { User.count } do
        post registration_path, params: {
          email: "newperson@example.com",
          password: "securepassword1",
          password_confirmation: "securepassword1",
          terms_accepted: "1",
          policy_version: Legal::Versions.current
        }
      end
    ensure
      PolicyAcceptanceRecorder.define_singleton_method(:call, original)
    end
    assert_response :unprocessable_entity
    assert_includes Nokogiri::HTML(response.body).at_css("#reg-error").text, I18n.t("registrations.new.errors.save_failed")
  end

  test "GET /registration/new redirects to calendar when already signed in" do
    sign_in_as(users(:alice))
    get new_registration_path
    assert_response :redirect
  end
end
