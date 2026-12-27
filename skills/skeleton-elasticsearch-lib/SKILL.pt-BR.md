[English](SKILL.md) | [Português (Brasil)](SKILL.pt-BR.md)

# skeleton_elasticsearch

> Guia completo da biblioteca Elixir skeleton_elasticsearch (Skeleton.Elasticsearch), com instalação, configuração, módulos de índice e de busca, migrations de Elasticsearch, sincronização com Ecto, mix tasks, testes e solução de problemas. Use SEMPRE que o projeto tiver skeleton_elasticsearch nas dependências e o pedido envolver Elasticsearch, indexação, reindexação, sync, busca, filtros, ordenação, agregações ou migrations de índice; quando aparecerem `use Skeleton.Elasticsearch`, `Skeleton.Elasticsearch.Search`, `mix skeleton.elasticsearch.*` ou `elasticsearch_modules`; ou quando o usuário disser "instala skeleton elasticsearch", "configura o elasticsearch", "cria um índice", "cria uma busca" ou "sincroniza o índice".

Biblioteca Elixir sobre o [Elastix](https://hexdocs.pm/elastix) para Elasticsearch 7, 8 e 9.

## ⚠️ ATENÇÃO: o `sync` pode apagar documentos

Quando `sync` recebe `prefix:`, `namespace:` ou `suffix:` em `opts`, os documentos
são gravados no índice informado, **mas a limpeza dos desatualizados roda no
índice da configuração** (sem essas opções) e apaga o que houver lá.

**Nunca faça** isto:

```elixir
App.Elasticsearch.sync("users", query, [], :id, &App.UserIndex.build/1, [], prefix: "tenant1")
```

**Faça** assim (limpando depois o índice certo, se precisar):

```elixir
started_at = DateTime.utc_now()

:ok =
  App.Elasticsearch.sync("users", query, [], :id, &App.UserIndex.build/1, [],
    prefix: "tenant1",
    delete_outdated: false
  )

{:ok, _} = App.Elasticsearch.delete_outdated_documents("users", started_at, [], prefix: "tenant1")
```

A limpeza manual só é segura se a query trouxer **todos** os registros daquele
índice e nenhum item tiver falhado no bulk. Na dúvida, não limpe. Do mesmo modo,
toda query **filtrada** precisa de `delete_outdated: false`. Detalhes em
[references/sync.pt-BR.md](references/sync.pt-BR.md).

## Referências

| Arquivo | Quando ler |
|---|---|
| [references/api.pt-BR.md](references/api.pt-BR.md) | todas as funções, macros e opções |
| [references/search.pt-BR.md](references/search.pt-BR.md) | módulos de busca |
| [references/sync.pt-BR.md](references/sync.pt-BR.md) | indexação e sincronização |
| [references/migrations-tasks.pt-BR.md](references/migrations-tasks.pt-BR.md) | migrations, mix tasks e releases |
| [references/testing-troubleshooting.pt-BR.md](references/testing-troubleshooting.pt-BR.md) | testes e erros comuns |

## 1. Instalação

```elixir
# mix.exs
{:skeleton_elasticsearch, "~> 1.2"}
```

A versão 1.2.9 do Hex **não** tem o suporte a Elasticsearch 8 e 9. Para eles,
use o repositório (de preferência fixando um `ref:`):

```elixir
{:skeleton_elasticsearch, github: "skeleton-elixir/skeleton_elasticsearch"}
```

```sh
mix deps.get
```

## 2. Configuração

```elixir
# config/config.exs
config :app, elasticsearch_modules: [App.Elasticsearch]

config :app, App.Elasticsearch,
  url: "http://localhost:9200",
  repo: App.Repo,
  namespace: :app,
  sync_modules: [{App.UserIndex, :sync, []}]

# Tempos limite HTTP (opcional)
config :elastix, httpoison_options: [timeout: 300_000, recv_timeout: 300_000]

# config/dev.exs
config :app, App.Elasticsearch, suffix: :dev

# config/test.exs
config :app, App.Elasticsearch, suffix: :test, refresh: true
```

A configuração é lida a cada chamada, então `config/runtime.exs` funciona:

```elixir
# config/runtime.exs
config :app, App.Elasticsearch, url: System.fetch_env!("ELASTICSEARCH_URL")
```

Defina sempre um `suffix` por ambiente quando o cluster for compartilhado: `reset`
e `drop` apagam `namespace-*` (mais o suffix).

Autenticação e cabeçalhos são assunto do Elastix. Para cabeçalhos próprios use
`config :elastix, custom_headers: {Modulo, :funcao, []}`; a função recebe um mapa
com `:method`, `:headers`, `:url` e `:body` (mais os args) e devolve a lista de
cabeçalhos:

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

## 3. Módulo cliente

```elixir
# lib/app/elasticsearch.ex
defmodule App.Elasticsearch do
  use Skeleton.Elasticsearch, otp_app: :app

  # Opcional: tenants que recebem as migrations de `prefix_migrations`.
  def prefixes, do: []
end
```

Nomes de índice: `namespace-prefix-index-suffix`, sem as partes `nil`.
`"users"` vira `app-users-dev`; com `prefix: "tenant1"`, `app-tenant1-users-dev`.
Passe sempre o nome curto.

## 4. Primeiro índice

```sh
mix skeleton.elasticsearch.gen.migration create_users --template create
# edite o arquivo gerado em priv/elasticsearch/migrations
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

## 5. Indexação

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

Use como id de documento somente valores gerados pelo servidor (chaves primárias).
Indexe mapas simples, só com os campos do mapping, e não a struct do Ecto.

A biblioteca não observa o banco: chame `create`, `update` e `delete` depois de
cada gravação bem-sucedida e trate o retorno, pois uma falha devolve
`{:error, erro}` sem levantar exceção.

## 6. Busca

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

## Regras rápidas

- `search` e `count` devolvem o corpo da resposta e levantam exceção em erro; as
  demais operações devolvem `{:ok, corpo}` ou `{:error, erro}`.
- `save_document` e `create_document` **sobrescrevem** documentos existentes.
- `update_document` é parcial.
- `reset` e `drop` apagam índices sem pedir confirmação.
- `migrate` termina com sucesso mesmo quando uma migration falha: leia a saída.
