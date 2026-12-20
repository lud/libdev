defmodule Mix.Tasks.Libdev.Check do
  use Mix.Task
  alias Libdev.Checks
  alias Libdev.Runner.Format

  @shortdoc "Compiles the project and runs the configured static checks"

  @default_checks Checks.default_checks()

  @sample_config_checks [
    credo: [argv: ~w(--all --no-strict)],
    docs: [env: %{"MIX_ENV" => "docs"}],
    dialyzer: false
  ]

  @sample_replace_checks [
    sobelow: [argv: []]
  ]

  @sample_custom_checks [
    coverage: [mix_task: "coveralls", argv: ~w(--raise)],
    gettext: []
  ]

  [_ | _] = sobelow_example_args = get_in(@default_checks, [:sobelow, :argv])

  @moduledoc """
  Runs a suite of static checks for the library.

  The task works in three steps:

    1. Compile the project (and the test environment) as pre-checks. If
       compilation fails, nothing else runs.
    2. Run the checks (formatting, tests, docs, dependency audit, static
       analysis, ...).
    3. Print a summary of every check with its status and run time.

  ## Re-running failures

  To keep feedback fast, the task remembers the result of the previous run and
  re-runs only the checks that failed. Stale passing checks are held back while
  failures remain.

  This is only an optimization: as soon as the previously failing checks pass
  again, the task runs the remaining checks before reporting. An all-green
  result therefore always means every check ran and passed in this run.

  There is no all-green result from `mix libdev.check` that covered only a
  subset of the checks.

  Pass `--all` to ignore the remembered result and run every check from scratch.

  ```console
  mix libdev.check --all
  ```

  ## Skipping checks

  Pass `--skip` with a check name to leave that check out of the run. Repeat the
  option to skip several checks. Check names are the keys of the `:checks`
  configuration described below. An unknown name stops the task with the list
  of available checks. The compilation pre-checks always run.

  ```console
  mix libdev.check --skip credo --skip dialyzer
  ```

  The summary lists the skipped checks in yellow. With `--skip`, an all-green
  result means every other check ran and passed in this run.

  Skipping a check forgets its previous result. On the next run where it is no
  longer skipped, it runs like a newly added check.

  ## Tool output

  By default, the output of each check is printed as it runs. Pass
  `--tool-output failures` to keep the output of passing checks out of the
  terminal. The task then prints the last #{Libdev.Runner.tail_lines()} lines of
  each failing check once all checks have finished, followed by the summary.

  ```console
  mix libdev.check --tool-output failures
  ```

  The accepted values are `all` (the default) and `failures`.

  ## Unavailable checks

  A check whose Mix task does not exist in the project is reported as
  unavailable instead of failed. This happens when libdev is installed as a
  global archive (which is not recommended) in a project that does not depend
  on the tools that libdev pulls in, such as Credo or Dialyxir.

  ## Exit status

  The exit status tells apart the possible outcomes, so that other tools can be
  built on top of this task:

    * `0` - every check that ran passed.
    * `1` - at least one check failed, or the configuration is invalid.
    * `3` - no check failed, but some checks were unavailable.

  ## Configuration

  Configuration is read from a `.libdev.exs` file located at the **root of your
  project** (the directory where you run `mix libdev.check`). The file is
  optional: when it is missing the default checks are used as-is. It must
  evaluate to a keyword list, and checks are configured under the top-level
  `:checks` key.

  The default checks are run as if your `.libdev.exs` contained the following:

  ```elixir
  # .libdev.exs
  #{inspect([checks: @default_checks], pretty: true)}
  ```

  You can override some checks by adding configuration that is _deeply merged_
  into the default configuration. Disable a check completely with `false`.

  ```elixir
  # .libdev.exs
  #{inspect([checks: @sample_config_checks], pretty: true)}
  ```

  ### Check options

  Each check value is either a boolean or a keyword list:

    * `false` - disable the check entirely.
    * `true` - keep the default configuration for the check (useful to undo a
      `false` coming from another configuration layer).
    * a keyword list to override the default's options. Supported options are:

      * `:mix_task` - a string naming the Mix task to run for this check, when
        it differs from the check name (e.g. `"hex.audit"` for the `:hex_audit`
        check).
      * `:argv` - a list of strings appended to the underlying command's
        arguments (e.g. `["--check-formatted"]`).
      * `:env` - environment variables to set for the check, as a map or a list
        of `{string, string}` tuples (e.g. `%{"MIX_ENV" => "test"}`).

  Overrides are deeply merged, so specifying one option leaves the other default
  options of that check untouched. The values themselves are replaced, not
  combined: a given `:argv` or `:env` overrides the default outright rather than
  appending to it. For instance, the default `:sobelow` check passes
  `#{inspect(sobelow_example_args)}`;
  override `:argv` with an empty list to drop that argument:

  ```elixir
  # .libdev.exs
  #{inspect([checks: @sample_replace_checks], pretty: true)}
  ```

  ### Custom checks

  The `:checks` list is not limited to the built-in checks above. Any extra
  entry is run as its own check: its key is used as the name of the Mix task to
  run, so `my_task: []` runs `mix my_task`. Use `:mix_task` when the task name
  differs from the key, plus `:argv`/`:env` as needed. The only requirement is
  that the Mix task exists in your project.

  ```elixir
  # .libdev.exs
  #{inspect([checks: @sample_custom_checks], pretty: true)}
  ```
  """

  @impl Mix.Task
  def run(argv) do
    {failures_only?, argv} = take_deprecated_failures_only(argv)

    {opts, _rest} =
      OptionParser.parse!(argv, strict: [all: :boolean, skip: :keep, tool_output: :string])

    if failures_only? do
      warn_deprecated_failures_only()
    end

    output = ok_or_abort(Checks.parse_tool_output(opts[:tool_output], failures_only?))
    conf = ok_or_abort(Checks.load_config(File.cwd!()))
    merged_checks = ok_or_abort(Checks.merged_checks(conf))
    skip = ok_or_abort(Checks.parse_skip(Keyword.get_values(opts, :skip), merged_checks))

    case Checks.enabled_checks(merged_checks) do
      [] ->
        :ok

      checks ->
        result =
          Libdev.Runner.run(
            pre_checks: Checks.pre_checks(),
            checks: checks,
            skip: skip,
            all: opts[:all] || false,
            output: output
          )

        case result.status do
          :pass -> :ok
          :fail -> System.halt(1)
          :unavailable -> System.halt(3)
        end
    end
  end

  defp take_deprecated_failures_only(argv) do
    {flags, rest} = Enum.split_with(argv, &(&1 == "--failures-only"))
    {flags != [], rest}
  end

  defp warn_deprecated_failures_only do
    message = "--failures-only is deprecated, use --tool-output failures instead"
    IO.puts(:stderr, IO.ANSI.format(Format.line(message, :warning)))
  end

  defp ok_or_abort({:ok, value}) do
    value
  end

  defp ok_or_abort({:error, errmsg}) do
    Mix.Shell.IO.error(errmsg)
    System.halt(1)
  end
end
