module Api
  class SessionsController < ApplicationController
    skip_forgery_protection

    def create
      session = Session.find_or_initialize_by(session_id: params[:session_id])
      session.assign_attributes(session_params)

      if params[:cost_usd].present?
        session.cost_usd = params[:cost_usd].to_f
        session.cost_estimated = false
      else
        session.cost_usd = session.computed_cost
        session.cost_estimated = true
      end

      if session.save
        render json: { status: "ok", id: session.id }, status: :ok
      else
        render json: { status: "error", errors: session.errors.full_messages }, status: :unprocessable_entity
      end
    end

    private

    def session_params
      params.permit(
        :session_id, :repository, :branch, :model,
        :input_tokens, :output_tokens, :cache_read_tokens, :cache_creation_tokens,
        :duration_seconds, :started_at, :billing_type
      )
    end
  end
end
