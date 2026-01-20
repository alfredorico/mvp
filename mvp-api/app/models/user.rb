class User < ApplicationRecord
  has_secure_password

  has_many :refresh_tokens, dependent: :destroy

  validates :email, presence: true,
                    uniqueness: { case_sensitive: false },
                    format: { with: URI::MailTo::EMAIL_REGEXP }
  validates :name, presence: true
  validates :password, length: { minimum: 8 }, if: -> { new_record? || password.present? }

  normalizes :email, with: ->(email) { email.strip.downcase }

  def revoke_all_sessions!
    # Revoke all refresh tokens
    refresh_tokens.active.update_all(revoked: true)

    # Note: We can't revoke ALL access tokens because we only track revoked JTIs
    # Access tokens will naturally expire within 15 minutes
    # For immediate revocation of all tokens, consider token versioning
  end
end
