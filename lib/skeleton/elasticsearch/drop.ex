defmodule Skeleton.Elasticsearch.Drop do
  @moduledoc """
  Deletes the indices of all modules in `:elasticsearch_modules`.
  It is the implementation of `mix skeleton.elasticsearch.drop`. **Destructive.**
  """

  alias Skeleton.Elasticsearch.Config

  @doc """
  Calls `drop_index("*")` on each client module, which reaches the indices of the
  configured namespace (and suffix). The options are ignored.
  """
  @spec run(keyword()) :: :ok
  def run(_opts) do
    Config.get_app_name()
    |> Application.get_env(:elasticsearch_modules)
    |> Enum.each(&do_drop/1)
  end

  defp do_drop(module) do
    module.drop_index("*")
  end
end
