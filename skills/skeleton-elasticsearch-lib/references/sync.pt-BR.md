[English](sync.md) | [Português (Brasil)](sync.pt-BR.md)

# Sincronização

```elixir
App.Elasticsearch.sync(index, query, preload, id_field, fun, url_params \\ [], opts \\ [])
```

1. guarda o horário de início;
2. lê lotes com `limit`/`offset` (substituem os da query), aplica o `preload`;
3. envia cada lote por bulk, com `fun.(item)` mais `last_synced_at`;
4. pausa `:sync_interval` ms e repete até vir um lote vazio;
5. se `:delete_outdated` (padrão `true`), apaga o que tem `last_synced_at`
   anterior ao início.

| Opção | Padrão |
|---|---|
| `:size` | `:sync_size` (500) |
| `:sync_interval` | `:sync_interval` (300 ms) |
| `:delete_outdated` | `true` |
| `:repo` | `:repo` da configuração |

`opts` inteira também vai para `repo.all/2` (assim `prefix:` escolhe também o
schema do PostgreSQL) e para o `bulk`.

## ⚠️ Cuidados que evitam perda de dados

1. **`prefix:`, `namespace:` ou `suffix:` em `opts`:** a limpeza ignora essas
   opções e apaga documentos do índice da configuração. Use
   `delete_outdated: false`.
2. **Query filtrada:** tudo fora do filtro é apagado. Use `delete_outdated: false`.
3. **Falhas por item no bulk** (mapping incompatível, por exemplo) não são
   detectadas; a limpeza pode apagar a versão antiga do documento rejeitado.
4. **Documentos gravados durante o sync** com `save_document` não têm
   `last_synced_at` e não são apagados pela limpeza.
5. Sem `order_by` estável, a paginação por offset pode pular registros, que então
   são apagados. Ordene por colunas imutáveis, com o id no final. Exclusões no
   banco durante o sync também deslocam o offset.

## Multi-tenant

```elixir
# lib/app/accounts/user_tenant_sync.ex
defmodule App.UserTenantSync do
  import Ecto.Query

  def sync(tenants) do
    query = from(u in App.Accounts.User, order_by: [u.inserted_at, u.id])

    Enum.each(tenants, fn tenant ->
      :ok =
        App.Elasticsearch.sync("users", query, [], :id, &App.UserIndex.build/1, [],
          prefix: tenant,
          delete_outdated: false
        )
    end)
  end
end
```

## Incremental

```elixir
since = DateTime.add(DateTime.utc_now(), -3600, :second)

query =
  from(u in App.Accounts.User,
    where: u.updated_at >= ^since,
    order_by: [u.updated_at, u.id]
  )

App.Elasticsearch.sync("users", query, [], :id, &App.UserIndex.build/1, [],
  delete_outdated: false
)
```

## `sync_modules`

```elixir
config :app, App.Elasticsearch,
  sync_modules: [{App.UserIndex, :sync, []}]
```

```sh
mix skeleton.elasticsearch.sync                  # todos
mix skeleton.elasticsearch.sync App.UserIndex    # só esse (nome completo)
```

Falha de requisição no bulk levanta `MatchError` e interrompe a execução.
