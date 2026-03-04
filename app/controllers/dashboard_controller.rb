class DashboardController < ApplicationController
  def index
    @from = params[:from].present? ? Date.parse(params[:from]) : 30.days.ago.to_date
    @to = params[:to].present? ? Date.parse(params[:to]) : Date.today
    @repository = params[:repository]
    @billing_type = params[:billing_type]
    @repositories = Session.distinct.pluck(:repository).sort

    sessions = Session
      .by_repository(@repository)
      .by_billing_type(@billing_type)
      .by_date_range(@from, @to)
      .order(started_at: :desc).to_a

    @total_cost = sessions.sum { |s| s.cost_usd || s.computed_cost }
    @has_estimates = sessions.any?(&:cost_estimated?)
    @total_sessions = sessions.size
    @daily_summary = daily_summary(sessions)
    @repository_summary = repository_summary(sessions)
    @recent_sessions = sessions.first(20)
  end

  def repository
    @repository = params[:repository]
    @from = params[:from].present? ? Date.parse(params[:from]) : 30.days.ago.to_date
    @to = params[:to].present? ? Date.parse(params[:to]) : Date.today
    @billing_type = params[:billing_type]

    sessions = Session
      .by_repository(@repository)
      .by_billing_type(@billing_type)
      .by_date_range(@from, @to)
      .order(started_at: :desc).to_a

    @total_cost = sessions.sum { |s| s.cost_usd || s.computed_cost }
    @has_estimates = sessions.any?(&:cost_estimated?)
    @total_sessions = sessions.size
    @daily_summary = daily_summary(sessions)
    @sessions = sessions
  end

  private

  def daily_summary(sessions)
    sessions
      .group_by { |s| s.started_at&.to_date }
      .transform_values { |s| s.sum(&:computed_cost) }
      .sort_by { |date, _| date || Date.new(2000) }
      .reverse
  end

  def repository_summary(sessions)
    sessions
      .group_by(&:repository)
      .transform_values { |s| { count: s.size, cost: s.sum(&:computed_cost) } }
      .sort_by { |_, v| -v[:cost] }
  end
end
