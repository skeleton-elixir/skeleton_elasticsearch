[English](README.md) | [Português (Brasil)](README.pt-BR.md)

# Skeleton Elasticsearch

An Elixir library on top of [Elastix](https://hexdocs.pm/elastix) for working with Elasticsearch (7, 8 and 9):

- index and document operations, with names built from namespace, prefix (tenant) and suffix (environment);
- batch synchronization from Ecto queries;
- searches composed from parameters;
- migrations and mix tasks.

## Installation

```elixir
# mix.exs
def deps do
  [
    {:skeleton_elasticsearch, "~> 1.2"}
  ]
end
```

> Support for Elasticsearch 8 and 9 is not in a version published on Hex yet
> (1.2.9 predates it). To use it, point to the repository:
>
> ```elixir
> {:skeleton_elasticsearch, github: "skeleton-elixir/skeleton_elasticsearch"}
> ```

## Configuration

```elixir
# config/config.exs
import Config

# Optional: HTTP request timeouts.
config :elastix, httpoison_options: [timeout: 300_000, recv_timeout: 300_000]

config :app, elasticsearch_modules: [App.Elasticsearch]

config :app, App.Elasticsearch,
  url: "http://localhost:9200",
  repo: App.Repo,
  namespace: :app,
  sync_modules: [{App.UserIndex, :sync, []}]
```

```elixir
# config/dev.exs
config :app, App.Elasticsearch, suffix: :dev

# config/test.exs
config :app, App.Elasticsearch, suffix: :test, refresh: true
```

The full list of options is in `Skeleton.Elasticsearch.Config`.

```elixir
# lib/app/elasticsearch.ex
defmodule App.Elasticsearch do
  use Skeleton.Elasticsearch, otp_app: :app

  # Optional: tenants that receive the `prefix_migrations` migrations.
  def prefixes, do: []
end
```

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

## Index names

The short name used in the code is expanded to `namespace-prefix-index-suffix`,
leaving out whatever is not set:

```elixir
App.Elasticsearch.index_name("users")                    #=> "app-users-dev"
App.Elasticsearch.index_name("users", prefix: "tenant1") #=> "app-tenant1-users-dev"
```

## Creating the index (migrations)

```sh
mix skeleton.elasticsearch.gen.migration create_users --template create
```

Edit the file generated in `priv/elasticsearch/migrations`:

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

```sh
mix skeleton.elasticsearch.migrate
```

`change` must return `{:ok, _}` or `{:error, _}`. The `last_synced_at` field is
added to the mapping automatically. Details in `Skeleton.Elasticsearch.Migrate`.

## Indexing

```elixir
# lib/app/accounts/user_index.ex
defmodule App.UserIndex do
  import App.Elasticsearch
  import Ecto.Query

  alias App.Accounts.User

  @index "users"
  @preload []

  # Document sent to Elasticsearch.
  def build(user) do
    %{
      name: user.name,
      email: user.email,
      inserted_at: user.inserted_at
    }
  end

  def create(user), do: save_document(@index, user.id, build(user))

  def update(user), do: update_document(@index, user.id, build(user))

  def delete(user), do: delete_document(@index, user.id)

  # Reindexes the records in batches and removes from the index what was left behind.
  def sync do
    query = from(u in User, order_by: [u.inserted_at, u.id])

    sync(@index, query, @preload, :id, &build/1)
  end
end
```

```elixir
App.UserIndex.create(user)
App.UserIndex.update(user)
App.UserIndex.delete(user)
App.UserIndex.sync()
```

To synchronize only some of the records, **turn off the removal of outdated
documents**; otherwise, whatever is outside the query is deleted from the index:

```elixir
App.Elasticsearch.sync("users", query, [], :id, &App.UserIndex.build/1, [],
  delete_outdated: false
)
```

The removal also ignores `:prefix`, `:namespace` and `:suffix` passed in `opts`:
when you use them, pass `delete_outdated: false`.

## Search

```elixir
# lib/app/accounts/user_search.ex
defmodule App.UserSearch do
  use App.Search, index: "users"

  # Filters: receive {"key", value} for each parameter.
  def filter_by(query, {"id", id}, _params) do
    add_query(query, %{query: %{bool: %{must: [%{term: %{_id: id}}]}}})
  end

  def filter_by(query, {"name", name}, _params) do
    add_query(query, %{query: %{bool: %{must: [%{match: %{name: name}}]}}})
  end

  # Sorting: one `sort_by` item at a time.
  def sort_by(query, "inserted_at_desc", _params) do
    add_query(query, %{sort: [%{inserted_at: "desc"}]})
  end

  # Aggregations: one `aggs_by` item at a time.
  def aggs_by(query, "email", _params) do
    add_query(query, %{aggs: %{emails: %{terms: %{size: 10, field: "email"}}}})
  end
end
```

```elixir
App.UserSearch.search(%{name: "Ana", sort_by: ["inserted_at_desc"]}, from: 0, size: 20)
#=> Elasticsearch response body: %{"hits" => %{"hits" => [...]}, ...}

App.UserSearch.build_query(%{name: "Ana", aggs_by: ["email"]}, size: 0)
#=> %{
#     query: %{bool: %{must: [%{match: %{name: "Ana"}}]}},
#     aggs: %{emails: %{terms: %{size: 10, field: "email"}}},
#     size: 0
#   }
```

Parameters without a matching clause are ignored.

## Mix tasks

| Task | What it does |
|---|---|
| `mix skeleton.elasticsearch.gen.migration NAME` | generates a migration (`--template create\|update\|drop`, `--prefix`) |
| `mix skeleton.elasticsearch.migrate` | runs the pending ones (`--prefix P`, `--quiet`) |
| `mix skeleton.elasticsearch.sync [Modules]` | runs the `sync_modules` |
| `mix skeleton.elasticsearch.reset` | **deletes** the indices and migrates again |
| `mix skeleton.elasticsearch.drop` | **deletes** the indices |

`reset` and `drop` do not ask for confirmation. Check the environment before running them.

## Claude Skill

The library ships with a [Claude Skill](https://github.com/skeleton-elixir/skeleton_elasticsearch/blob/main/skills/skeleton-elasticsearch-lib/SKILL.md) with
the installation, configuration and usage guide. At the root of your project, after
`mix deps.get`, create a symbolic link (it follows the dependency's updates):

```sh
mkdir -p .claude/skills
ln -s ../../deps/skeleton_elasticsearch/skills/skeleton-elasticsearch-lib .claude/skills/skeleton-elasticsearch-lib
```

Or copy it, if you prefer to version the content in your project:

```sh
mkdir -p .claude/skills
cp -R deps/skeleton_elasticsearch/skills/skeleton-elasticsearch-lib .claude/skills/
```

The skill is not in the version published on Hex yet: use the GitHub dependency.

## Development

The tests need local PostgreSQL and Elasticsearch (there is a
`docker-compose.yml`):

```sh
docker compose up -d
docker compose exec app mix test
```

`mix test` **deletes and recreates** the `skeleton_elasticsearch-*-test` indices on the
Elasticsearch configured by `ELASTICSEARCH_HOST`: use a local instance only.

To generate the documentation: `mix docs`.

## License

MIT. See [LICENSE](LICENSE).
