[English](search.md) | [Português (Brasil)](search.pt-BR.md)

# Módulos de busca

## Funções geradas

| Função | Faz |
|---|---|
| `search(params, opts \\ [])` | monta e executa; devolve o corpo da resposta |
| `build_query(params, opts \\ [])` | só monta o mapa |
| `search_from_query(query)` | executa um mapa pronto (não aceita `opts`) |
| `add_query(query, new_query)` | mescla cláusulas |
| `config()` | configuração do cliente |

`opts`: `:size`, `:from`, `:namespace`, `:prefix`, `:suffix`.

```elixir
App.UserSearch.search(%{name: "Ana"}, prefix: "tenant1", size: 10)

query = App.UserSearch.build_query(%{name: "Ana"}, size: 10)
App.UserSearch.search_from_query(Map.put(query, :track_total_hits, true))
```

## Callbacks

| Callback | Chamada |
|---|---|
| `start_query(params)` | query inicial do módulo (padrão `%{}`) |
| `filter_by(query, {chave, valor}, params)` | uma vez por parâmetro |
| `sort_by(query, nome, params)` | uma vez por item de `params["sort_by"]` |
| `aggs_by(query, nome, params)` | uma vez por item de `params["aggs_by"]` |

- Chaves e nomes chegam como **strings**, mesmo que você passe átomos.
- O que não tiver cláusula é ignorado (não crie você um "pega-tudo").
- Mantenha as cláusulas de cada callback juntas no módulo.
- `sort_by` e `aggs_by` recebem **listas**.
- A ordem entre filtros não é garantida; a ordem da lista `sort_by` é respeitada.

## Ordem de montagem

1. `:start_query` da configuração, mesclada (no primeiro nível) com `start_query/1`;
2. filtros;
3. ordenações;
4. `:size` e `:from` de `opts`;
5. agregações;
6. ajuste de `function_score`.

## `add_query`

Listas são concatenadas, mapas são mesclados recursivamente e outros valores são
substituídos. Os dois lados de uma mesma chave precisam ter o mesmo formato: não
misture `must: %{...}` com `must: [...]`. Use sempre listas.

## Escopo obrigatório e paginação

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
App.ProductSearch.build_query(%{term: "mesa", seed: "1", sort_by: ["random"]})
#=> %{query: %{function_score: %{
#     query: %{bool: %{filter: [...], must: [...]}},
#     random_score: %{seed: "1", field: "_seq_no"}
#   }}}
```

(se `:start_query` estiver configurada, as chaves dela também aparecem)

Ao receber parâmetros de uma requisição, escolha as chaves aceitas e limite o
tamanho da página:

```elixir
params = Map.take(conn.params, ["term", "sort_by"])
App.ProductSearch.search(params, size: 20, from: 0)
```

`from` + `size` acima de 10.000 é recusado pelo Elasticsearch por padrão; para
isso use `search_after` em um mapa montado com `build_query`.

## Lendo o resultado

```elixir
result = App.UserSearch.search(%{aggs_by: ["email"]}, size: 20)

ids = Enum.map(result["hits"]["hits"], & &1["_id"])
total = result["hits"]["total"]["value"]
buckets = result["aggregations"]["emails"]["buckets"]
```

No ES 8+ não é possível agregar por `_id`: agregue por um campo `keyword`.
