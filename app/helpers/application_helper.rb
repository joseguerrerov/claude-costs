module ApplicationHelper
  def format_cost(amount, estimated: false)
    cost = "$#{'%.2f' % amount}"
    estimated ? "~#{cost}" : cost
  end

  def format_tokens(count)
    return "0" if count.nil? || count.zero?

    if count >= 1_000_000
      "#{'%.1f' % (count / 1_000_000.0)}M"
    elsif count >= 1_000
      "#{'%.1f' % (count / 1_000.0)}K"
    else
      count.to_s
    end
  end
end
