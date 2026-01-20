module Api
  module V1
    class AuthController < BaseController
      skip_before_action :authenticate_user!, only: [ :signup, :login, :refresh, :logout ]

      def signup
        result = AuthenticationService.signup(
          email: signup_params[:email],
          password: signup_params[:password],
          password_confirmation: signup_params[:password_confirmation],
          name: signup_params[:name],
          request: request
        )

        if result.success?
          set_refresh_token_cookie(result.refresh_token, result.refresh_token_record.expires_at)

          render json: {
            user: user_json(result.user),
            access_token: result.access_token,
            expires_in: access_token_expiry_seconds
          }, status: :created
        else
          render json: { error: result.error }, status: :unprocessable_entity
        end
      end

      def login
        result = AuthenticationService.login(
          email: login_params[:email],
          password: login_params[:password],
          request: request
        )

        if result.success?
          set_refresh_token_cookie(result.refresh_token, result.refresh_token_record.expires_at)

          render json: {
            user: user_json(result.user),
            access_token: result.access_token,
            expires_in: access_token_expiry_seconds
          }, status: :ok
        else
          render json: { error: result.error }, status: :unauthorized
        end
      end

      def refresh
        raw_refresh_token = cookies.signed[:refresh_token]

        if raw_refresh_token.blank?
          render json: { error: "Refresh token not found" }, status: :unauthorized
          return
        end

        result = AuthenticationService.refresh(
          raw_refresh_token: raw_refresh_token,
          request: request
        )

        if result.success?
          set_refresh_token_cookie(result.refresh_token, result.refresh_token_record.expires_at)

          render json: {
            access_token: result.access_token,
            expires_in: access_token_expiry_seconds
          }, status: :ok
        else
          clear_refresh_token_cookie
          render json: { error: result.error }, status: :unauthorized
        end
      end

      def logout
        # Revoke the current access token's JTI
        revoke_current_access_token

        # Revoke the refresh token (existing behavior)
        raw_refresh_token = cookies.signed[:refresh_token]
        AuthenticationService.logout(raw_refresh_token: raw_refresh_token)
        clear_refresh_token_cookie

        render json: { message: "Logged out successfully" }, status: :ok
      end

      private

      def signup_params
        params.require(:user).permit(:email, :password, :password_confirmation, :name)
      end

      def login_params
        params.require(:user).permit(:email, :password)
      end

      def user_json(user)
        {
          id: user.id,
          email: user.email,
          name: user.name,
          created_at: user.created_at
        }
      end

      def set_refresh_token_cookie(token, expires_at)
        cookies.signed[:refresh_token] = {
          value: token,
          expires: expires_at,
          httponly: true,
          secure: Rails.env.production?,
          same_site: :lax,
          path: "/api/v1/auth"
        }
      end

      def clear_refresh_token_cookie
        cookies.delete(:refresh_token, path: "/api/v1/auth")
      end

      def access_token_expiry_seconds
        ENV.fetch("ACCESS_TOKEN_EXPIRY_MINUTES", 15).to_i * 60
      end

      def revoke_current_access_token
        token = extract_token_from_header
        return if token.blank?

        begin
          payload = JwtService.decode(token)
          RevokedToken.revoke!(
            jti: payload[:jti],
            expires_at: Time.at(payload[:exp]),
            revoked_by: "logout"
          )
        rescue JwtService::DecodeError
          # Token is invalid/expired, nothing to revoke
          Rails.logger.info("Could not revoke access token during logout: invalid token")
        end
      end

      def extract_token_from_header
        auth_header = request.headers["Authorization"]
        return nil if auth_header.blank?

        auth_header.split(" ").last
      end
    end
  end
end
