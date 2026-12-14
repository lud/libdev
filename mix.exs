defmodule Libdev.MixProject do
  use Mix.Project

  @version "0.6.0"
  @source_url "https://github.com/lud/libdev"

  def project do
    [
      app: :libdev,
      description: "A meta package to pull common development libraries.",
      version: @version,
      elixir: "~> 1.18",
      start_permanent: Mix.env() == :prod,
      source_url: @source_url,
      elixirc_paths: elixirc_paths(Mix.env()),
      docs: docs(),
      deps: deps(),
      dialyzer: dialyzer(),
      package: package(),
      modkit: modkit(),
      test_coverage: [tool: ExCoveralls]
    ]
  end

  def application do
    []
  end

  defp elixirc_paths(:dev) do
    ["lib", "dev"]
  end

  defp elixirc_paths(_) do
    ["lib"]
  end

  defp docs do
    [main: "readme", source_ref: "v#{@version}", source_url: @source_url, extras: ["README.md"]]
  end

  defp deps do
    meta_package_deps() ++ self_deps()
  end

  def meta_package_deps do
    [
      {:credo, ">= 1.7.19", runtime: false},
      {:dialyxir, ">= 1.4.9", runtime: false},
      {:ex_doc, ">= 0.40.5", runtime: false},
      {:sobelow, ">= 0.19.0", runtime: false}
    ]
  end

  defp self_deps do
    [
      {:readmix, "~> 0.4", only: [:dev, :test], runtime: false},
      {:mix_version, "~> 2.4", only: [:dev, :test], runtime: false},
      {:excoveralls, "~> 0.18", only: :test}
    ]
  end

  def cli do
    [preferred_envs: [dialyzer: :test, "coveralls.lcov": :test]]
  end

  defp dialyzer do
    [
      flags: [:unmatched_returns, :error_handling, :unknown, :extra_return],
      list_unused_filters: true,
      plt_add_deps: :app_tree,
      plt_add_apps: [:ex_unit, :mix],
      plt_local_path: "_build/plts"
    ]
  end

  defp package do
    [licenses: ["MIT"], links: %{"Github" => @source_url}]
  end

  defp modkit do
    [
      mount: [
        {Libdev, "lib/libdev"},
        {Libdev.DocGen, "dev/doc_gen"},
        {Mix.Tasks, "lib/mix/tasks", flavor: :mix_task},
        {Mix.Tasks.Update.Deps.Vsns, "dev/mix/tasks/update.deps.vsns", flavor: :mix_task}
      ]
    ]
  end
end
