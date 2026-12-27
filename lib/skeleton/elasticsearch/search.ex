defmodule Skeleton.Elasticsearch.Search do
  @moduledoc """
  Builds Elasticsearch queries from parameters, composing one clause per filter,
  sort or aggregation.

      defmodule App.UserSearch do
        use Skeleton.Elasticsearch.Search,
          otp_app: :app,
          elasticsearch: App.Elasticsearch,
          index: "users"

        def filter_by(query, {"name", name}, _params) do
          add_query(query, %{query: %{bool: %{must: [%{match: %{name: name}}]}}})
        end

        def sort_by(query, "newest", _params) do
          add_query(query, %{sort: [%{inserted_at: "desc"}]})
        end

        def aggs_by(query, "email", _params) do
          add_query(query, %{aggs: %{emails: %{terms: %{field: "email"}}}})
        end
      end

      App.UserSearch.search(%{name: "Ana", sort_by: ["newest"]}, size: 20)

  ## Callbacks

    * `filter_by(query, {key, value}, params)` - called once per parameter
    * `sort_by(query, name, params)` - once per item of `params["sort_by"]`
    * `aggs_by(query, name, params)` - once per item of `params["aggs_by"]`
    * `start_query(params)` - initial query (default `%{}`), merged over the
      `:start_query` from the configuration

  The keys of `params` and the sort and aggregation names arrive as **strings**.
  Unhandled clauses are ignored.

  ## Generated functions

  `search/2`, `build_query/2`, `search_from_query/1`, `add_query/2` and `config/0`.

  ## `function_score`

  If the built query has `query.function_score`, the other clauses of `query` are
  moved into `query.function_score.query`.
  """

  alias Skeleton.Elasticsearch.Config, as: Config

  defmacro __using__(opts) do
    alias Skeleton.Elasticsearch.{Search, Config}

    quote do
      @otp_app unquote(opts[:otp_app]) || raise("OTP App required")
      @elasticsearch unquote(opts[:elasticsearch]) || raise("Elasticsearch required")
      @index unquote(opts[:index]) || raise("Index required")
      @module __MODULE__

      def config, do: Config.get_module_config(@otp_app, @elasticsearch)

      def add_query(query, new_query), do: Search.add_query(query, new_query)

      def build_query(params, opts \\ []),
        do: Search.build_query(config(), @module, params, opts)

      def search(params, opts \\ []),
        do: Search.search(config(), @elasticsearch, @module, @index, params, opts)

      def search_from_query(query), do: @elasticsearch.search(@index, query)

      def start_query(_params), do: %{}

      defoverridable start_query: 1

      @before_compile Skeleton.Elasticsearch.Search
    end
  end

  # The catch-all clauses are appended at the end of the module, after the user's ones.
  defmacro __before_compile__(_) do
    quote do
      def filter_by(query, _, _params), do: query
      def sort_by(query, _, _params), do: query
      def aggs_by(query, _, _params), do: query
    end
  end

  # All

  @doc """
  Builds the query with `build_query/4` and runs it on `index`, returning the
  response body. `opts` accepts `:size`, `:from`, `:namespace`, `:prefix` and `:suffix`.
  """
  @spec search(keyword(), module(), module(), String.t(), Enumerable.t(), keyword()) :: term()
  def search(config, elasticsearch, module, index, params, opts) do
    query = build_query(config, module, params, opts)
    elasticsearch.search(index, query, opts)
  end

  # Add query

  @doc """
  Merges `new_query` into `query`: lists are concatenated, maps are merged
  recursively and other values are replaced.

      iex> Skeleton.Elasticsearch.Search.add_query(
      ...>   %{size: 10, sort: [%{name: "asc"}]},
      ...>   %{size: 5, sort: [%{inserted_at: "desc"}]}
      ...> )
      %{size: 5, sort: [%{name: "asc"}, %{inserted_at: "desc"}]}
  """
  @spec add_query(map(), map()) :: map()
  def add_query(query, new_query) do
    Map.merge(query, new_query, fn _k, v1, v2 ->
      cond do
        is_list(v2) -> v1 ++ v2
        is_map(v2) -> add_query(v1, v2)
        true -> v2
      end
    end)
  end

  # Build Query

  @doc """
  Builds, without running, the query for `params` using the callbacks of `module`.
  `opts[:size]` and `opts[:from]` control pagination.

      App.UserSearch.build_query(%{name: "Ana"}, from: 10, size: 5)
      #=> %{query: %{bool: %{must: [%{match: %{name: "Ana"}}]}}, from: 10, size: 5}
  """
  @spec build_query(keyword(), module(), Enumerable.t(), keyword()) :: map()
  def build_query(config, module, params, opts) do
    params = stringfy_map(params)

    config
    |> Config.start_query()
    |> Map.merge(module.start_query(params))
    |> build_filters(module, params)
    |> build_sorts(config, module, params)
    |> build_size(opts)
    |> build_from(opts)
    |> build_aggs(config, module, params)
    |> build_function_score()
  end

  # Build filters

  defp build_filters(query, module, params) do
    Enum.reduce(params, query, fn {k, v}, search ->
      apply(module, :filter_by, [search, {to_string(k), v}, params])
    end)
  end

  # Build sorts

  defp build_sorts(query, config, module, params) do
    params
    |> Map.get(Config.sort_param(config), [])
    |> Enum.reduce(query, fn param, acc_query ->
      apply(module, :sort_by, [acc_query, to_string(param), params])
    end)
  end

  # Build size

  defp build_size(query, opts) do
    if size = opts[:size] do
      add_query(query, %{size: size})
    else
      query
    end
  end

  # Build from

  defp build_from(query, opts) do
    if from = opts[:from] do
      add_query(query, %{from: from})
    else
      query
    end
  end

  # Build aggs

  defp build_aggs(query, config, module, params) do
    params
    |> Map.get(Config.aggs_param(config), [])
    |> Enum.reduce(query, fn param, acc_query ->
      apply(module, :aggs_by, [acc_query, to_string(param), params])
    end)
  end

  defp build_function_score(%{query: %{function_score: _}} = query) do
    {function_query, query} = pop_in(query, [:query, :function_score])
    {query, root_query} = pop_in(query, [:query])

    query =
      if query == %{} do
        %{}
      else
        %{query: query}
      end

    Map.merge(
      %{
        query: %{
          function_score: Map.merge(query, function_query)
        }
      },
      root_query
    )
  end

  defp build_function_score(query), do: query

  # stringfy map

  defp stringfy_map(map) do
    stringkeys = fn {k, v}, acc ->
      Map.put_new(acc, to_string(k), v)
    end

    Enum.reduce(map, %{}, stringkeys)
  end
end
