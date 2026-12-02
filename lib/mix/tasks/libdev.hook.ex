defmodule Mix.Tasks.Libdev.Hook do
  use Mix.Task

  alias Libdev.Checks
  alias Libdev.Hook.ClaudeCode
  alias Libdev.Runner

  @shortdoc "Runs the libdev checks from a coding agent hook"

  @moduledoc """
  Runs the checks of `mix libdev.check` from the hooks of a coding agent, and
  sends the agent back to work when they fail.

  ```console
  mix libdev.hook claude-code
  ```

  Claude Code is the only supported agent. The task is meant to be called by
  Claude Code itself, with the hook input on stdin. Use `mix libdev.hook.install
  claude-code` to configure the hooks of a project.

  ## Behaviour

  When Claude is about to end a turn, the task runs the checks if the Elixir
  files of the project changed since the last check. On failure, Claude is sent
  back with the last lines of the output of each failing check. Like
  `mix libdev.check`, the checks that failed last time run first.

  Claude ends its turn by not changing any file after a failure, or after being
  sent back #{ClaudeCode.max_blocks_per_turn()} times in a turn. The remaining
  failures are then reported to the user.

  Unavailable checks, whose Mix task does not exist in the project, never send
  Claude back.

  ## Configuration

  By default, the hook skips the slow or network bound checks:
  `#{inspect(Checks.default_hook_skip())}`. Change the list in `.libdev.exs`:

  ```elixir
  # .libdev.exs
  [
    hook: [skip: [:dialyzer]]
  ]
  ```
  """

  @impl Mix.Task
  def run(["claude-code"]) do
    project_dir = File.cwd!()

    opts = [
      project_dir: project_dir,
      state_root: Path.join(System.tmp_dir!(), "libdev-hooks"),
      run_checks: fn -> run_checks(project_dir) end
    ]

    case ClaudeCode.handle(read_input!(), opts) do
      :ok ->
        :ok

      {:notify, message} ->
        IO.puts(JSON.encode!(%{"systemMessage" => message}))

      {:block, report} ->
        IO.write(:stderr, report)
        System.halt(2)
    end
  end

  def run(_argv) do
    Mix.raise("Usage: mix libdev.hook claude-code")
  end

  defp read_input! do
    with data when is_binary(data) <- IO.read(:stdio, :eof),
         {:ok, %{} = input} <- JSON.decode(data) do
      input
    else
      _ -> Mix.raise("Expected the hook input as a JSON object on stdin")
    end
  end

  defp run_checks(project_dir) do
    with {:ok, conf} <- Checks.load_config(project_dir),
         {:ok, merged} <- Checks.merged_checks(conf),
         {:ok, skip} <- Checks.hook_skip(conf, merged) do
      run_enabled_checks(Checks.enabled_checks(merged), skip)
    else
      {:error, errmsg} -> Mix.raise(errmsg)
    end
  end

  defp run_enabled_checks([], skip) do
    %{status: :pass, checks: [], skipped: skip}
  end

  defp run_enabled_checks(checks, skip) do
    Runner.run(
      pre_checks: Checks.pre_checks(),
      checks: checks,
      skip: skip,
      all: false,
      output: :silent
    )
  end
end
