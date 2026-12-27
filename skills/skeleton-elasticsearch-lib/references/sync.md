[English](sync.md) | [Português (Brasil)](sync.pt-BR.md)

# Synchronization

```elixir
App.Elasticsearch.sync(index, query, preload, id_field, fun, url_params \\ [], opts \\ [])
```

1. stores the start time;
2. reads batches with `limit`/`offset` (replacing the query's ones), applies the `preload`;
3. sends each batch by bulk, with `fun.(item)` plus `last_synced_at`;
4. pauses `:sync_interval` ms and repeats until an empty batch comes back;
5. if `:delete_outdated` (default `true`), deletes whatever has a `last_synced_at`
   earlier than the start.

| Option | Default |
|---|---|
| `:size` | `:sync_size` (500) |
| `:sync_interval` | `:sync_interval` (300 ms) |
| `:delete_outdated` | `true` |
| `:repo` | `:repo` from the configuration |

The whole `opts` also goes to `repo.all/2` (so `prefix:` also selects the
PostgreSQL schema) and to `bulk`.

## ⚠️ Precautions that avoid data loss

1. **`prefix:`, `namespace:` or `suffix:` in `opts`:** the cleanup ignores these
   options and deletes documents from the configured index. Use
   `delete_outdated: false`.
2. **Filtered query:** everything outside the filter is deleted. Use `delete_outdated: false`.
3. **Per-item bulk failures** (incompatible mapping, for example) are not
   detected; the cleanup may delete the old version of the rejected document.
4. **Documents written during the sync** with `save_document` have no
   `last_synced_at` and are not deleted by the cleanup.
5. Without a stable `order_by`, offset pagination may skip records, which are then
   deleted. Order by immutable columns, with the id last. Deletions in the
   database during the sync also shift the offset.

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
mix skeleton.elasticsearch.sync                  # all
mix skeleton.elasticsearch.sync App.UserIndex    # only this one (full name)
```

A failed bulk request raises `MatchError` and stops the run.
