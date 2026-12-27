defmodule Skeleton.Elasticsearch.Reset do
  @moduledoc """
  Deletes the indices and reapplies the migrations.
  It is the implementation of `mix skeleton.elasticsearch.reset`. **Destructive.**
  """

  alias Skeleton.Elasticsearch.Config

  @doc """
  For each client module: deletes the indices, forces a refresh and runs
  `Skeleton.Elasticsearch.Migrate.run/1` with `opts` (which processes all
  modules).
  """
  @spec run(keyword()) :: :ok
  def run(opts) do
    Config.get_app_name()
    |> Application.get_env(:elasticsearch_modules)
    |> Enum.each(&do_reset(&1, opts))
  end

  defp do_reset(module, opts) do
    module.drop_index("*")
    module.refresh("*", force: true)

    Skeleton.Elasticsearch.Migrate.run(opts)
  end
end
