defmodule Mix.Tasks.Skeleton.Elasticsearch.Gen.Migration do
  @moduledoc """
  Generates a migration file for each module in `:elasticsearch_modules` of the
  current project.

      mix skeleton.elasticsearch.gen.migration create_users --template create
      mix skeleton.elasticsearch.gen.migration add_city --template update
      mix skeleton.elasticsearch.gen.migration create_tasks --template create --prefix

  ## Options

    * `-t`, `--template` - `create`, `update` or `drop`; without it, `change` is left empty
    * `--prefix` - writes to `priv/elasticsearch/prefix_migrations`

  The templates use the example index `"index"`: adjust the name and the mapping.

  An empty `change` has to be filled in to return `{:ok, _}`; with `--prefix`, it
  also has to be changed to receive `[prefix: prefix]`, so use `--template` in that
  case.
  """

  import Macro, only: [camelize: 1, underscore: 1]
  import Mix.Generator

  @switches [template: :string, prefix: :boolean]
  @aliases [t: :template]

  def run(args) do
    case OptionParser.parse(args, aliases: @aliases, switches: @switches) do
      {opts, [name], []} ->
        Mix.Project.config()[:app]
        |> Application.get_env(:elasticsearch_modules)
        |> Enum.each(&do_gen_migration(&1, name, opts))

      {_, _, _} ->
        Mix.raise("expected elasticsearch.gen.migration to receive a name")
    end
  end

  defp do_gen_migration(module, name, opts) do
    prefix = opts[:prefix]

    path =
      if prefix do
        "priv/elasticsearch/prefix_migrations"
      else
        "priv/elasticsearch/migrations"
      end

    base_name = "#{underscore(name)}.exs"
    file = Path.join(path, "#{timestamp()}_#{base_name}")

    unless File.dir?(path), do: create_directory(path)

    fuzzy_path = Path.join(path, "*_#{base_name}")

    if Path.wildcard(fuzzy_path) != [] do
      Mix.raise(
        "migration can't be created, there is already a migration file with name #{name}."
      )
    end

    assigns = [
      mod: Module.concat([module, Migrations, camelize(name)]),
      elasticsearch: module,
      prefix: prefix
    ]

    case opts[:template] do
      "create" -> create_file(file, migration_for_create_template(assigns))
      "update" -> create_file(file, migration_for_update_template(assigns))
      "drop" -> create_file(file, migration_for_drop_template(assigns))
      _ -> create_file(file, migration_template(assigns))
    end
  end

  # Timestamp

  defp timestamp do
    {{y, m, d}, {hh, mm, ss}} = :calendar.universal_time()
    "#{y}#{pad(m)}#{pad(d)}#{pad(hh)}#{pad(mm)}#{pad(ss)}"
  end

  # Pad

  defp pad(i) when i < 10, do: <<?0, ?0 + i>>
  defp pad(i), do: to_string(i)

  # Embed template

  embed_template(:migration, """
  defmodule <%= inspect @mod %> do
    import <%= @elasticsearch %>

    def change do
    end
  end
  """)

  embed_template(:migration_for_create, """
  defmodule <%= inspect @mod %> do
    import <%= @elasticsearch %>

    def change<%= if @prefix, do: "([prefix: prefix])" %> do
      data = %{
        settings: %{
          index: %{
            number_of_shards: 3,
            number_of_replicas: 0
          }
        },
        mappings: %{
          dynamic: false,
          properties: %{
            name: %{type: "text"},
            inserted_at: %{type: "date"},
            updated_at: %{type: "date"},
          }
        }
      }

      create_index("index", data<%= if @prefix, do: ", [prefix: prefix]" %>)
    end
  end
  """)

  embed_template(:migration_for_update, """
  defmodule <%= inspect @mod %> do
    import <%= @elasticsearch %>

    def change<%= if @prefix, do: "([prefix: prefix])" %> do
      data = %{
        properties: %{
          new_field: %{type: "text"}
        }
      }

      update_index("index", data<%= if @prefix, do: ", [prefix: prefix]" %>)
    end
  end
  """)

  embed_template(:migration_for_drop, """
  defmodule <%= inspect @mod %> do
    import <%= @elasticsearch %>

    def change<%= if @prefix, do: "([prefix: prefix])" %> do
      drop_index("index"<%= if @prefix, do: ", [prefix: prefix]" %>)
    end
  end
  """)
end
