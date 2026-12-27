[English](api.md) | [Português (Brasil)](api.pt-BR.md)

# API reference

## `use Skeleton.Elasticsearch, otp_app: :app`

`otp_app` is required. The module gets the functions below, all reading the
configuration from `Application.get_env(:app, Module)`.

`url_params` is a keyword list that becomes a query string (for example
`[routing: "a"]` or `[refresh: true]`). `opts` accepts `:namespace`, `:prefix` and
`:suffix` to override the index name.

| Client module function | Does | Returns |
|---|---|---|
| `config()` | current configuration | keyword list |
| `prefixes()` | tenants (overridable, default `[]`) | list |
| `index_name(index, opts \\ [])` | full name | string |
| `get_index(index, opts \\ [])` | settings and mappings | `{:ok, _}` / `{:error, _}` |
| `create_index(index, data, opts \\ [])` | creates the index | same |
| `update_index(index, data, url_params \\ [], opts \\ [])` | changes the mapping (not the settings) | same |
| `truncate_index(index, url_params \\ [], opts \\ [])` | deletes the documents | same |
| `drop_index(index, opts \\ [])` | **deletes indices** | same |
| `save_document(index, id, data, url_params \\ [], opts \\ [])` | indexes or replaces; a `nil` `id` generates one | same |
| `create_document(index, id, data, url_params \\ [], opts \\ [])` | same as `save_document` | same |
| `update_document(index, id, data, url_params \\ [], opts \\ [])` | partial update | same |
| `update_document_by_script(index, id, script, url_params \\ [], opts \\ [])` | updates by script | same |
| `update_documents_by_query(index, query, script, url_params \\ [], opts \\ [])` | `_update_by_query` | same |
| `delete_document(index, id, url_params \\ [], opts \\ [])` | deletes by id | same |
| `delete_documents_by_query(index, query, url_params \\ [], opts \\ [])` | deletes by query | same |
| `delete_outdated_documents(index, synced_at, url_params \\ [], opts \\ [])` | deletes `last_synced_at < synced_at` | same |
| `bulk(index, rows, url_params \\ [], opts \\ [])` | `_bulk` | same |
| `sync(index, query, preload, id_field, fun, url_params \\ [], opts \\ [])` | see [sync.md](sync.md) | `:ok` |
| `search(index, query, opts \\ [])` | `_search` | body, or exception |
| `count(index, query, opts \\ [])` | `_count` | body, or exception |
| `refresh(index, opts \\ [])` | refresh if `:refresh` or `force: true` | Elastix HTTP response, or `nil` |
| `create_schema_migrations_index(opts \\ [])` | creates the versions index | `{:ok, _}` / `{:error, _}` |
| `migrate_schema_version(version, opts \\ [])` | records a version | same |

`{:error, _}` happens when the response has the `"error"` key or the request
fails. A 404 status without `"error"` (deleting a missing document) is
`{:ok, body}` with `"result" => "not_found"`.

### `query` with or without `:query`

```elixir
# full body
App.Elasticsearch.search("users", %{query: %{match_all: %{}}, size: 5})
App.Elasticsearch.count("users", %{query: %{term: %{email: "a@b.com"}}})

# just the clause
App.Elasticsearch.delete_documents_by_query("users", %{term: %{email: "a@b.com"}})

App.Elasticsearch.update_documents_by_query(
  "users",
  %{match_all: %{}},
  %{source: "ctx._source.archived = true", lang: "painless"}
)
```

### Other examples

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

App.Elasticsearch.truncate_index("*")        # all, except the schema_migrations ones
App.Elasticsearch.drop_index("*products*")   # DESTRUCTIVE
```

- `create_index` requires `data.mappings.properties` (atom keys): the
  `last_synced_at` field is added there.
- `truncate_index` needs a pattern with `*`.
- `drop_index` with `*` resolves the names before deleting (ES 8 rejects
  wildcards); with no match, it returns `{:ok, %{"acknowledged" => true}}`.
- `bulk`: per-item failures do not become `{:error, _}`. Check `body["errors"]`.
  `opts[:bulk_opts]` goes to `Elastix.Bulk.post/4` (for example
  `[httpoison_options: [recv_timeout: 600_000]]`).

```elixir
case App.Elasticsearch.bulk("users", rows) do
  {:ok, %{"errors" => false}} -> :ok
  {:ok, %{"items" => items}} -> {:error, items}
  {:error, error} -> {:error, error}
end
```

## `use Skeleton.Elasticsearch.Search, otp_app:, elasticsearch:, index:`

All three options are required. See [search.md](search.md).

## Client module configuration

| Key | Default | Use |
|---|---|---|
| `:url` | required | cluster address |
| `:repo` | `nil` | used by `sync` |
| `:namespace` | `"app"` | start of the index name |
| `:prefix` | `nil` | before the index name |
| `:suffix` | `nil` | end of the name |
| `:refresh` | `nil` | refresh after each operation |
| `:start_query` | `%{}` | base of the built searches |
| `:sort_param` | `"sort_by"` | string; sorting parameter |
| `:aggs_param` | `"aggs_by"` | string; aggregation parameter |
| `:last_synced_at_field` | `"last_synced_at"` | string; control field |
| `:sync_modules` | `[]` | `{Module, :function, args}` |
| `:sync_interval` | `300` | ms between batches |
| `:sync_size` | `500` | records per batch |

`:priv` and `:size` have readers in `Skeleton.Elasticsearch.Config`, but **have no
effect**.

At the application level: `config :app, elasticsearch_modules: [App.Elasticsearch]`.

## Auxiliary modules

| Function | Does |
|---|---|
| `Skeleton.Elasticsearch.Migrate.run(opts)` | migrates (`:prefix`, `:quiet`) |
| `Skeleton.Elasticsearch.Reset.run(opts)` | **deletes** and migrates |
| `Skeleton.Elasticsearch.Drop.run(opts)` | **deletes** |
| `Skeleton.Elasticsearch.Sync.run(names)` | runs the `sync_modules` |
| `Skeleton.Elasticsearch.Config` | readers for the keys above and `get_app_name/0` |

`get_app_name/0` takes the first loaded application with `:elasticsearch_modules`:
set the key in **only one** application (watch out in umbrellas).
