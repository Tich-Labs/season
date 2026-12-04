# frozen_string_literal: true

# A short-lived, single-use ticket that carries a signed-in browser session to the
# native WebView. See NativeLoginTicketService. The ticket itself is never stored.
class NativeLoginTicket < ApplicationRecord
  belongs_to :user

  validates :token_digest, :code_challenge, :expires_at, presence: true

  def expired?(now = Time.current)
    expires_at <= now
  end

  def used?
    used_at.present?
  end
end
