defmodule Mix.Tasks.Skeleton.Elasticsearch.Migrate do
  @moduledoc """
  Runs the pending migrations. See `Skeleton.Elasticsearch.Migrate`.

      mix skeleton.elasticsearch.migrate
      mix skeleton.elasticsearch.migrate --prefix tenant1
      mix skeleton.elasticsearch.migrate --quiet

  ## Options

    * `-p`, `--prefix` - migrates only the given prefix
    * `-q`, `--quiet` - silences the success and "nothing to migrate" messages

  The task exits successfully even if a migration fails; check the output.
  """

  @switches [quiet: :boolean, prefix: :string]
  @aliases [q: :quiet, p: :prefix]

  def run(args) do
    Mix.Task.run("app.start", [])

    {opts, [], []} = OptionParser.parse(args, aliases: @aliases, switches: @switches)

    Skeleton.Elasticsearch.Migrate.run(opts)
  end
end
