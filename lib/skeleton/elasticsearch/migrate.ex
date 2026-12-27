defmodule Skeleton.Elasticsearch.Migrate do
  @moduledoc """
  Runs the Elasticsearch migrations.
  It is the implementation of `mix skeleton.elasticsearch.migrate`.

  The files are read from the current directory:

    * `priv/elasticsearch/migrations/` - global indices; the module defines `change/0`
    * `priv/elasticsearch/prefix_migrations/` - run for each item of
      `prefixes/0`; the module defines `change(prefix: prefix)`

  Each file is named `<version>_<name>.exs`, defines a single module, and `change`
  must return `{:ok, _}` or `{:error, _}` (the return of `create_index`,
  `update_index` or `drop_index` already works).

      defmodule App.Elasticsearch.Migrations.CreateUsers do
        import App.Elasticsearch

        def change do
          create_index("users", %{mappings: %{properties: %{name: %{type: "text"}}}})
        end
      end

  Only versions greater than the last recorded one are run: a migration with a
  timestamp earlier than it (coming from another branch, for example) is ignored.
  """

  alias Skeleton.Elasticsearch.Config

  @doc """
  Runs the pending migrations of all client modules.

  Options:

    * `:prefix` - migrates only this prefix
    * `:quiet` - does not print the applied migrations nor warn when there is nothing to do

  Errors are printed and **not** propagated: the function moves on to the next
  prefix and returns `:ok`.
  """
  @spec run(keyword()) :: :ok
  def run(opts) do
    Config.get_app_name()
    |> Application.get_env(:elasticsearch_modules)
    |> Enum.each(&do_migrate(&1, opts))
  end

  defp do_migrate(module, opts) do
    prefixes =
      if prefix = opts[:prefix] do
        [prefix]
      else
        [nil] ++ module.prefixes()
      end

    Enum.each(prefixes, fn prefix ->
      module.create_schema_migrations_index(prefix: prefix)
      last_version = get_last_version(module, prefix: prefix)

      try do
        run_migrations(module, last_version, opts ++ [prefix: prefix])
      rescue
        e in [RuntimeError, Mix.Error] -> IO.inspect(e.message <> " in #{prefix || "default"}")
        e -> IO.inspect(Exception.message(e) <> " in #{prefix || "default"}")
      end
    end)
  end

  # Highest version recorded in `schema_migrations`, or 0 if there is none.
  defp get_last_version(elasticsearch, opts) do
    query = %{
      size: 1,
      query: %{
        match_all: %{}
      },
      sort: [
        %{
          version: :desc
        }
      ]
    }

    "schema_migrations"
    |> elasticsearch.search(query, opts)
    |> get_in(["hits", "hits"])
    |> List.first()
    |> get_in(["_source", "version"])
    |> Kernel.||(0)
  end

  # Loads each pending file, runs `change` and unloads the module so that it can
  # be loaded again (for example, for the next prefix).
  defp run_migrations(elasticsearch, last_version, opts) do
    path =
      if opts[:prefix] do
        "priv/elasticsearch/prefix_migrations/*"
      else
        "priv/elasticsearch/migrations/*"
      end

    files =
      path
      |> Path.wildcard()
      |> Enum.filter(fn file ->
        version = get_version_from_file(file)
        version > last_version
      end)

    if Enum.empty?(files) do
      if !opts[:quiet] do
        Mix.raise("Migrations already up")
      end
    else
      Enum.each(files, fn file ->
        file = Path.expand(file)
        [{module, _}] = Code.require_file(file)

        changed =
          if prefix = opts[:prefix] do
            module.change(prefix: prefix)
          else
            module.change()
          end

        Code.unrequire_files([file])
        :code.purge(module)
        :code.delete(module)

        case changed do
          {:ok, _body} ->
            version = get_version_from_file(file)
            elasticsearch.migrate_schema_version(version, opts)

            if !opts[:quiet] do
              IO.inspect("#{inspect(module)} migrated")
            end

          {:error, error} ->
            IO.inspect("#{inspect(module)} failed")
            raise(error)
        end
      end)
    end
  end

  # Get version from file

  defp get_version_from_file(file) do
    file
    |> Path.basename("*.exs")
    |> String.split("_")
    |> List.first()
    |> String.to_integer()
  end
end
