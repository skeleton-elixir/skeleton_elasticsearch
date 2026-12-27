defmodule Mix.Tasks.Skeleton.Elasticsearch.Reset do
  @moduledoc """
  Deletes the indices and runs the migrations again. **Destructive**, without
  asking for confirmation: check `MIX_ENV` and the `:url` first.

      mix skeleton.elasticsearch.reset
      mix skeleton.elasticsearch.reset --quiet
  """

  def run(args) do
    Mix.Task.run("app.start", [])

    {opts, [], []} = OptionParser.parse(args, aliases: [], switches: [])

    Skeleton.Elasticsearch.Reset.run(opts)
  end
end
