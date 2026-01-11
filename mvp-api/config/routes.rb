Rails.application.routes.draw do
  namespace :api do
    namespace :v1 do
      scope :auth, controller: :auth do
        post "signup"
        post "login"
        post "refresh"
        delete "logout"
      end

      resource :me, only: [ :show ], controller: "me"
    end
  end

  # Reveal health status on /up that returns 200 if the app boots with no exceptions, otherwise 500.
  # Can be used by load balancers and uptime monitors to verify that the app is live.
  get "up" => "rails/health#show", as: :rails_health_check
end
