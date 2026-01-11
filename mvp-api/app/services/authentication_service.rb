class AuthenticationService
  Result = Struct.new(:success?, :user, :access_token, :refresh_token, :refresh_token_record, :error, keyword_init: true)

  class << self
    def signup(email:, password:, password_confirmation:, name:, request:)
      user = User.new(
        email: email,
        password: password,
        password_confirmation: password_confirmation,
        name: name
      )

      if user.save
        refresh_token_record, raw_refresh_token = RefreshToken.generate_for(user, request: request)
        access_token = JwtService.access_token_for(user)

        Result.new(
          success?: true,
          user: user,
          access_token: access_token,
          refresh_token: raw_refresh_token,
          refresh_token_record: refresh_token_record
        )
      else
        Result.new(success?: false, error: user.errors.full_messages.join(", "))
      end
    end

    def login(email:, password:, request:)
      user = User.find_by(email: email&.strip&.downcase)

      if user&.authenticate(password)
        refresh_token_record, raw_refresh_token = RefreshToken.generate_for(user, request: request)
        access_token = JwtService.access_token_for(user)

        Result.new(
          success?: true,
          user: user,
          access_token: access_token,
          refresh_token: raw_refresh_token,
          refresh_token_record: refresh_token_record
        )
      else
        Result.new(success?: false, error: "Invalid email or password")
      end
    end

    def refresh(raw_refresh_token:, request:)
      refresh_token_record = RefreshToken.find_by_raw_token(raw_refresh_token)

      if refresh_token_record.nil?
        return Result.new(success?: false, error: "Invalid refresh token")
      end

      user = refresh_token_record.user

      # Token rotation: revoke old token, issue new one
      refresh_token_record.revoke!
      new_refresh_record, new_raw_refresh_token = RefreshToken.generate_for(user, request: request)
      access_token = JwtService.access_token_for(user)

      Result.new(
        success?: true,
        user: user,
        access_token: access_token,
        refresh_token: new_raw_refresh_token,
        refresh_token_record: new_refresh_record
      )
    end

    def logout(raw_refresh_token:)
      refresh_token_record = RefreshToken.find_by_raw_token(raw_refresh_token)
      refresh_token_record&.revoke!

      Result.new(success?: true)
    end
  end
end
