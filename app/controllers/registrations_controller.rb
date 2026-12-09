class RegistrationsController < ApplicationController
  layout "launch"
  skip_policy_acceptance

  allow_unauthenticated_access only: [:new, :create, :check_email]
  skip_onboarding_requirement
  before_action :redirect_if_authenticated, only: [:new, :create]

  def new
    @user = User.new
    @invite_token = params[:invite_token]
    @error_type = params[:error]
    flash.now[:alert] ||= NativeSignInErrors.alert_for(params[:native_error])
  end

  def create
    email = user_params[:email].to_s.downcase
    name = user_params[:name].presence || email.split("@").first

    unless params[:terms_accepted] == "1"
      @user = User.new(user_params)
      @error_type = :terms_not_accepted
      render :new, status: :unprocessable_content
      return
    end

    # The checkbox is valid only for the version the person was shown. A stale
    # form (policy changed while it was open) must be reviewed again.
    unless params[:policy_version].to_s == Legal::Versions.current
      @user = User.new(user_params)
      @error_type = :policy_changed
      render :new, status: :unprocessable_content
      return
    end

    if User.exists?(email: email)
      @error_type = :already_registered
      @user = User.new(user_params)
      render :new, status: :unprocessable_content
    else
      @user = User.new(user_params.merge(email: email, name: name, language: I18n.locale.to_s))
      @user.skip_confirmation! if native_app?

      if save_with_acceptance(@user)
        if native_app?
          login(@user)
          redirect_to after_sign_in_path
        else
          redirect_to check_email_registration_path
        end
      else
        # A failed save with no field error (for example, the acceptance record)
        # must still tell the person what happened.
        @error_type = :save_failed if @user.errors.empty?
        render :new, status: :unprocessable_content
      end
    end
  end

  def check_email
  end

  private

  # Account creation and the acceptance record succeed or fail together.
  def save_with_acceptance(user)
    User.transaction do
      raise ActiveRecord::Rollback unless user.save

      result = PolicyAcceptanceRecorder.call(
        user: user,
        language: I18n.locale.to_s,
        source: "email_registration",
        policy_version: params[:policy_version]
      )
      raise ActiveRecord::Rollback unless result.success?

      true
    end || false
  end

  def user_params
    params.expect(user: [:email, :password, :password_confirmation, :name])
  rescue ActionController::ParameterMissing
    params.permit(:email, :password, :password_confirmation, :name)
  end
end
