defmodule Mix.Tasks.Skeleton.Elasticsearch.Migrate do
  @moduledoc """
  Executa as migrations pendentes. Veja `Skeleton.Elasticsearch.Migrate`.

      mix skeleton.elasticsearch.migrate
      mix skeleton.elasticsearch.migrate --prefix tenant1
      mix skeleton.elasticsearch.migrate --quiet

  ## Opções

    * `-p`, `--prefix` - migra somente o prefixo informado
    * `-q`, `--quiet` - silencia as mensagens de sucesso e de "nada a migrar"

  A task termina com sucesso mesmo que uma migration falhe; confira a saída.
  """

  @switches [quiet: :boolean, prefix: :string]
  @aliases [q: :quiet, p: :prefix]

  def run(args) do
    Mix.Task.run("app.start", [])

    {opts, [], []} = OptionParser.parse(args, aliases: @aliases, switches: @switches)

    Skeleton.Elasticsearch.Migrate.run(opts)
  end
end
