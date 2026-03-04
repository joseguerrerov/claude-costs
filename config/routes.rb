Rails.application.routes.draw do
  get "up" => "rails/health#show", as: :rails_health_check

  root "dashboard#index"

  get "dashboard", to: "dashboard#index"
  get "dashboard/repository/:repository", to: "dashboard#repository", as: :dashboard_repository, constraints: { repository: /.+/ }

  resources :sessions, only: [:index, :show]

  namespace :api do
    resources :sessions, only: [:create]
  end
end
