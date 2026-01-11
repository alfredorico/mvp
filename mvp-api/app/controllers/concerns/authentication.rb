module Authentication
  extend ActiveSupport::Concern

  included do
    before_action :authenticate_user!
  end

  private

  def authenticate_user!
    token = extract_token_from_header

    if token.blank?
      render json: { error: "Missing authorization token" }, status: :unauthorized
      return
    end

    begin
      payload = JwtService.decode(token)
      @current_user = User.find(payload[:sub])
    rescue JwtService::ExpiredError
      render json: { error: "Token has expired" }, status: :unauthorized
    rescue JwtService::InvalidError => e
      render json: { error: e.message }, status: :unauthorized
    rescue ActiveRecord::RecordNotFound
      render json: { error: "User not found" }, status: :unauthorized
    end
  end

  def current_user
    @current_user
  end

  def extract_token_from_header
    auth_header = request.headers["Authorization"]
    return nil if auth_header.blank?

    auth_header.split(" ").last
  end
end
