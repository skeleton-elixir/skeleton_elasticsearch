[English](migrations-tasks.md) | [Português (Brasil)](migrations-tasks.pt-BR.md)

# Migrations e mix tasks

## Estrutura

```
priv/elasticsearch/migrations/          # índices globais: change/0
priv/elasticsearch/prefix_migrations/   # um índice por tenant: change(prefix: prefix)
```

- Nome: `<versão>_<nome>.exs`, com **um único** módulo por arquivo.
- `change` devolve `{:ok, _}` ou `{:error, _}` (o retorno de `create_index`,
  `update_index` ou `drop_index`).
- As versões aplicadas ficam no índice `schema_migrations` (um por prefixo).
- Só rodam versões **maiores que a última** aplicada. Ao integrar branches,
  confira se o timestamp não ficou para trás.
- Os caminhos são relativos ao diretório atual; `:priv` não tem efeito.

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

O Elasticsearch não permite mudar o tipo de um campo existente. Para isso, crie
um índice novo (por exemplo `users_v2`), sincronize e passe a usar o novo nome.

Novo tenant: inclua-o em `prefixes/0` ou rode
`mix skeleton.elasticsearch.migrate --prefix tenant2`.

## Mix tasks

| Task | Argumentos |
|---|---|
| `mix skeleton.elasticsearch.gen.migration NOME` | `-t`/`--template create\|update\|drop`, `--prefix` |
| `mix skeleton.elasticsearch.migrate` | `-p`/`--prefix P`, `-q`/`--quiet` |
| `mix skeleton.elasticsearch.sync [Módulos]` | nomes completos |
| `mix skeleton.elasticsearch.reset` | `--quiet`; **destrutivo** |
| `mix skeleton.elasticsearch.drop` | **destrutivo** |

Elas não aparecem em `mix help`. Todas, menos `gen.migration`, iniciam a aplicação.

Sobre o gerador:

- os templates usam o índice `"index"`: troque o nome e o mapping;
- sem `--template`, o `change` sai vazio e precisa ser preenchido;
- `--prefix` sem `--template` gera `change/0`: troque por `change(prefix: prefix)`;
- com mais de um módulo em `elasticsearch_modules`, a geração falha no segundo
  por nome repetido.

## Saída do `migrate`

Erros são impressos, **não** alteram o código de saída e interrompem as demais
migrations daquele prefixo. Em CI e deploy, confira a saída (procure por
`failed` e ` in default` / ` in <prefixo>`) ou verifique o índice com `get_index`.
`"Migrations already up in default"` é apenas um aviso.

## Releases (sem Mix)

Use `quiet: true` (sem ele, o caso "nada a migrar" depende do Mix) e entre no
diretório da aplicação, pois os caminhos são relativos:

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

`File.cd!` muda o diretório do processo inteiro: use só em comandos como `eval`,
nunca com a aplicação atendendo requisições. Teste em um ambiente de homologação.
