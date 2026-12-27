defmodule SkeletonElasticsearch.MixProject do
  use Mix.Project

  @version "1.2.9"
  @source_url "https://github.com/skeleton-elixir/skeleton_elasticsearch"
  @maintainers [
    "Diego Nogueira",
    "Jhonathas Matos"
  ]

  def project do
    [
      name: "SkeletonElasticsearch",
      app: :skeleton_elasticsearch,
      version: @version,
      elixir: "~> 1.8",
      elixirc_paths: elixirc_paths(Mix.env()),
      package: package(),
      source_url: @source_url,
      aliases: aliases(),
      maintainers: @maintainers,
      description: description(),
      start_permanent: Mix.env() == :prod,
      deps: deps(),
      docs: docs()
    ]
  end

  # Run "mix help compile.app" to learn about applications.
  def application do
    [
      extra_applications: [:logger, :eex]
    ]
  end

  # Run "mix help deps" to learn about dependencies.
  defp deps do
    [
      {:ex_doc, ">= 0.0.0", only: :dev, runtime: false},
      {:elastix, "~> 0.10.0"},
      {:jason, "~> 1.4"},
      {:ecto_sql, "~> 3.11"},
      {:postgrex, ">= 0.0.0", only: :test},
      {:poison, "~> 3.1"}
    ]
  end

  # `mix docs` configuration (ex_doc, dev only).
  defp docs do
    [
      main: "readme",
      extras: [
        "README.md",
        "CHANGELOG.md",
        "README.pt-BR.md": [title: "README (Português)"],
        "CHANGELOG.pt-BR.md": [title: "CHANGELOG (Português)"],
        LICENSE: []
      ],
      source_ref: "main",
      groups_for_modules: [
        "Application usage": [Skeleton.Elasticsearch, Skeleton.Elasticsearch.Search],
        Internals: [
          Skeleton.Elasticsearch.Config,
          Skeleton.Elasticsearch.Drop,
          Skeleton.Elasticsearch.Migrate,
          Skeleton.Elasticsearch.Reset,
          Skeleton.Elasticsearch.Sync
        ]
      ]
    ]
  end

  defp description() do
    "Indices, Ecto synchronization, composable searches and migrations for Elasticsearch, on top of Elastix"
  end

  defp elixirc_paths(:test), do: ["lib", "test/app"]
  defp elixirc_paths(_), do: ["lib"]

  defp package do
    [
      maintainers: @maintainers,
      licenses: ["MIT"],
      files:
        ~w(lib skills CHANGELOG.md CHANGELOG.pt-BR.md LICENSE mix.exs README.md README.pt-BR.md),
      links: %{
        "GitHub" => @source_url,
        "Changelog" => "#{@source_url}/blob/main/CHANGELOG.md"
      }
    ]
  end

  defp aliases do
    [
      test: [
        "ecto.create --quiet",
        "ecto.migrate --quiet",
        "skeleton.elasticsearch.reset --quiet",
        "test"
      ]
    ]
  end
end
