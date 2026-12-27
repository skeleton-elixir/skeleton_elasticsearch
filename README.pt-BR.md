[English](README.md) | [Português (Brasil)](README.pt-BR.md)

# Skeleton Elasticsearch

Biblioteca Elixir sobre o [Elastix](https://hexdocs.pm/elastix) para trabalhar com o Elasticsearch (7, 8 e 9):

- operações em índices e documentos, com nomes por namespace, prefixo (tenant) e sufixo (ambiente);
- sincronização em lotes a partir de queries Ecto;
- buscas compostas a partir de parâmetros;
- migrations e mix tasks.

## Instalação

```elixir
# mix.exs
def deps do
  [
    {:skeleton_elasticsearch, "~> 1.2"}
  ]
end
```

> O suporte ao Elasticsearch 8 e 9 ainda não está em uma versão publicada no Hex
> (a 1.2.9 é anterior a ele). Para usá-lo, aponte para o repositório:
>
> ```elixir
> {:skeleton_elasticsearch, github: "skeleton-elixir/skeleton_elasticsearch"}
> ```

## Configuração

```elixir
# config/config.exs
import Config

# Opcional: tempos limite das requisições HTTP.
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

A lista completa de opções está em `Skeleton.Elasticsearch.Config`.

```elixir
# lib/app/elasticsearch.ex
defmodule App.Elasticsearch do
  use Skeleton.Elasticsearch, otp_app: :app

  # Opcional: tenants que recebem as migrations de `prefix_migrations`.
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

## Nomes de índice

O nome curto usado no código é expandido para `namespace-prefix-index-suffix`,
omitindo o que não estiver definido:

```elixir
App.Elasticsearch.index_name("users")                    #=> "app-users-dev"
App.Elasticsearch.index_name("users", prefix: "tenant1") #=> "app-tenant1-users-dev"
```

## Criando o índice (migrations)

```sh
mix skeleton.elasticsearch.gen.migration create_users --template create
```

Edite o arquivo gerado em `priv/elasticsearch/migrations`:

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

`change` deve retornar `{:ok, _}` ou `{:error, _}`. O campo `last_synced_at` é
acrescentado ao mapping automaticamente. Detalhes em `Skeleton.Elasticsearch.Migrate`.

## Indexação

```elixir
# lib/app/accounts/user_index.ex
defmodule App.UserIndex do
  import App.Elasticsearch
  import Ecto.Query

  alias App.Accounts.User

  @index "users"
  @preload []

  # Documento enviado ao Elasticsearch.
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

  # Reindexa os registros em lotes e remove do índice o que ficou para trás.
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

Para sincronizar apenas parte dos registros, **desligue a remoção dos
desatualizados**; do contrário, o que ficar fora da query é apagado do índice:

```elixir
App.Elasticsearch.sync("users", query, [], :id, &App.UserIndex.build/1, [],
  delete_outdated: false
)
```

A remoção também ignora `:prefix`, `:namespace` e `:suffix` passados em `opts`:
ao usá-los, passe `delete_outdated: false`.

## Busca

```elixir
# lib/app/accounts/user_search.ex
defmodule App.UserSearch do
  use App.Search, index: "users"

  # Filtros: recebem {"chave", valor} para cada parâmetro.
  def filter_by(query, {"id", id}, _params) do
    add_query(query, %{query: %{bool: %{must: [%{term: %{_id: id}}]}}})
  end

  def filter_by(query, {"name", name}, _params) do
    add_query(query, %{query: %{bool: %{must: [%{match: %{name: name}}]}}})
  end

  # Ordenação: um item de `sort_by` por vez.
  def sort_by(query, "inserted_at_desc", _params) do
    add_query(query, %{sort: [%{inserted_at: "desc"}]})
  end

  # Agregações: um item de `aggs_by` por vez.
  def aggs_by(query, "email", _params) do
    add_query(query, %{aggs: %{emails: %{terms: %{size: 10, field: "email"}}}})
  end
end
```

```elixir
App.UserSearch.search(%{name: "Ana", sort_by: ["inserted_at_desc"]}, from: 0, size: 20)
#=> corpo da resposta do Elasticsearch: %{"hits" => %{"hits" => [...]}, ...}

App.UserSearch.build_query(%{name: "Ana", aggs_by: ["email"]}, size: 0)
#=> %{
#     query: %{bool: %{must: [%{match: %{name: "Ana"}}]}},
#     aggs: %{emails: %{terms: %{size: 10, field: "email"}}},
#     size: 0
#   }
```

Parâmetros sem cláusula correspondente são ignorados.

## Mix tasks

| Task | O que faz |
|---|---|
| `mix skeleton.elasticsearch.gen.migration NOME` | gera uma migration (`--template create\|update\|drop`, `--prefix`) |
| `mix skeleton.elasticsearch.migrate` | executa as pendentes (`--prefix P`, `--quiet`) |
| `mix skeleton.elasticsearch.sync [Módulos]` | executa os `sync_modules` |
| `mix skeleton.elasticsearch.reset` | **apaga** os índices e migra de novo |
| `mix skeleton.elasticsearch.drop` | **apaga** os índices |

`reset` e `drop` não pedem confirmação. Confira o ambiente antes de executar.

## Skill para o Claude

A biblioteca traz uma [Claude Skill](https://github.com/skeleton-elixir/skeleton_elasticsearch/blob/main/skills/skeleton-elasticsearch-lib/SKILL.pt-BR.md) com
o guia de instalação, configuração e uso. Na raiz do seu projeto, depois do
`mix deps.get`, crie um link simbólico (acompanha as atualizações da dependência):

```sh
mkdir -p .claude/skills
ln -s ../../deps/skeleton_elasticsearch/skills/skeleton-elasticsearch-lib .claude/skills/skeleton-elasticsearch-lib
```

Ou copie, se preferir versionar o conteúdo no projeto:

```sh
mkdir -p .claude/skills
cp -R deps/skeleton_elasticsearch/skills/skeleton-elasticsearch-lib .claude/skills/
```

A skill ainda não está na versão publicada no Hex: use a dependência pelo GitHub.

## Desenvolvimento

Os testes precisam de PostgreSQL e Elasticsearch locais (há um
`docker-compose.yml`):

```sh
docker compose up -d
docker compose exec app mix test
```

`mix test` **apaga e recria** os índices `skeleton_elasticsearch-*-test` do
Elasticsearch configurado por `ELASTICSEARCH_HOST`: use apenas uma instância local.

Para gerar a documentação: `mix docs`.

## Licença

MIT. Veja [LICENSE](LICENSE).
