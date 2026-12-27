defmodule Skeleton.Elasticsearch.Reset do
  @moduledoc """
  Apaga os índices e reaplica as migrations.
  É a implementação de `mix skeleton.elasticsearch.reset`. **Destrutivo.**
  """

  alias Skeleton.Elasticsearch.Config

  @doc """
  Para cada módulo cliente: apaga os índices, força um *refresh* e executa
  `Skeleton.Elasticsearch.Migrate.run/1` com `opts` (que processa todos os
  módulos).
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
