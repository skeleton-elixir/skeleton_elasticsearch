defmodule Skeleton.Elasticsearch.Config do
  @moduledoc """
  Reads the configuration of a client module (`config :app, App.Elasticsearch, ...`).

  | Key | Default | Description |
  |---|---|---|
  | `:url` | (required) | Elasticsearch address |
  | `:repo` | `nil` | Ecto repository used by `sync` |
  | `:namespace` | `"app"` | first part of the index names |
  | `:prefix` | `nil` | part before the index name |
  | `:suffix` | `nil` | last part, for example `:dev` or `:test` |
  | `:refresh` | `nil` | if truthy, refreshes after each operation |
  | `:start_query` | `%{}` | base query of every built search |
  | `:sort_param` | `"sort_by"` | name (string) of the sorting parameter |
  | `:aggs_param` | `"aggs_by"` | name (string) of the aggregations parameter |
  | `:last_synced_at_field` | `"last_synced_at"` | `sync` control field |
  | `:sync_modules` | `[]` | `{Module, :function, args}` used by the sync task |
  | `:sync_interval` | `300` | pause between `sync` batches, in ms |
  | `:sync_size` | `500` | records per `sync` batch |

  The `:priv` and `:size` keys have readers in this module, but nothing in the
  library uses them: migrations are always read from `priv/elasticsearch`, and the
  search size comes from `opts[:size]` or from `:start_query`.

  In addition, the application must list the client modules in
  `config :app, elasticsearch_modules: [App.Elasticsearch]`.
  """

  # Each function below reads one key; the defaults are in the @moduledoc table.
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
  Reads `key` from the `module` configuration (a keyword list). `nil` or `false`
  values fall back to `default`.
  """
  def config(module, key, default \\ nil) do
    module[key] || default
  end

  @doc "Returns the configuration of `module` in the `otp_app` environment."
  @spec get_module_config(atom(), module()) :: term()
  def get_module_config(otp_app, module) do
    Application.get_env(otp_app, module)
  end

  @doc """
  Returns the first loaded application that defines `:elasticsearch_modules`.
  This is how the tasks and `migrate`/`reset`/`sync` find out what to process.
  Raises `MatchError` if none defines it.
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
