class JwtService
  class DecodeError < StandardError; end
  class ExpiredError < DecodeError; end
  class InvalidError < DecodeError; end

  class << self
    def encode(payload, expiration: access_token_expiration)
      payload = payload.dup
      payload[:exp] = expiration.to_i
      payload[:iat] = Time.current.to_i
      payload[:jti] = SecureRandom.uuid

      JWT.encode(payload, secret_key, "HS256")
    end

    def decode(token)
      decoded = JWT.decode(token, secret_key, true, {
        algorithm: "HS256",
        verify_expiration: true,
        verify_iat: true,
        verify_jti: ->(jti, payload) {
          # Return true if JTI is valid (not revoked)
          # Return false if JTI is revoked
          !RevokedToken.revoked?(jti)
        }
      })

      HashWithIndifferentAccess.new(decoded.first)
    rescue JWT::ExpiredSignature
      raise ExpiredError, "Token has expired"
    rescue JWT::InvalidJtiError
      raise InvalidError, "Token has been revoked"
    rescue JWT::DecodeError => e
      raise InvalidError, "Invalid token: #{e.message}"
    end

    def access_token_for(user)
      payload = {
        sub: user.id,
        email: user.email,
        type: "access"
      }

      encode(payload)
    end

    private

    def secret_key
      Rails.application.credentials.dig(:jwt, :secret_key) ||
        raise("Missing JWT secret_key in credentials")
    end

    def access_token_expiration
      minutes = ENV.fetch("ACCESS_TOKEN_EXPIRY_MINUTES", 15).to_i
      minutes.minutes.from_now
    end
  end
end
