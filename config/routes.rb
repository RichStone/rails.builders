Rails.application.routes.draw do
  constraints(host: "www.rails.builders") do
    apex_redirect = redirect(status: 308) do |_params, request|
      URI.parse("https://rails.builders#{request.fullpath}").to_s
    rescue URI::InvalidURIError
      raise ActionController::BadRequest, "Invalid redirect URL", cause: nil
    end
    match "(*path)", to: apex_redirect, via: :all
  end

  get "up" => "rails/health#show", as: :rails_health_check
  post "webhooks/resend", to: "resend_webhooks#create"
  mount LetterOpenerWeb::Engine, at: "/letter_opener" if Rails.env.development?

  root "home#index"
  get "cohort-stats.json", to: "home#cohort_stats", defaults: { format: :json }, format: false
  get "join", to: "sessions#new", defaults: { joining: true }
  post "join", to: "sessions#create", defaults: { joining: true }
  get "sign-in", to: "sessions#new"
  post "sign-in", to: "sessions#create"
  get "check-email", to: "sessions#check_email"
  get "verify", to: "sessions#verification", as: :verify_email
  post "verify", to: "sessions#verify"
  delete "sign-out", to: "sessions#destroy"
  delete "sign-out-all", to: "sessions#destroy_all"
  resource :reauthentication, only: %i[show create edit update]

  resource :dashboard, only: :show, controller: :dashboard
  resource :attendance, only: :show, controller: :attendance
  resources :builder_progress_entries, path: "builders/progress", only: :index
  resources :builders, only: %i[index show] do
    post :promote, on: :member
  end
  resources :builder_sessions, path: "sessions", only: %i[index show] do
    post :sync_calendar, on: :collection
    resource :transcript, only: %i[create update destroy], controller: "builder_session_transcripts"
    resource :chat_log, only: %i[create update], controller: "builder_session_chat_logs"
    resource :progress, only: :update, controller: "builder_progress_entries"
    resources :awards, only: %i[create update destroy], controller: "builder_awards" do
      patch :reveal, on: :collection
    end
    member do
      get :join
      post :sync_notes
      post :start
      post :cancel
      post :cancel_start
      post :pause
      post :resume
      post :advance
      post :next_speaker
      post :push_speaker_back
      post :queue_speaker
      post :finish
      patch :attendance
      patch :facilitator
      patch :speaker_order
      patch :timing
      patch :heartbeat
    end
  end
  resource :profile, only: %i[edit update destroy]
  resource :notification_preferences, path: "notifications", only: %i[show update]
  resources :products, only: %i[create update destroy] do
    patch :focus, on: :member
    patch :stage, on: :member
  end
  post "offer/decline", to: "enrollments#decline", as: :decline_offer
  patch "membership", to: "enrollments#membership", as: :membership
  post "seat/withdraw", to: "enrollments#withdraw", as: :withdraw_seat
  patch "waitlist", to: "enrollments#waitlist", as: :waitlist
  get "newsletter/confirm", to: "newsletter_subscriptions#show", as: :confirm_newsletter
  post "newsletter/confirm", to: "newsletter_subscriptions#create"
  get "privacy", to: "home#privacy"
  get "terms", to: "home#terms"

  namespace :admin do
    root "dashboard#index"
    resource :calendar_connection, only: %i[show create update destroy] do
      get :callback
      post :sync
      post :authorize_notes
      get :authorize_notes
    end
    resources :users, only: %i[edit update destroy] do
      post :retry_newsletter, on: :member
      post :remove, on: :member
      post :reinstate, on: :member
      post :grant_administrator, on: :member
      post :revoke_administrator, on: :member
      resources :products, only: %i[create update destroy]
    end
    resources :programs, only: :update do
      post :promote, on: :member
      post :expire_offers, on: :member
    end
  end

  namespace :facilitator do
    resources :profile_reviews, only: %i[index update]
  end
end
