defmodule Mix.Tasks.Skeleton.Elasticsearch.Drop do
  @moduledoc """
  Deletes the indices of the modules in `:elasticsearch_modules`. **Destructive**,
  without asking for confirmation: check `MIX_ENV` and the `:url` first.

      mix skeleton.elasticsearch.drop
  """

  def run(args) do
    Mix.Task.run("app.start", [])

    {opts, [], []} = OptionParser.parse(args, aliases: [], switches: [])

    Skeleton.Elasticsearch.Drop.run(opts)
  end
end
