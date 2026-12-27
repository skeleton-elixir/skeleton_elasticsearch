defmodule Skeleton.Elasticsearch.Drop do
  @moduledoc """
  Apaga os índices de todos os módulos em `:elasticsearch_modules`.
  É a implementação de `mix skeleton.elasticsearch.drop`. **Destrutivo.**
  """

  alias Skeleton.Elasticsearch.Config

  @doc """
  Chama `drop_index("*")` em cada módulo cliente, o que alcança os índices do
  namespace (e suffix) configurado. As opções são ignoradas.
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
