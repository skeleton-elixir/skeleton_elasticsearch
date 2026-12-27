defmodule Mix.Tasks.Skeleton.Elasticsearch.Sync do
  @moduledoc """
  Runs the indexers in `:sync_modules`. See `Skeleton.Elasticsearch.Sync`.

      mix skeleton.elasticsearch.sync
      mix skeleton.elasticsearch.sync App.UserIndex App.PostIndex
  """

  def run(args) do
    Mix.Task.run("app.start", [])

    {_opts, names, []} = OptionParser.parse(args, aliases: [], switches: [])

    Skeleton.Elasticsearch.Sync.run(names)
  end
end
