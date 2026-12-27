---
name: skeleton-elasticsearch-lib
description: Complete guide to the skeleton_elasticsearch Elixir library (Skeleton.Elasticsearch), covering installation, configuration, index and search modules, Elasticsearch migrations, synchronization with Ecto, mix tasks, testing and troubleshooting. ALWAYS use it when the project has skeleton_elasticsearch in its dependencies and the request involves Elasticsearch, indexing, reindexing, sync, search, filters, sorting, aggregations or index migrations; when `use Skeleton.Elasticsearch`, `Skeleton.Elasticsearch.Search`, `mix skeleton.elasticsearch.*` or `elasticsearch_modules` show up; or when the user says "install skeleton elasticsearch", "configure elasticsearch", "create an index", "create a search" or "sync the index".
---

[English](SKILL.md) | [Português (Brasil)](SKILL.pt-BR.md)

# skeleton_elasticsearch

An Elixir library on top of [Elastix](https://hexdocs.pm/elastix) for Elasticsearch 7, 8 and 9.

## ⚠️ WARNING: `sync` can delete documents

When `sync` receives `prefix:`, `namespace:` or `suffix:` in `opts`, the documents
are written to the given index, **but the cleanup of outdated ones runs on the
configured index** (without those options) and deletes whatever is there.

**Never** do this:

```elixir
App.Elasticsearch.sync("users", query, [], :id, &App.UserIndex.build/1, [], prefix: "tenant1")
```

**Do** this instead (cleaning up the right index afterwards, if needed):

```elixir
started_at = DateTime.utc_now()

:ok =
  App.Elasticsearch.sync("users", query, [], :id, &App.UserIndex.build/1, [],
    prefix: "tenant1",
    delete_outdated: false
  )

{:ok, _} = App.Elasticsearch.delete_outdated_documents("users", started_at, [], prefix: "tenant1")
```

The manual cleanup is only safe if the query returns **all** the records of that
index and no item failed in the bulk. When in doubt, do not clean up. Likewise,
every **filtered** query needs `delete_outdated: false`. Details in
[references/sync.md](references/sync.md).

## References

| File | When to read |
|---|---|
| [references/api.md](references/api.md) | all functions, macros and options |
| [references/search.md](references/search.md) | search modules |
| [references/sync.md](references/sync.md) | indexing and synchronization |
| [references/migrations-tasks.md](references/migrations-tasks.md) | migrations, mix tasks and releases |
| [references/testing-troubleshooting.md](references/testing-troubleshooting.md) | testing and common errors |

## 1. Installation

```elixir
# mix.exs
{:skeleton_elasticsearch, "~> 1.2"}
```

Version 1.2.9 on Hex does **not** support Elasticsearch 8 and 9. For those, use
the repository (preferably pinning a `ref:`):

```elixir
{:skeleton_elasticsearch, github: "skeleton-elixir/skeleton_elasticsearch"}
```

```sh
mix deps.get
```

## 2. Configuration

```elixir
# config/config.exs
config :app, elasticsearch_modules: [App.Elasticsearch]

config :app, App.Elasticsearch,
  url: "http://localhost:9200",
  repo: App.Repo,
  namespace: :app,
  sync_modules: [{App.UserIndex, :sync, []}]

# HTTP timeouts (optional)
config :elastix, httpoison_options: [timeout: 300_000, recv_timeout: 300_000]

# config/dev.exs
config :app, App.Elasticsearch, suffix: :dev

# config/test.exs
config :app, App.Elasticsearch, suffix: :test, refresh: true
```

The configuration is read on each call, so `config/runtime.exs` works:

```elixir
# config/runtime.exs
config :app, App.Elasticsearch, url: System.fetch_env!("ELASTICSEARCH_URL")
```

Always set a `suffix` per environment when the cluster is shared: `reset` and
`drop` delete `namespace-*` (plus the suffix).

Authentication and headers are handled by Elastix. For custom headers use
`config :elastix, custom_headers: {Module, :function, []}`; the function receives
a map with `:method`, `:headers`, `:url` and `:body` (plus the args) and returns
the list of headers:

```elixir
# lib/app/elasticsearch_headers.ex
defmodule App.ElasticsearchHeaders do
  def add(request) do
    [{"Authorization", "ApiKey " <> System.fetch_env!("ELASTICSEARCH_API_KEY")} | request.headers]
  end
end
```

```elixir
config :elastix, custom_headers: {App.ElasticsearchHeaders, :add, []}
```

## 3. Client module

```elixir
# lib/app/elasticsearch.ex
defmodule App.Elasticsearch do
  use Skeleton.Elasticsearch, otp_app: :app

  # Optional: tenants that receive the `prefix_migrations` migrations.
  def prefixes, do: []
end
```

Index names: `namespace-prefix-index-suffix`, without the `nil` parts.
`"users"` becomes `app-users-dev`; with `prefix: "tenant1"`, `app-tenant1-users-dev`.
Always pass the short name.

## 4. First index

```sh
mix skeleton.elasticsearch.gen.migration create_users --template create
# edit the file generated in priv/elasticsearch/migrations
mix skeleton.elasticsearch.migrate
```

```elixir
defmodule App.Elasticsearch.Migrations.CreateUsers do
  import App.Elasticsearch

  def change do
    create_index("users", %{
      mappings: %{
        dynamic: false,
        properties: %{
          name: %{type: "text"},
          email: %{type: "keyword"},
          inserted_at: %{type: "date"}
        }
      }
    })
  end
end
```

## 5. Indexing

```elixir
# lib/app/accounts/user_index.ex
defmodule App.UserIndex do
  import App.Elasticsearch
  import Ecto.Query

  alias App.Accounts.User

  @index "users"

  def build(user), do: %{name: user.name, email: user.email, inserted_at: user.inserted_at}

  def create(user), do: save_document(@index, user.id, build(user))
  def update(user), do: update_document(@index, user.id, build(user))
  def delete(user), do: delete_document(@index, user.id)

  def sync do
    query = from(u in User, order_by: [u.inserted_at, u.id])

    sync(@index, query, [], :id, &build/1)
  end
end
```

Use only server-generated values (primary keys) as document ids.
Index plain maps, with only the mapping fields, not the Ecto struct.

The library does not watch the database: call `create`, `update` and `delete`
after each successful write and handle the return value, since a failure returns
`{:error, error}` without raising.

## 6. Search

```elixir
# lib/app/search.ex
defmodule App.Search do
  defmacro __using__(opts) do
    quote do
      use Skeleton.Elasticsearch.Search,
        otp_app: :app,
        elasticsearch: unquote(opts[:elasticsearch]) || App.Elasticsearch,
        index: unquote(opts[:index])
    end
  end
end
```

```elixir
# lib/app/accounts/user_search.ex
defmodule App.UserSearch do
  use App.Search, index: "users"

  def filter_by(query, {"name", name}, _params) do
    add_query(query, %{query: %{bool: %{must: [%{match: %{name: name}}]}}})
  end

  def filter_by(query, {"email", email}, _params) do
    add_query(query, %{query: %{bool: %{filter: [%{term: %{email: email}}]}}})
  end

  def sort_by(query, "newest", _params) do
    add_query(query, %{sort: [%{inserted_at: "desc"}]})
  end

  def aggs_by(query, "email", _params) do
    add_query(query, %{aggs: %{emails: %{terms: %{field: "email", size: 10}}}})
  end
end
```

```elixir
App.UserSearch.search(%{name: "Ana", sort_by: ["newest"]}, from: 0, size: 20)["hits"]["hits"]
```

## Quick rules

- `search` and `count` return the response body and raise on error; the other
  operations return `{:ok, body}` or `{:error, error}`.
- `save_document` and `create_document` **overwrite** existing documents.
- `update_document` is partial.
- `reset` and `drop` delete indices without asking for confirmation.
- `migrate` exits successfully even when a migration fails: read the output.
