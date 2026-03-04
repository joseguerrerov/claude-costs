class Session < ApplicationRecord
  validates :session_id, presence: true, uniqueness: true
  validates :repository, presence: true

  BILLING_TYPES = %w[vertex bedrock claude unknown].freeze

  scope :by_repository, ->(repo) { where(repository: repo) if repo.present? }
  scope :by_billing_type, ->(type) { where(billing_type: type) if type.present? }
  scope :by_date_range, ->(from, to) {
    scope = all
    scope = scope.where("started_at >= ?", from.beginning_of_day) if from.present?
    scope = scope.where("started_at <= ?", to.end_of_day) if to.present?
    scope
  }

  PRICING = {
    "claude-opus-4-6" => { input: 15.0, output: 75.0, cache_read: 1.5, cache_creation: 18.75 },
    "claude-sonnet-4-5-20250929" => { input: 3.0, output: 15.0, cache_read: 0.3, cache_creation: 3.75 },
    "claude-sonnet-4-6" => { input: 3.0, output: 15.0, cache_read: 0.3, cache_creation: 3.75 },
    "claude-haiku-4-5-20251001" => { input: 0.80, output: 4.0, cache_read: 0.08, cache_creation: 1.0 },
  }.freeze

  def computed_cost
    prices = PRICING[model] || PRICING["claude-sonnet-4-6"]
    (
      (input_tokens.to_i * prices[:input] / 1_000_000.0) +
      (output_tokens.to_i * prices[:output] / 1_000_000.0) +
      (cache_read_tokens.to_i * prices[:cache_read] / 1_000_000.0) +
      (cache_creation_tokens.to_i * prices[:cache_creation] / 1_000_000.0)
    ).round(6)
  end

  def duration_display
    return "—" unless duration_seconds&.positive?

    hours = duration_seconds / 3600
    minutes = (duration_seconds % 3600) / 60
    if hours > 0
      "#{hours}h #{minutes}m"
    else
      "#{minutes}m"
    end
  end

  def short_repository
    repository.split("/").last(2).join("/")
  end

end
