class RevokedToken < ApplicationRecord
  validates :jti, presence: true, uniqueness: true
  validates :expires_at, presence: true

  scope :expired, -> { where("expires_at < ?", Time.current) }
  scope :active, -> { where("expires_at >= ?", Time.current) }

  # Check if a JTI is revoked (for verify_jti callback)
  def self.revoked?(jti)
    exists?(jti: jti)
  end

  # Add a JTI to the revocation list
  def self.revoke!(jti:, expires_at:, revoked_by: "logout")
    create!(
      jti: jti,
      expires_at: expires_at,
      revoked_by: revoked_by
    )
  rescue ActiveRecord::RecordNotUnique
    # JTI already revoked, ignore
    true
  end
end
