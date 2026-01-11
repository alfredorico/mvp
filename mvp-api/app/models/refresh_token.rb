class RefreshToken < ApplicationRecord
  belongs_to :user

  validates :token_digest, presence: true, uniqueness: true
  validates :expires_at, presence: true

  scope :active, -> { where(revoked: false).where("expires_at > ?", Time.current) }
  scope :expired, -> { where("expires_at <= ?", Time.current) }
  scope :revoked, -> { where(revoked: true) }

  class << self
    def generate_for(user, request:)
      raw_token = SecureRandom.urlsafe_base64(32)

      refresh_token = create!(
        user: user,
        token_digest: Digest::SHA256.hexdigest(raw_token),
        device_name: parse_device_name(request.user_agent),
        device_type: parse_device_type(request.user_agent),
        ip_address: request.remote_ip,
        user_agent: request.user_agent&.truncate(500),
        expires_at: refresh_token_expiration,
        last_used_at: Time.current
      )

      [ refresh_token, raw_token ]
    end

    def find_by_raw_token(raw_token)
      return nil if raw_token.blank?

      token_digest = Digest::SHA256.hexdigest(raw_token)
      active.find_by(token_digest: token_digest)
    end

    private

    def refresh_token_expiration
      days = ENV.fetch("REFRESH_TOKEN_EXPIRY_DAYS", 7).to_i
      days.days.from_now
    end

    def parse_device_name(user_agent)
      return "Unknown Device" if user_agent.blank?

      browser = user_agent[/\A[^\/]+/] || "Unknown"
      os = case user_agent
      when /Windows/ then "Windows"
      when /Mac OS X/ then "macOS"
      when /Linux/ then "Linux"
      when /iPhone|iPad/ then "iOS"
      when /Android/ then "Android"
      else "Unknown OS"
      end

      "#{browser} on #{os}"
    end

    def parse_device_type(user_agent)
      return "unknown" if user_agent.blank?

      case user_agent
      when /Mobile|iPhone|Android.*Mobile/i then "mobile"
      when /iPad|Tablet|Android(?!.*Mobile)/i then "tablet"
      else "computer"
      end
    end
  end

  def expired?
    expires_at <= Time.current
  end

  def revoke!
    update!(revoked: true)
  end

  def touch_last_used!
    update!(last_used_at: Time.current)
  end
end
