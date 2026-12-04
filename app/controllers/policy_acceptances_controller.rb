# Shown to any signed-in user who has not accepted the current Terms and
# Privacy Notice (see Authentication#require_policy_acceptance). The page itself
# is exempt from the gate, which prevents a redirect loop.
class PolicyAcceptancesController < ApplicationController
  layout "launch"

  skip_onboarding_requirement
  skip_policy_acceptance

  def new
    return redirect_to(after_sign_in_path) if current_user.policy_accepted?

    @policy_version = Legal::Versions.current
  end

  def create
    @policy_version = Legal::Versions.current

    unless params[:terms_accepted] == "1"
      @error_type = :not_accepted
      render :new, status: :unprocessable_content
      return
    end

    result = PolicyAcceptanceRecorder.call(
      user: current_user,
      language: I18n.locale.to_s,
      source: "policy_gate",
      policy_version: params[:policy_version]
    )

    if result.success?
      redirect_to after_sign_in_path
    else
      @error_type = result.error
      render :new, status: :unprocessable_content
    end
  end
end
