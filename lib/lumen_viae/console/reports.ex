defmodule LumenViae.Console.Reports do
  @moduledoc """
  The dashboard's figures, as tools for an admin's Claude. No table; see
  `LumenViae.Console`.
  """
  use Ash.Resource, domain: LumenViae.Console, authorizers: [Ash.Policy.Authorizer]

  alias LumenViae.Console.Attention
  alias LumenViae.Rosary

  actions do
    action :needs_attention, {:array, :map} do
      description "What is missing or broken, the worst first."
      run fn _input, %{actor: admin} -> {:ok, Attention.all(actor: admin)} end
    end

    action :completions_summary, :map do
      description "How many Rosaries were prayed to the end, when, where and with which sets."

      argument :days, :integer do
        default 30
        constraints min: 1, max: 366

        description "How many days back the breakdowns reach, today included. The headline figures are always 7 and 30 days."
      end

      run &__MODULE__.summarize_completions/2
    end
  end

  policies do
    bypass LumenViae.Accounts.Checks.ActorIsAdmin do
      authorize_if always()
    end

    policy always() do
      forbid_if always()
    end
  end

  @doc false
  def summarize_completions(%{arguments: %{days: days}}, %{actor: admin}) do
    opts = [actor: admin]
    places = Rosary.completion_locations(days, opts)

    {:ok,
     %{
       time_zone: Rosary.reporting_time_zone(),
       headline: Rosary.completion_summary(opts),
       days: days,
       by_day: Rosary.completions_by_day(days, opts),
       by_set: Rosary.get_completions_by_set([days: days, limit: 25] ++ opts),
       places: places
     }}
  end
end
