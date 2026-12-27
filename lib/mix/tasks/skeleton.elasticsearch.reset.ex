defmodule Mix.Tasks.Skeleton.Elasticsearch.Reset do
  @moduledoc """
  Apaga os índices e executa as migrations novamente. **Destrutivo**, sem pedir
  confirmação: confira o `MIX_ENV` e a `:url` antes.

      mix skeleton.elasticsearch.reset
      mix skeleton.elasticsearch.reset --quiet
  """

  def run(args) do
    Mix.Task.run("app.start", [])

    {opts, [], []} = OptionParser.parse(args, aliases: [], switches: [])

    Skeleton.Elasticsearch.Reset.run(opts)
  end
end
