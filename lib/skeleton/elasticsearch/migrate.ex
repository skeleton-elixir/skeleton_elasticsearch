defmodule Skeleton.Elasticsearch.Migrate do
  @moduledoc """
  Executa as migrations do Elasticsearch.
  É a implementação de `mix skeleton.elasticsearch.migrate`.

  Os arquivos são lidos a partir do diretório atual:

    * `priv/elasticsearch/migrations/` - índices globais; o módulo define `change/0`
    * `priv/elasticsearch/prefix_migrations/` - executadas para cada item de
      `prefixes/0`; o módulo define `change(prefix: prefix)`

  Cada arquivo se chama `<versão>_<nome>.exs`, define um único módulo e `change`
  deve retornar `{:ok, _}` ou `{:error, _}` (o retorno de `create_index`,
  `update_index` ou `drop_index` já serve).

      defmodule App.Elasticsearch.Migrations.CreateUsers do
        import App.Elasticsearch

        def change do
          create_index("users", %{mappings: %{properties: %{name: %{type: "text"}}}})
        end
      end

  Só são executadas as versões maiores que a última registrada: uma migration com
  timestamp anterior a ela (vinda de outra branch, por exemplo) é ignorada.
  """

  alias Skeleton.Elasticsearch.Config

  @doc """
  Executa as migrations pendentes de todos os módulos clientes.

  Opções:

    * `:prefix` - migra somente esse prefixo
    * `:quiet` - não imprime as migrations aplicadas nem avisa quando não há nada

  Erros são impressos e **não** são propagados: a função segue para o próximo
  prefixo e retorna `:ok`.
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

  # Maior versão registrada em `schema_migrations`, ou 0 se não houver nenhuma.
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

  # Carrega cada arquivo pendente, executa `change` e descarrega o módulo para que
  # ele possa ser recarregado (por exemplo, para o próximo prefixo).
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
