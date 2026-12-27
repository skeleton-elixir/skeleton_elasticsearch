[English](api.md) | [Português (Brasil)](api.pt-BR.md)

# Referência da API

## `use Skeleton.Elasticsearch, otp_app: :app`

`otp_app` é obrigatório. O módulo ganha as funções abaixo, todas lendo a
configuração de `Application.get_env(:app, Modulo)`.

`url_params` é uma keyword list que vira query string (por exemplo
`[routing: "a"]` ou `[refresh: true]`). `opts` aceita `:namespace`, `:prefix` e
`:suffix` para sobrescrever o nome do índice.

| Função do módulo cliente | Faz | Retorno |
|---|---|---|
| `config()` | configuração atual | keyword list |
| `prefixes()` | tenants (sobrescrevível, padrão `[]`) | lista |
| `index_name(index, opts \\ [])` | nome completo | string |
| `get_index(index, opts \\ [])` | settings e mappings | `{:ok, _}` / `{:error, _}` |
| `create_index(index, data, opts \\ [])` | cria o índice | idem |
| `update_index(index, data, url_params \\ [], opts \\ [])` | altera o mapping (não os settings) | idem |
| `truncate_index(index, url_params \\ [], opts \\ [])` | apaga os documentos | idem |
| `drop_index(index, opts \\ [])` | **apaga índices** | idem |
| `save_document(index, id, data, url_params \\ [], opts \\ [])` | indexa ou substitui; `id` `nil` gera um | idem |
| `create_document(index, id, data, url_params \\ [], opts \\ [])` | igual a `save_document` | idem |
| `update_document(index, id, data, url_params \\ [], opts \\ [])` | atualização parcial | idem |
| `update_document_by_script(index, id, script, url_params \\ [], opts \\ [])` | atualiza por script | idem |
| `update_documents_by_query(index, query, script, url_params \\ [], opts \\ [])` | `_update_by_query` | idem |
| `delete_document(index, id, url_params \\ [], opts \\ [])` | apaga por id | idem |
| `delete_documents_by_query(index, query, url_params \\ [], opts \\ [])` | apaga por query | idem |
| `delete_outdated_documents(index, synced_at, url_params \\ [], opts \\ [])` | apaga `last_synced_at < synced_at` | idem |
| `bulk(index, rows, url_params \\ [], opts \\ [])` | `_bulk` | idem |
| `sync(index, query, preload, id_field, fun, url_params \\ [], opts \\ [])` | ver [sync.pt-BR.md](sync.pt-BR.md) | `:ok` |
| `search(index, query, opts \\ [])` | `_search` | corpo, ou exceção |
| `count(index, query, opts \\ [])` | `_count` | corpo, ou exceção |
| `refresh(index, opts \\ [])` | *refresh* se `:refresh` ou `force: true` | resposta HTTP do Elastix, ou `nil` |
| `create_schema_migrations_index(opts \\ [])` | cria o índice de versões | `{:ok, _}` / `{:error, _}` |
| `migrate_schema_version(version, opts \\ [])` | registra uma versão | idem |

`{:error, _}` ocorre quando a resposta tem a chave `"error"` ou a requisição
falha. Um status 404 sem `"error"` (apagar documento inexistente) é `{:ok, corpo}`
com `"result" => "not_found"`.

### `query` com ou sem `:query`

```elixir
# corpo completo
App.Elasticsearch.search("users", %{query: %{match_all: %{}}, size: 5})
App.Elasticsearch.count("users", %{query: %{term: %{email: "a@b.com"}}})

# somente a cláusula
App.Elasticsearch.delete_documents_by_query("users", %{term: %{email: "a@b.com"}})

App.Elasticsearch.update_documents_by_query(
  "users",
  %{match_all: %{}},
  %{source: "ctx._source.archived = true", lang: "painless"}
)
```

### Outros exemplos

```elixir
App.Elasticsearch.create_index("products", %{
  settings: %{index: %{number_of_shards: 1}},
  mappings: %{properties: %{name: %{type: "keyword"}}}
})

App.Elasticsearch.update_index("products", %{properties: %{color: %{type: "keyword"}}})

App.Elasticsearch.update_document_by_script("users", user.id, %{
  source: "ctx._source.name = params.name",
  lang: "painless",
  params: %{name: "Ana"}
})

App.Elasticsearch.bulk("users", [
  %{index: %{_id: "1"}},
  %{name: "Ana"},
  %{delete: %{_id: "2"}}
])

App.Elasticsearch.truncate_index("*")        # todos, menos os de schema_migrations
App.Elasticsearch.drop_index("*products*")   # DESTRUTIVO
```

- `create_index` exige `data.mappings.properties` (chaves em átomo): o campo
  `last_synced_at` é acrescentado ali.
- `truncate_index` precisa de um padrão com `*`.
- `drop_index` com `*` resolve os nomes antes de apagar (o ES 8 recusa curinga);
  sem correspondência, devolve `{:ok, %{"acknowledged" => true}}`.
- `bulk`: falhas por item não viram `{:error, _}`. Confira `body["errors"]`.
  `opts[:bulk_opts]` vai para o `Elastix.Bulk.post/4` (por exemplo
  `[httpoison_options: [recv_timeout: 600_000]]`).

```elixir
case App.Elasticsearch.bulk("users", rows) do
  {:ok, %{"errors" => false}} -> :ok
  {:ok, %{"items" => items}} -> {:error, items}
  {:error, error} -> {:error, error}
end
```

## `use Skeleton.Elasticsearch.Search, otp_app:, elasticsearch:, index:`

As três opções são obrigatórias. Ver [search.pt-BR.md](search.pt-BR.md).

## Configuração do módulo cliente

| Chave | Padrão | Uso |
|---|---|---|
| `:url` | obrigatória | endereço do cluster |
| `:repo` | `nil` | usado no `sync` |
| `:namespace` | `"app"` | início do nome do índice |
| `:prefix` | `nil` | antes do nome do índice |
| `:suffix` | `nil` | fim do nome |
| `:refresh` | `nil` | *refresh* após cada operação |
| `:start_query` | `%{}` | base das buscas montadas |
| `:sort_param` | `"sort_by"` | string; parâmetro de ordenação |
| `:aggs_param` | `"aggs_by"` | string; parâmetro de agregação |
| `:last_synced_at_field` | `"last_synced_at"` | string; campo de controle |
| `:sync_modules` | `[]` | `{Modulo, :funcao, args}` |
| `:sync_interval` | `300` | ms entre lotes |
| `:sync_size` | `500` | registros por lote |

`:priv` e `:size` têm leitores em `Skeleton.Elasticsearch.Config`, mas **não têm
efeito**.

Da aplicação: `config :app, elasticsearch_modules: [App.Elasticsearch]`.

## Módulos auxiliares

| Função | Faz |
|---|---|
| `Skeleton.Elasticsearch.Migrate.run(opts)` | migra (`:prefix`, `:quiet`) |
| `Skeleton.Elasticsearch.Reset.run(opts)` | **apaga** e migra |
| `Skeleton.Elasticsearch.Drop.run(opts)` | **apaga** |
| `Skeleton.Elasticsearch.Sync.run(names)` | roda os `sync_modules` |
| `Skeleton.Elasticsearch.Config` | leitores das chaves acima e `get_app_name/0` |

`get_app_name/0` pega a primeira aplicação carregada com `:elasticsearch_modules`:
configure a chave em **uma** só aplicação (atenção em umbrellas).
