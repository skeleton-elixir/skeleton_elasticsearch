[English](testing-troubleshooting.md) | [Português (Brasil)](testing-troubleshooting.pt-BR.md)

# Testing and troubleshooting

## Test configuration

```elixir
# config/test.exs
config :app, App.Elasticsearch,
  url: "http://localhost:9200",
  suffix: :test,
  refresh: true
```

`refresh: true` makes writes visible to the next search. Point the tests only at a
**local, disposable** Elasticsearch.

```sh
docker run --rm -d --name es-test -p 9200:9200 \
  -e discovery.type=single-node -e xpack.security.enabled=false \
  docker.elastic.co/elasticsearch/elasticsearch:8.17.0
```

If port 9200 is already taken, do not reuse the instance without knowing what is
in it: use another port.

```elixir
# mix.exs
defp aliases do
  [test: ["ecto.create --quiet", "ecto.migrate --quiet", "skeleton.elasticsearch.reset --quiet", "test"]]
end
```

```elixir
# test/support/search_case.ex
defmodule App.SearchCase do
  use ExUnit.CaseTemplate

  setup tags do
    pid = Ecto.Adapters.SQL.Sandbox.start_owner!(App.Repo, shared: not tags[:async])
    on_exit(fn -> Ecto.Adapters.SQL.Sandbox.stop_owner(pid) end)

    {:ok, _} = App.Elasticsearch.truncate_index("*")
    :ok
  end
end
```

```elixir
# test/app/accounts/user_search_test.exs
defmodule App.UserSearchTest do
  use App.SearchCase, async: false

  test "searches by name" do
    {:ok, _} = App.Elasticsearch.save_document("users", "1", %{name: "Ana"})

    assert [%{"_id" => "1"}] = App.UserSearch.search(%{name: "Ana"})["hits"]["hits"]
  end
end
```

Use `async: false`: the indices are shared.

Testing query building does not require Elasticsearch:

```elixir
assert %{size: 5} = App.UserSearch.build_query(%{}, size: 5)
```

## Common problems

| Symptom | Cause and fix |
|---|---|
| Documents disappeared after `sync` | see [sync.md](sync.md): `prefix:` in `opts` or a filtered query |
| `raise("OTP App required")`, `"Index required"`, `"Elasticsearch required"` | missing option in `use` |
| `MatchError` in `get_app_name` | `config :app, elasticsearch_modules: [...]` is missing, or the application was not loaded |
| `FunctionClauseError` in `RuntimeError.exception/1` | `search` without a connection, or an error in `count`: check the `:url` and the cluster; reproduce with `get_index` to see the error |
| `RuntimeError` in `search` | query rejected; the message carries the Elasticsearch error |
| `index_not_found_exception` / `no such index` | migration not run, or a different `suffix`/`prefix` |
| `resource_already_exists_exception` | index already created |
| `strict_dynamic_mapping_exception` or a field that is not searchable | field not in the mapping |
| `ArgumentError` in `create_index` | `mappings` is missing from the body |
| `"Migrations already up in default"` | nothing pending |
| Migration does not run | version lower than the last applied one |
| `"... raise/1 and reraise/2 expect ..."` in `migrate` | the migration returned `{:error, map}`; the error is inside the message |
| `UndefinedFunctionError` for `change/1` | prefix migration defined as `change/0` |
| A just-saved document does not show up | missing refresh (`refresh: true` in tests or `refresh(index, force: true)`) |
| Timeout | adjust `config :elastix, httpoison_options:` or reduce `:sync_size` |
| Authentication error | use Elastix `custom_headers` (see SKILL.md) |

## Debugging

```elixir
App.Elasticsearch.config()
App.Elasticsearch.index_name("users")
App.Elasticsearch.get_index("users")
App.Elasticsearch.count("users", %{query: %{match_all: %{}}})
App.UserSearch.build_query(%{name: "Ana"}) |> IO.inspect()
```
