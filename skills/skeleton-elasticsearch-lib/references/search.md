[English](search.md) | [Português (Brasil)](search.pt-BR.md)

# Search modules

## Generated functions

| Function | Does |
|---|---|
| `search(params, opts \\ [])` | builds and runs; returns the response body |
| `build_query(params, opts \\ [])` | only builds the map |
| `search_from_query(query)` | runs a ready-made map (does not accept `opts`) |
| `add_query(query, new_query)` | merges clauses |
| `config()` | client configuration |

`opts`: `:size`, `:from`, `:namespace`, `:prefix`, `:suffix`.

```elixir
App.UserSearch.search(%{name: "Ana"}, prefix: "tenant1", size: 10)

query = App.UserSearch.build_query(%{name: "Ana"}, size: 10)
App.UserSearch.search_from_query(Map.put(query, :track_total_hits, true))
```

## Callbacks

| Callback | Called |
|---|---|
| `start_query(params)` | initial query of the module (default `%{}`) |
| `filter_by(query, {key, value}, params)` | once per parameter |
| `sort_by(query, name, params)` | once per item of `params["sort_by"]` |
| `aggs_by(query, name, params)` | once per item of `params["aggs_by"]` |

- Keys and names arrive as **strings**, even if you pass atoms.
- Whatever has no clause is ignored (do not write a catch-all yourself).
- Keep the clauses of each callback together in the module.
- `sort_by` and `aggs_by` receive **lists**.
- The order between filters is not guaranteed; the order of the `sort_by` list is respected.

## Build order

1. `:start_query` from the configuration, merged (at the top level) with `start_query/1`;
2. filters;
3. sorts;
4. `:size` and `:from` from `opts`;
5. aggregations;
6. `function_score` adjustment.

## `add_query`

Lists are concatenated, maps are merged recursively and other values are
replaced. Both sides of the same key must have the same shape: do not mix
`must: %{...}` with `must: [...]`. Always use lists.

## Mandatory scope and pagination

```elixir
# lib/app/products/product_search.ex
defmodule App.ProductSearch do
  use App.Search, index: "products"

  def start_query(_params) do
    %{query: %{bool: %{filter: [%{term: %{active: true}}]}}}
  end

  def filter_by(query, {"term", term}, _params) do
    add_query(query, %{query: %{bool: %{must: [%{match: %{name: term}}]}}})
  end

  def sort_by(query, "random", %{"seed" => seed}) do
    add_query(query, %{query: %{function_score: %{random_score: %{seed: seed, field: "_seq_no"}}}})
  end
end
```

```elixir
App.ProductSearch.build_query(%{term: "table", seed: "1", sort_by: ["random"]})
#=> %{query: %{function_score: %{
#     query: %{bool: %{filter: [...], must: [...]}},
#     random_score: %{seed: "1", field: "_seq_no"}
#   }}}
```

(if `:start_query` is configured, its keys also show up)

When receiving parameters from a request, pick the accepted keys and limit the
page size:

```elixir
params = Map.take(conn.params, ["term", "sort_by"])
App.ProductSearch.search(params, size: 20, from: 0)
```

`from` + `size` above 10,000 is rejected by Elasticsearch by default; for that,
use `search_after` on a map built with `build_query`.

## Reading the result

```elixir
result = App.UserSearch.search(%{aggs_by: ["email"]}, size: 20)

ids = Enum.map(result["hits"]["hits"], & &1["_id"])
total = result["hits"]["total"]["value"]
buckets = result["aggregations"]["emails"]["buckets"]
```

On ES 8+ you cannot aggregate by `_id`: aggregate by a `keyword` field.
