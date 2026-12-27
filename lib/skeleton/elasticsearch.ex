defmodule Skeleton.Elasticsearch do
  @moduledoc ~S"""
  A thin layer over [Elastix](https://hexdocs.pm/elastix) for indices,
  documents, synchronization from Ecto, searches and migrations on
  Elasticsearch (7, 8 and 9).

  ## Usage

  Create a "client" module in your application:

      defmodule App.Elasticsearch do
        use Skeleton.Elasticsearch, otp_app: :app

        # Optional: tenants that receive the `prefix_migrations` migrations.
        def prefixes, do: ["tenant1"]
      end

  and configure it:

      config :app, elasticsearch_modules: [App.Elasticsearch]

      config :app, App.Elasticsearch,
        url: "http://localhost:9200",
        repo: App.Repo,
        namespace: :app

  The accepted options are in `Skeleton.Elasticsearch.Config`.

  ## Generated functions

  `use` defines in your module versions of this module's functions **without** the
  `config` argument, which is read from the application environment on each call.
  For example, `App.Elasticsearch.save_document("users", id, data)` calls
  `save_document(config, "users", id, data, [], [])`. `config/0` and `prefixes/0`
  (overridable; defaults to `[]`) are also generated.

  ## Index names

  Every name passed to the functions is expanded by `index_name/3` to
  `namespace-prefix-index-suffix`, leaving out the `nil` parts. Most functions
  accept `:namespace`, `:prefix` and `:suffix` in `opts` to override the
  configuration.

  ## Return values

  Unless stated otherwise, the functions return `{:ok, body}` or
  `{:error, error}`. `{:error, error}` happens when the response body has the
  `"error"` key or when the HTTP request fails. Responses without that key count
  as success, even with a non-2xx status (for example, deleting a document that
  does not exist).

  When the `:refresh` option is on, the index is refreshed right after each
  operation, which is useful in tests.
  """

  alias Skeleton.Elasticsearch.Config
  import Ecto.Query

  defmacro __using__(opts) do
    alias Skeleton.Elasticsearch
    alias Skeleton.Elasticsearch.Config

    quote do
      @otp_app unquote(opts[:otp_app]) || raise("OTP App required")
      @module __MODULE__

      def config, do: Config.get_module_config(@otp_app, @module)

      # Index
      def index_name(index, opts \\ []),
        do: Elasticsearch.index_name(config(), index, opts)

      def get_index(index, opts \\ []),
        do: Elasticsearch.get_index(config(), index, opts)

      def create_index(index, data, opts \\ []),
        do: Elasticsearch.create_index(config(), index, data, opts)

      def update_index(index, data, params \\ [], opts \\ []),
        do: Elasticsearch.update_index(config(), index, data, params, opts)

      def truncate_index(index, url_params \\ [], opts \\ []),
        do: Elasticsearch.truncate_index(config(), index, url_params, opts)

      def drop_index(index, opts \\ []),
        do: Elasticsearch.drop_index(config(), index, opts)

      # Document
      def create_document(index, id, data, url_params \\ [], opts \\ []),
        do: Elasticsearch.create_document(config(), index, id, data, url_params, opts)

      def update_document(index, id, data, url_params \\ [], opts \\ []),
        do: Elasticsearch.update_document(config(), index, id, data, url_params, opts)

      def update_document_by_script(index, id, data, url_params \\ [], opts \\ []),
        do: Elasticsearch.update_document_by_script(config(), index, id, data, url_params, opts)

      def update_documents_by_query(index, query, script, url_params \\ [], opts \\ []) do
        Elasticsearch.update_documents_by_query(config(), index, query, script, url_params, opts)
      end

      def save_document(index, id, data, url_params \\ [], opts \\ []),
        do: Elasticsearch.save_document(config(), index, id, data, url_params, opts)

      def delete_document(index, id, url_params \\ [], opts \\ []),
        do: Elasticsearch.delete_document(config(), index, id, url_params, opts)

      def delete_documents_by_query(index, query, url_params \\ [], opts \\ []),
        do: Elasticsearch.delete_documents_by_query(config(), index, query, url_params, opts)

      def delete_outdated_documents(index, synced_at, url_params \\ [], opts \\ []),
        do: Elasticsearch.delete_outdated_documents(config(), index, synced_at, url_params, opts)

      def bulk(index, rows, url_params \\ [], opts \\ []),
        do: Elasticsearch.bulk(config(), index, rows, url_params, opts)

      def sync(index, query, preload, id_field, data, url_params \\ [], opts \\ []) do
        Elasticsearch.sync(config(), index, query, preload, id_field, data, url_params, opts)
      end

      # Search
      def search(index, query, opts \\ []), do: Elasticsearch.search(config(), index, query, opts)

      # Count
      def count(index, query, opts \\ []), do: Elasticsearch.count(config(), index, query, opts)

      # Refresh
      def refresh(index, opts \\ []) do
        index = Elasticsearch.index_name(config(), index, opts)
        Elasticsearch.refresh(config(), index, opts)
      end

      # Schema migrations
      def create_schema_migrations_index(opts \\ []),
        do: Elasticsearch.create_schema_migrations_index(config(), opts)

      def migrate_schema_version(version, opts \\ []),
        do: Elasticsearch.migrate_schema_version(config(), version, opts)

      def prefixes, do: []

      defoverridable prefixes: 0
    end
  end

  @typedoc "Client module configuration, as defined in the application environment."
  @type config :: keyword()

  @typedoc "Default result of the operations."
  @type result :: {:ok, term()} | {:error, term()}
  # Get Index

  @doc """
  Returns the index definitions (settings and mappings).

      App.Elasticsearch.get_index("users")
      #=> {:ok, %{"app-users" => %{"mappings" => ..., "settings" => ...}}}
  """
  @spec get_index(config(), String.t(), keyword()) :: result()
  def get_index(config, index, opts) do
    index = index_name(config, index, opts)

    url(config)
    |> Elastix.Index.get(index)
    |> parse_response(config, index)
  end

  # Create index

  @doc """
  Creates an index.

  `data` is the body of the create API and must have `:mappings` with
  `:properties` (atom keys), since the `sync` control field
  (`last_synced_at` by default, of type `date`) is added there.

      App.Elasticsearch.create_index("users", %{
        mappings: %{properties: %{name: %{type: "text"}}}
      })
  """
  @spec create_index(config(), String.t(), map(), keyword()) :: result()
  def create_index(config, index, data, opts) do
    index = index_name(config, index, opts)

    data_with_last_synced_at =
      put_in(data, [:mappings, :properties, last_synced_at_field(config)], %{
        type: :date
      })

    url(config)
    |> Elastix.Index.create(index, data_with_last_synced_at)
    |> parse_response(config, index)
  end

  # Update index

  @doc """
  Updates the mapping of an existing index (`_mapping` API). Does not change settings.

      App.Elasticsearch.update_index("users", %{properties: %{city: %{type: "keyword"}}})
  """
  @spec update_index(config(), String.t(), map(), keyword(), keyword()) :: result()
  def update_index(config, index, data, url_params, opts) do
    index = index_name(config, index, opts)

    url(config)
    |> Elastix.Mapping.put(index, "", data, url_params)
    |> parse_response(config, index)
  end

  # Drop index

  @doc """
  Deletes an index, or all the ones matching a pattern with `*`.

  **Destructive operation.** The pattern is resolved to concrete names before the
  deletion; if nothing matches, returns `{:ok, %{"acknowledged" => true}}`. Without
  a configured `suffix`, `"*"` becomes `namespace-*`, which reaches every index in
  the namespace.
  """
  @spec drop_index(config(), String.t(), keyword()) :: result()
  def drop_index(config, index, opts) do
    index = index_name(config, index, opts)

    case resolve_index_names(config, index) do
      {:ok, []} ->
        {:ok, %{"acknowledged" => true}}

      {:ok, names} ->
        url(config)
        |> Elastix.Index.delete(Enum.join(names, ","))
        |> parse_response(config, index)

      {:error, error} ->
        {:error, error}
    end
  end

  # Elasticsearch 8 rejects wildcard deletion
  # (`action.destructive_requires_name` is `true` by default), so the pattern is
  # resolved to concrete names first. A plain name is kept as is, preserving the
  # "no such index" error when it does not exist.
  defp resolve_index_names(config, index) do
    if String.contains?(index, "*") do
      case Elastix.Index.get(url(config), index) do
        {:ok, %{status_code: 200, body: body}} when is_map(body) -> {:ok, Map.keys(body)}
        {:ok, %{body: %{"error" => error}}} -> {:error, error}
        {:error, error} -> {:error, error}
      end
    else
      {:ok, [index]}
    end
  end

  # Truncate index

  @doc """
  Deletes all documents from the indices matching `index`, keeping the indices and
  preserving the `schema_migrations` ones.

  Use a pattern with `*` (for example `"*users*"`): the migration indices are
  excluded in the Elasticsearch index expression itself, which only accepts
  exclusions after a wildcard.

      App.Elasticsearch.truncate_index("*")
  """
  @spec truncate_index(config(), String.t(), keyword(), keyword()) :: result()
  def truncate_index(config, index, url_params, opts) do
    index = index_name(config, index, opts)

    index = "#{index},-#{index_name(config, "*schema_migrations*", opts)}"
    query = %{query: %{match_all: %{}}}

    url(config)
    |> Elastix.Document.delete_matching(index, query, url_params)
    |> parse_response(config, index)
  end

  # Save document

  @doc """
  Indexes a document, replacing any existing one with the same `id`.
  When `id` is `nil`, Elasticsearch generates the identifier.

      App.Elasticsearch.save_document("users", user.id, %{name: user.name})
  """
  @spec save_document(config(), String.t(), term(), map(), keyword(), keyword()) :: result()
  def save_document(config, index, nil, data, url_params, opts) do
    index = index_name(config, index, opts)

    url(config)
    |> Elastix.Document.index_new(index, "_doc", data, url_params)
    |> parse_response(config, index)
  end

  def save_document(config, index, id, data, url_params, opts) do
    index = index_name(config, index, opts)

    url(config)
    |> Elastix.Document.index(index, "_doc", id, data, url_params)
    |> parse_response(config, index)
  end

  # Create document

  @doc """
  Same as `save_document/6`: despite the name, it overwrites an existing document
  with the same `id`.
  """
  @spec create_document(config(), String.t(), term(), map(), keyword(), keyword()) :: result()
  def create_document(config, index, id, data, url_params, opts),
    do: save_document(config, index, id, data, url_params, opts)

  # Update document

  @doc """
  Partial update: merges `data` into the existing document.

      App.Elasticsearch.update_document("users", user.id, %{name: "New name"})
  """
  @spec update_document(config(), String.t(), term(), map(), keyword(), keyword()) :: result()
  def update_document(config, index, id, data, url_params, opts) do
    index = index_name(config, index, opts)

    config
    |> post_update(index, id, %{doc: data}, url_params)
    |> parse_response(config, index)
  end

  # Update document by script

  @doc """
  Updates a document using a script (Painless by default).

      App.Elasticsearch.update_document_by_script("users", user.id, %{
        source: "ctx._source.name = params.name",
        lang: "painless",
        params: %{name: "New name"}
      })
  """
  @spec update_document_by_script(config(), String.t(), term(), map(), keyword(), keyword()) ::
          result()
  def update_document_by_script(config, index, id, script, url_params, opts) do
    index = index_name(config, index, opts)

    config
    |> post_update(index, id, %{script: script}, url_params)
    |> parse_response(config, index)
  end

  # `Elastix.Document.update/6` builds the typed path
  # `/{index}/_doc/{id}/_update`, removed in Elasticsearch 8.
  # `/{index}/_update/{id}` works from version 7.0 on.
  defp post_update(config, index, id, body, url_params) do
    path = "/#{index}/_update/#{id}"

    path =
      case url_params do
        [] -> path
        _ -> Elastix.HTTP.append_query_string(path, url_params)
      end

    url(config)
    |> Elastix.HTTP.prepare_url(path)
    |> Elastix.HTTP.post(Elastix.JSON.encode!(body))
  end

  # Update documents by query

  @doc """
  Applies `script` to every document matching `query`
  (`_update_by_query` API). `query` is just the clause, without the `:query` key.

      App.Elasticsearch.update_documents_by_query(
        "users",
        %{term: %{active: false}},
        %{source: "ctx._source.archived = true", lang: "painless"}
      )
  """
  @spec update_documents_by_query(config(), String.t(), map(), map(), keyword(), keyword()) ::
          result()
  def update_documents_by_query(config, index, query, script, url_params, opts) do
    index = index_name(config, index, opts)

    url(config)
    |> Elastix.Document.update_by_query(index, query, script, url_params)
    |> parse_response(config, index)
  end

  # Delete document

  @doc """
  Deletes a document by `id`.

      App.Elasticsearch.delete_document("users", user.id)
  """
  @spec delete_document(config(), String.t(), term(), keyword(), keyword()) :: result()
  def delete_document(config, index, id, url_params, opts) do
    index = index_name(config, index, opts)

    url(config)
    |> Elastix.Document.delete(index, "_doc", id, url_params)
    |> parse_response(config, index)
  end

  # Delete documents by query

  @doc """
  Deletes the documents matching `query` (just the clause, without the `:query` key).

      App.Elasticsearch.delete_documents_by_query("users", %{term: %{active: false}})
  """
  @spec delete_documents_by_query(config(), String.t(), map(), keyword(), keyword()) :: result()
  def delete_documents_by_query(config, index, query, url_params, opts) do
    index = index_name(config, index, opts)

    url(config)
    |> Elastix.Document.delete_matching(index, %{query: query}, url_params)
    |> parse_response(config, index)
  end

  # Bulk

  @doc """
  Sends several operations at once (`_bulk` API). `rows` is the list alternating
  actions and documents; `opts[:bulk_opts]` is passed on to `Elastix.Bulk.post/4`.

  Failures on individual items do **not** become `{:error, _}`: the return is
  `{:ok, body}` with `"errors" => true` in the body.

      App.Elasticsearch.bulk("users", [
        %{index: %{_id: "1"}},
        %{name: "Ana"},
        %{index: %{_id: "2"}},
        %{name: "Bia"}
      ])
  """
  @spec bulk(config(), String.t(), list(), keyword(), keyword()) :: result()
  def bulk(config, index, rows, url_params, opts) do
    index = index_name(config, index, opts)

    url(config)
    # Without `type`, Elastix sends to `/{index}/_bulk`. The typed path
    # `/{index}/_doc/_bulk` was removed in Elasticsearch 8.
    |> Elastix.Bulk.post(rows, [index: index] ++ (opts[:bulk_opts] || []), url_params)
    |> parse_response(config, index)
  end

  # Sync

  @doc ~S"""
  Indexes in batches all records returned by an Ecto query and, at the end,
  deletes from the index the documents that were not touched in this run.

  In the client module the call is
  `sync(index, query, preload, id_field, function, url_params \\ [], opts \\ [])`:

      App.Elasticsearch.sync(
        "users",
        from(u in User, order_by: [u.inserted_at, u.id]),
        [:groups],
        :id,
        &App.UserIndex.build/1
      )

  Pagination uses `limit`/`offset` (replacing any present in the query), so order
  the query in a stable way. Each document receives the start time in the
  `last_synced_at` field.

  ## Options

    * `:size` - records per batch (default: `:sync_size`, 500)
    * `:sync_interval` - pause between batches, in ms (default: `:sync_interval`, 300)
    * `:delete_outdated` - delete outdated documents (default: `true`)
    * `:repo` - Ecto repository (default: `:repo` from the configuration)

  The whole `opts` list is also passed on to `repo.all/2` and to the bulk.

  ## Caveats

    * If the query is filtered, pass `delete_outdated: false`; otherwise, everything
      left out by the filter is deleted from the index.
    * The final cleanup **ignores** `:namespace`, `:prefix` and `:suffix` from
      `opts` and acts on the configured index. When overriding the index name, use
      `delete_outdated: false`.
    * Items rejected by the bulk do not stop the synchronization.

  Always returns `:ok`; a failed bulk request raises `MatchError`.
  """
  @spec sync(
          config(),
          String.t(),
          Ecto.Queryable.t(),
          term(),
          atom(),
          (term() -> map()),
          keyword(),
          keyword()
        ) :: :ok
  def sync(config, index, query, preload, id_field, func_prepare_item, url_params, opts) do
    synced_at = DateTime.utc_now()
    repo = opts[:repo] || repo(config)
    size = opts[:size] || sync_size(config)
    sync_interval = opts[:sync_interval] || sync_interval(config)
    delete_outdated = Keyword.get(opts, :delete_outdated, true)

    do_sync(%{
      query: query,
      repo: repo,
      size: size,
      offset: 0,
      sync_interval: sync_interval,
      synced_at: synced_at,
      config: config,
      index: index,
      preload: preload,
      id_field: id_field,
      func_prepare_item: func_prepare_item,
      url_params: url_params,
      opts: opts
    })

    if delete_outdated do
      delete_outdated_documents(config, index, synced_at, [], [])
    end

    :ok
  end

  # Processes a batch and calls itself recursively until the query returns nothing.
  defp do_sync(opts) do
    query = from(opts[:query], limit: ^opts[:size], offset: ^opts[:offset])

    result =
      query
      |> opts[:repo].all(opts[:opts])
      |> opts[:repo].preload(opts[:preload])

    if length(result) > 0 do
      rows =
        Enum.map(result, fn item ->
          [
            %{index: %{_id: Map.get(item, opts[:id_field])}},
            Map.put(
              opts[:func_prepare_item].(item),
              last_synced_at_field(opts[:config]),
              opts[:synced_at]
            )
          ]
        end)

      {:ok, _} =
        bulk(opts[:config], opts[:index], List.flatten(rows), opts[:url_params], opts[:opts])

      if opts[:sync_interval] > 0, do: :timer.sleep(opts[:sync_interval])

      do_sync(%{opts | offset: opts[:offset] + opts[:size]})
    else
      nil
    end
  end

  # Delete outdated docs

  @doc """
  Deletes the documents whose `last_synced_at` is earlier than `synced_at`.
  Documents without that field are not affected.
  """
  @spec delete_outdated_documents(config(), String.t(), DateTime.t(), keyword(), keyword()) ::
          result()
  def delete_outdated_documents(config, index, synced_at, url_params, opts) do
    delete_query = %{
      range: %{
        last_synced_at_field(config) => %{
          lt: synced_at
        }
      }
    }

    delete_documents_by_query(config, index, delete_query, url_params, opts)
  end

  # Search

  @doc """
  Runs the search and returns the response body, without a tuple. Raises
  `RuntimeError` if Elasticsearch rejects the search, or `FunctionClauseError` if
  the request fails (no connection, for example).

      App.Elasticsearch.search("users", %{query: %{match_all: %{}}})["hits"]["hits"]
  """
  @spec search(config(), String.t(), map(), keyword()) :: term()
  def search(config, index, query, opts) do
    index = index_name(config, index, opts)

    url(config)
    |> Elastix.Search.search(index, [], query)
    |> parse_response(config, index)
    |> case do
      {:ok, body} -> body
      {:error, error} -> raise(RuntimeError, format_search_error(error))
    end
  end

  defp format_search_error(%{"reason" => reason} = error) do
    """
    #{reason}

    #{Jason.encode!(error, pretty: true)}
    """
  end

  defp format_search_error(error), do: error

  # Count

  @doc """
  Counts the documents matching `query` (`_count` API). Returns the response body.
  On error it raises an exception (currently, `FunctionClauseError`).

      App.Elasticsearch.count("users", %{query: %{match_all: %{}}})["count"]
  """
  @spec count(config(), String.t(), map(), keyword()) :: term()
  def count(config, index, query, opts) do
    index = index_name(config, index, opts)

    url(config)
    |> Elastix.Search.count(index, [], query)
    |> parse_response(config, index)
    |> case do
      {:ok, body} -> body
      {:error, error} -> raise(RuntimeError, error)
    end
  end

  # Refresh

  @doc """
  Refreshes the index if the `:refresh` option is on or with `force: true`;
  otherwise returns `nil`.

  Here `index` is already the full name. The client module's `refresh/2` function
  receives the short name and expands it first.
  """
  def refresh(config, index, opts \\ []) do
    if refresh?(config) || opts[:force], do: Elastix.Index.refresh(url(config), index)
  end

  # Parse response

  # Normalizes the Elastix return value. Also triggers the refresh, if configured.
  defp parse_response(response, config, index) do
    refresh(config, index)

    case response do
      {:ok, %{body: %{"error" => error}}} ->
        {:error, error}

      {:ok, response} ->
        {:ok, response.body}

      {:error, error} ->
        {:error, error}
    end
  end

  # Create schema migrations index

  @doc """
  Creates the `schema_migrations` index, which records the versions already migrated.
  If it already exists, returns `{:error, _}`.
  """
  @spec create_schema_migrations_index(config(), keyword()) :: result()
  def create_schema_migrations_index(config, opts) do
    query = %{
      settings: %{
        index: %{
          number_of_shards: 1,
          number_of_replicas: 0
        }
      },
      mappings: %{
        dynamic: false,
        properties: %{
          version: %{type: "long"}
        }
      }
    }

    create_index(config, "schema_migrations", query, opts)
  end

  # Migrate to new version

  @doc "Records `version` as applied in the `schema_migrations` index."
  @spec migrate_schema_version(config(), integer(), keyword()) :: result()
  def migrate_schema_version(config, version, opts) do
    data = %{version: version}
    save_document(config, "schema_migrations", nil, data, [], opts)
  end

  # Url

  defp url(config), do: Config.url(config)

  defp refresh?(config), do: Config.refresh(config)

  defp repo(config), do: Config.repo(config)

  defp last_synced_at_field(config), do: String.to_atom(Config.last_synced_at_field(config))

  defp sync_interval(config), do: Config.sync_interval(config)

  defp sync_size(config), do: Config.sync_size(config)

  @doc """
  Builds the full index name: `namespace-prefix-index-suffix`.

      iex> Skeleton.Elasticsearch.index_name([namespace: :app, suffix: :dev], "users")
      "app-users-dev"

      iex> Skeleton.Elasticsearch.index_name([namespace: :app], "users", prefix: "tenant1")
      "app-tenant1-users"

      iex> Skeleton.Elasticsearch.index_name([], "users")
      "app-users"
  """
  @spec index_name(config(), String.t(), keyword()) :: String.t()
  def index_name(config, index, opts \\ []) do
    [
      opts[:namespace] || Config.namespace(config),
      opts[:prefix] || Config.prefix(config),
      index,
      opts[:suffix] || Config.suffix(config)
    ]
    |> Enum.reject(&is_nil/1)
    |> Enum.join("-")
  end
end
