defmodule Skeleton.Elasticsearch.Config do
  @moduledoc """
  Leitura da configuração de um módulo cliente (`config :app, App.Elasticsearch, ...`).

  | Chave | Padrão | Descrição |
  |---|---|---|
  | `:url` | (obrigatória) | endereço do Elasticsearch |
  | `:repo` | `nil` | repositório Ecto usado no `sync` |
  | `:namespace` | `"app"` | primeira parte do nome dos índices |
  | `:prefix` | `nil` | parte antes do nome do índice |
  | `:suffix` | `nil` | última parte, por exemplo `:dev` ou `:test` |
  | `:refresh` | `nil` | se verdadeiro, faz *refresh* após cada operação |
  | `:start_query` | `%{}` | query base de todas as buscas montadas |
  | `:sort_param` | `"sort_by"` | nome (string) do parâmetro de ordenação |
  | `:aggs_param` | `"aggs_by"` | nome (string) do parâmetro de agregações |
  | `:last_synced_at_field` | `"last_synced_at"` | campo de controle do `sync` |
  | `:sync_modules` | `[]` | `{Módulo, :função, args}` usados pela task de sync |
  | `:sync_interval` | `300` | pausa entre lotes do `sync`, em ms |
  | `:sync_size` | `500` | registros por lote do `sync` |

  As chaves `:priv` e `:size` têm leitores neste módulo, mas nada na biblioteca as
  usa: as migrations são sempre lidas de `priv/elasticsearch`, e o tamanho da
  busca vem de `opts[:size]` ou de `:start_query`.

  Além disso, a aplicação precisa listar os módulos clientes em
  `config :app, elasticsearch_modules: [App.Elasticsearch]`.
  """

  # Cada função abaixo lê uma chave; os padrões estão na tabela do @moduledoc.
  def url(conf), do: config(conf, :url)
  def refresh(conf), do: config(conf, :refresh)
  def sort_param(conf), do: config(conf, :sort_param, "sort_by")
  def aggs_param(conf), do: config(conf, :aggs_param, "aggs_by")
  def namespace(conf), do: config(conf, :namespace, "app")
  def prefix(conf), do: config(conf, :prefix, nil)
  def suffix(conf), do: config(conf, :suffix, nil)
  def priv(conf), do: config(conf, :priv, "priv/elasticsearch")
  def repo(conf), do: config(conf, :repo, nil)
  def start_query(conf), do: config(conf, :start_query, %{})
  def size(conf), do: config(conf, :size, 10)
  def last_synced_at_field(conf), do: config(conf, :last_synced_at_field, "last_synced_at")
  def sync_modules(conf), do: config(conf, :sync_modules, [])
  def sync_interval(conf), do: config(conf, :sync_interval, 300)
  def sync_size(conf), do: config(conf, :sync_size, 500)

  @doc """
  Lê `key` da configuração `module` (uma keyword list). Valores `nil` ou `false`
  caem no `default`.
  """
  def config(module, key, default \\ nil) do
    module[key] || default
  end

  @doc "Retorna a configuração de `module` no ambiente de `otp_app`."
  @spec get_module_config(atom(), module()) :: term()
  def get_module_config(otp_app, module) do
    Application.get_env(otp_app, module)
  end

  @doc """
  Retorna a primeira aplicação carregada que define `:elasticsearch_modules`.
  É assim que as tasks e o `migrate`/`reset`/`sync` descobrem o que processar.
  Levanta `MatchError` se nenhuma definir.
  """
  @spec get_app_name() :: atom()
  def get_app_name() do
    {app, _, _} =
      Enum.find(Application.loaded_applications(), fn {app, _, _} ->
        Application.get_env(app, :elasticsearch_modules)
      end)

    app
  end
end
