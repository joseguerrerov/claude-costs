class SessionsController < ApplicationController
  def index
    @sessions = Session.order(started_at: :desc).limit(100)
  end
end
