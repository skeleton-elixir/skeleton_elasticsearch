[English](testing-troubleshooting.md) | [Português (Brasil)](testing-troubleshooting.pt-BR.md)

# Testes e solução de problemas

## Configuração de teste

```elixir
# config/test.exs
config :app, App.Elasticsearch,
  url: "http://localhost:9200",
  suffix: :test,
  refresh: true
```

`refresh: true` torna as escritas visíveis para a busca seguinte. Aponte os testes
somente para um Elasticsearch **local e descartável**.

```sh
docker run --rm -d --name es-test -p 9200:9200 \
  -e discovery.type=single-node -e xpack.security.enabled=false \
  docker.elastic.co/elasticsearch/elasticsearch:8.17.0
```

Se a porta 9200 já estiver ocupada, não reaproveite a instância sem saber o que há
nela: use outra porta.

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

  test "busca por nome" do
    {:ok, _} = App.Elasticsearch.save_document("users", "1", %{name: "Ana"})

    assert [%{"_id" => "1"}] = App.UserSearch.search(%{name: "Ana"})["hits"]["hits"]
  end
end
```

Use `async: false`: os índices são compartilhados.

Para testar a montagem da query não é preciso Elasticsearch:

```elixir
assert %{size: 5} = App.UserSearch.build_query(%{}, size: 5)
```

## Problemas comuns

| Sintoma | Causa e solução |
|---|---|
| Documentos sumiram depois do `sync` | ver [sync.pt-BR.md](sync.pt-BR.md): `prefix:` em `opts` ou query filtrada |
| `raise("OTP App required")`, `"Index required"`, `"Elasticsearch required"` | opção faltando no `use` |
| `MatchError` em `get_app_name` | falta `config :app, elasticsearch_modules: [...]`, ou a aplicação não foi carregada |
| `FunctionClauseError` em `RuntimeError.exception/1` | `search` sem conexão, ou erro em `count`: confira a `:url` e o cluster; reproduza com `get_index` para ver o erro |
| `RuntimeError` em `search` | query recusada; a mensagem traz o erro do Elasticsearch |
| `index_not_found_exception` / `no such index` | migration não executada, ou `suffix`/`prefix` diferente |
| `resource_already_exists_exception` | índice já criado |
| `strict_dynamic_mapping_exception` ou campo que não é buscável | campo fora do mapping |
| `ArgumentError` em `create_index` | falta `mappings` no corpo |
| `"Migrations already up in default"` | nada pendente |
| Migration não roda | versão menor que a última aplicada |
| `"... raise/1 and reraise/2 expect ..."` no `migrate` | a migration devolveu `{:error, mapa}`; o erro está dentro da mensagem |
| `UndefinedFunctionError` de `change/1` | migration de prefixo definida como `change/0` |
| Documento recém-salvo não aparece | falta *refresh* (`refresh: true` em teste ou `refresh(index, force: true)`) |
| Timeout | ajuste `config :elastix, httpoison_options:` ou reduza `:sync_size` |
| Erro de autenticação | use `custom_headers` do Elastix (ver [SKILL.pt-BR.md](../SKILL.pt-BR.md)) |

## Depuração

```elixir
App.Elasticsearch.config()
App.Elasticsearch.index_name("users")
App.Elasticsearch.get_index("users")
App.Elasticsearch.count("users", %{query: %{match_all: %{}}})
App.UserSearch.build_query(%{name: "Ana"}) |> IO.inspect()
```
