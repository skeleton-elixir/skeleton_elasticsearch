defmodule Skeleton.Elasticsearch do
  @moduledoc ~S"""
  Camada fina sobre o [Elastix](https://hexdocs.pm/elastix) para índices,
  documentos, sincronização a partir do Ecto, buscas e migrations no
  Elasticsearch (7, 8 e 9).

  ## Uso

  Crie um módulo "cliente" na sua aplicação:

      defmodule App.Elasticsearch do
        use Skeleton.Elasticsearch, otp_app: :app

        # Opcional: tenants que recebem as migrations de `prefix_migrations`.
        def prefixes, do: ["tenant1"]
      end

  e configure-o:

      config :app, elasticsearch_modules: [App.Elasticsearch]

      config :app, App.Elasticsearch,
        url: "http://localhost:9200",
        repo: App.Repo,
        namespace: :app

  As opções aceitas estão em `Skeleton.Elasticsearch.Config`.

  ## Funções geradas

  O `use` define no seu módulo versões das funções deste módulo **sem** o
  argumento `config`, que é lido do ambiente da aplicação a cada chamada. Por
  exemplo, `App.Elasticsearch.save_document("users", id, dados)` chama
  `save_document(config, "users", id, dados, [], [])`. Também são gerados
  `config/0` e `prefixes/0` (sobrescrevível; o padrão é `[]`).

  ## Nomes de índice

  Todo nome passado para as funções é expandido por `index_name/3` para
  `namespace-prefix-index-suffix`, omitindo as partes `nil`. A maioria das
  funções aceita `:namespace`, `:prefix` e `:suffix` em `opts` para sobrescrever
  a configuração.

  ## Retornos

  Salvo indicação em contrário, as funções retornam `{:ok, corpo}` ou
  `{:error, erro}`. `{:error, erro}` ocorre quando o corpo da resposta tem a
  chave `"error"` ou quando a requisição HTTP falha. Respostas sem essa chave
  contam como sucesso, mesmo com status diferente de 2xx (por exemplo, apagar um
  documento que não existe).

  Quando a opção `:refresh` está ligada, o índice é atualizado (*refresh*) logo
  após cada operação, o que é útil em testes.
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

  @typedoc "Configuração do módulo cliente, como definida no ambiente da aplicação."
  @type config :: keyword()

  @typedoc "Resultado padrão das operações."
  @type result :: {:ok, term()} | {:error, term()}
  # Get Index

  @doc """
  Retorna as definições (settings e mappings) do índice.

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
  Cria um índice.

  `data` é o corpo da API de criação e precisa ter `:mappings` com
  `:properties` (chaves em átomo), pois o campo de controle do `sync`
  (`last_synced_at` por padrão, do tipo `date`) é acrescentado ali.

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
  Atualiza o mapping de um índice existente (API `_mapping`). Não altera settings.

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
  Apaga um índice, ou todos os que casam com um padrão com `*`.

  **Operação destrutiva.** O padrão é resolvido para nomes concretos antes da
  exclusão; se nada casar, retorna `{:ok, %{"acknowledged" => true}}`. Sem
  `suffix` configurado, `"*"` vira `namespace-*`, que alcança todos os índices
  do namespace.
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

  # O Elasticsearch 8 recusa exclusão por curinga
  # (`action.destructive_requires_name` é `true` por padrão), então o padrão é
  # resolvido antes para nomes concretos. Um nome simples é mantido como está,
  # preservando o erro "no such index" quando ele não existe.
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
  Apaga todos os documentos dos índices que casam com `index`, mantendo os
  índices e preservando os de `schema_migrations`.

  Use um padrão com `*` (por exemplo `"*users*"`): a exclusão dos índices de
  migration é feita na própria expressão de índices do Elasticsearch, que só
  aceita exclusões depois de um curinga.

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
  Indexa um documento, substituindo o que existir com o mesmo `id`.
  Com `id` igual a `nil`, o Elasticsearch gera o identificador.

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
  Mesmo que `save_document/6`: apesar do nome, sobrescreve um documento
  existente com o mesmo `id`.
  """
  @spec create_document(config(), String.t(), term(), map(), keyword(), keyword()) :: result()
  def create_document(config, index, id, data, url_params, opts),
    do: save_document(config, index, id, data, url_params, opts)

  # Update document

  @doc """
  Atualização parcial: mescla `data` no documento existente.

      App.Elasticsearch.update_document("users", user.id, %{name: "Novo nome"})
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
  Atualiza um documento por meio de um script (por padrão, Painless).

      App.Elasticsearch.update_document_by_script("users", user.id, %{
        source: "ctx._source.name = params.name",
        lang: "painless",
        params: %{name: "Novo nome"}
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

  # `Elastix.Document.update/6` monta o caminho com tipo
  # `/{index}/_doc/{id}/_update`, removido no Elasticsearch 8.
  # `/{index}/_update/{id}` funciona a partir da versão 7.0.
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
  Aplica `script` a todos os documentos que casam com `query`
  (API `_update_by_query`). `query` é só a cláusula, sem a chave `:query`.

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
  Apaga um documento pelo `id`.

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
  Apaga os documentos que casam com `query` (só a cláusula, sem a chave `:query`).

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
  Envia várias operações de uma vez (API `_bulk`). `rows` é a lista alternada de
  ações e documentos; `opts[:bulk_opts]` é repassado ao `Elastix.Bulk.post/4`.

  Falhas em itens individuais **não** viram `{:error, _}`: o retorno é `{:ok, corpo}`
  com `"errors" => true` no corpo.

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
    # Sem `type`, o Elastix envia para `/{index}/_bulk`. O caminho com tipo
    # `/{index}/_doc/_bulk` foi removido no Elasticsearch 8.
    |> Elastix.Bulk.post(rows, [index: index] ++ (opts[:bulk_opts] || []), url_params)
    |> parse_response(config, index)
  end

  # Sync

  @doc ~S"""
  Indexa em lotes todos os registros retornados por uma query Ecto e, ao final,
  apaga do índice os documentos que não foram tocados nesta execução.

  No módulo cliente a chamada é
  `sync(index, query, preload, id_field, funcao, url_params \\ [], opts \\ [])`:

      App.Elasticsearch.sync(
        "users",
        from(u in User, order_by: [u.inserted_at, u.id]),
        [:groups],
        :id,
        &App.UserIndex.build/1
      )

  A paginação usa `limit`/`offset` (substituindo os que houver na query), então
  ordene a query de forma estável. Cada documento recebe o horário de início no
  campo `last_synced_at`.

  ## Opções

    * `:size` - registros por lote (padrão: `:sync_size`, 500)
    * `:sync_interval` - pausa entre lotes, em ms (padrão: `:sync_interval`, 300)
    * `:delete_outdated` - apagar documentos desatualizados (padrão: `true`)
    * `:repo` - repositório Ecto (padrão: `:repo` da configuração)

  A lista `opts` inteira também é repassada para `repo.all/2` e para o bulk.

  ## Cuidados

    * Se a query for filtrada, passe `delete_outdated: false`; do contrário, tudo
      o que ficou fora do filtro é apagado do índice.
    * A limpeza final **ignora** `:namespace`, `:prefix` e `:suffix` de `opts` e
      age sobre o índice da configuração. Ao sobrescrever o nome do índice, use
      `delete_outdated: false`.
    * Itens rejeitados pelo bulk não interrompem a sincronização.

  Retorna sempre `:ok`; uma falha na requisição de bulk levanta `MatchError`.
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

  # Processa um lote e se chama recursivamente até a query não retornar mais nada.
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
  Apaga os documentos cujo `last_synced_at` é anterior a `synced_at`.
  Documentos sem esse campo não são afetados.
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
  Executa a busca e retorna o corpo da resposta, sem tupla. Levanta
  `RuntimeError` se o Elasticsearch recusar a busca, ou `FunctionClauseError` se a
  requisição falhar (sem conexão, por exemplo).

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
  Conta os documentos que casam com `query` (API `_count`). Retorna o corpo da
  resposta. Em caso de erro levanta uma exceção (hoje, `FunctionClauseError`).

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
  Faz o *refresh* do índice se a opção `:refresh` estiver ligada ou com
  `force: true`; caso contrário retorna `nil`.

  Aqui `index` já é o nome completo. A função `refresh/2` do módulo cliente
  recebe o nome curto e o expande antes.
  """
  def refresh(config, index, opts \\ []) do
    if refresh?(config) || opts[:force], do: Elastix.Index.refresh(url(config), index)
  end

  # Parse response

  # Normaliza o retorno do Elastix. Também dispara o refresh, se configurado.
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
  Cria o índice `schema_migrations`, que registra as versões já migradas.
  Se ele já existir, retorna `{:error, _}`.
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

  @doc "Registra `version` como aplicada no índice `schema_migrations`."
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
  Monta o nome completo do índice: `namespace-prefix-index-suffix`.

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
