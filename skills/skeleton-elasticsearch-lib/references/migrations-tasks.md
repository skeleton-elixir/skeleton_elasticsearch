[English](migrations-tasks.md) | [Português (Brasil)](migrations-tasks.pt-BR.md)

# Migrations and mix tasks

## Layout

```
priv/elasticsearch/migrations/          # global indices: change/0
priv/elasticsearch/prefix_migrations/   # one index per tenant: change(prefix: prefix)
```

- Name: `<version>_<name>.exs`, with **a single** module per file.
- `change` returns `{:ok, _}` or `{:error, _}` (the return of `create_index`,
  `update_index` or `drop_index`).
- Applied versions are stored in the `schema_migrations` index (one per prefix).
- Only versions **greater than the last applied one** run. When merging branches,
  check that the timestamp has not fallen behind.
- Paths are relative to the current directory; `:priv` has no effect.

```elixir
# priv/elasticsearch/migrations/20260102000000_add_city_to_users.exs
defmodule App.Elasticsearch.Migrations.AddCityToUsers do
  import App.Elasticsearch

  def change do
    update_index("users", %{properties: %{city: %{type: "keyword"}}})
  end
end
```

```elixir
# priv/elasticsearch/prefix_migrations/20260103000000_create_tasks.exs
defmodule App.Elasticsearch.Migrations.CreateTasks do
  import App.Elasticsearch

  def change(prefix: prefix) do
    create_index("tasks", %{mappings: %{properties: %{title: %{type: "text"}}}}, prefix: prefix)
  end
end
```

Elasticsearch does not allow changing the type of an existing field. To do that,
create a new index (for example `users_v2`), synchronize it and switch to the new
name.

New tenant: add it to `prefixes/0` or run
`mix skeleton.elasticsearch.migrate --prefix tenant2`.

## Mix tasks

| Task | Arguments |
|---|---|
| `mix skeleton.elasticsearch.gen.migration NAME` | `-t`/`--template create\|update\|drop`, `--prefix` |
| `mix skeleton.elasticsearch.migrate` | `-p`/`--prefix P`, `-q`/`--quiet` |
| `mix skeleton.elasticsearch.sync [Modules]` | full names |
| `mix skeleton.elasticsearch.reset` | `--quiet`; **destructive** |
| `mix skeleton.elasticsearch.drop` | **destructive** |

They do not show up in `mix help`. All of them, except `gen.migration`, start the
application.

About the generator:

- the templates use the `"index"` index: change the name and the mapping;
- without `--template`, `change` is left empty and must be filled in;
- `--prefix` without `--template` generates `change/0`: replace it with `change(prefix: prefix)`;
- with more than one module in `elasticsearch_modules`, generation fails on the
  second one because of the repeated name.

## `migrate` output

Errors are printed, do **not** change the exit code and stop the remaining
migrations of that prefix. In CI and deploys, check the output (look for
`failed` and ` in default` / ` in <prefix>`) or verify the index with `get_index`.
`"Migrations already up in default"` is just a notice.

## Releases (without Mix)

Use `quiet: true` (without it, the "nothing to migrate" case depends on Mix) and
change into the application directory, since the paths are relative:

```elixir
# lib/app/release.ex
defmodule App.Release do
  def migrate_elasticsearch do
    {:ok, _} = Application.ensure_all_started(:app)

    File.cd!(Application.app_dir(:app), fn ->
      Skeleton.Elasticsearch.Migrate.run(quiet: true)
    end)
  end
end
```

```sh
bin/app eval "App.Release.migrate_elasticsearch()"
```

`File.cd!` changes the directory of the whole process: use it only in commands
such as `eval`, never while the application is serving requests. Test it in a
staging environment.
