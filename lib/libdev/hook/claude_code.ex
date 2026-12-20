defmodule Libdev.Hook.ClaudeCode do
  @moduledoc false

  alias Libdev.Hook.Snapshot
  alias Libdev.Runner
  alias Libdev.Runner.Format

  @max_blocks_per_turn 5
  @report_budget 9_000
  @empty_state %{"checked" => nil, "blocks" => 0}

  def max_blocks_per_turn do
    @max_blocks_per_turn
  end

  def report_budget do
    @report_budget
  end

  def handle(%{"hook_event_name" => "Stop"} = input, opts) do
    stop(input, opts)
  end

  def handle(_input, _opts) do
    :ok
  end

  defp state_paths(project_dir, state_root) do
    project_hash =
      :sha256
      |> :crypto.hash(project_dir)
      |> Base.encode16(case: :lower)
      |> binary_part(0, 12)

    dir = Path.join(state_root, "claude-code-#{Path.basename(project_dir)}-#{project_hash}")
    %{dir: dir, state: Path.join(dir, "state.json"), output: Path.join(dir, "output.txt")}
  end

  defp stop(input, opts) do
    project_dir = Keyword.fetch!(opts, :project_dir)
    paths = state_paths(project_dir, Keyword.fetch!(opts, :state_root))
    state = paths |> read_state() |> reset_blocks(input)
    digest = Snapshot.digest(project_dir)

    if digest == state["checked"] do
      write_state(paths, state)
      :ok
    else
      run_checks = Keyword.fetch!(opts, :run_checks)
      result = run_checks.()
      conclude(result, %{state | "checked" => digest}, paths)
    end
  end

  # Claude Code sets stop_hook_active when the turn continues because a stop
  # hook sent Claude back. Otherwise the turn began with a user prompt.
  defp reset_blocks(state, %{"stop_hook_active" => true}) do
    state
  end

  defp reset_blocks(state, _input) do
    %{state | "blocks" => 0}
  end

  defp conclude(%{status: :fail} = result, state, paths) do
    failed = Enum.filter(result.checks, &(&1.status == :fail))
    File.mkdir_p!(paths.dir)
    File.write!(paths.output, full_output(result.checks))

    if state["blocks"] >= @max_blocks_per_turn do
      write_state(paths, state)

      {:notify,
       "libdev checks still fail (#{names(failed)}) after Claude was sent back " <>
         "#{@max_blocks_per_turn} times in this turn. Full output: #{paths.output}"}
    else
      blocks = state["blocks"] + 1
      write_state(paths, %{state | "blocks" => blocks})
      {:block, report(result, failed, blocks, paths)}
    end
  end

  defp conclude(_result, state, paths) do
    _ = File.rm(paths.output)
    write_state(paths, state)
    :ok
  end

  defp read_state(paths) do
    with {:ok, json} <- File.read(paths.state),
         {:ok, %{} = state} <- JSON.decode(json) do
      Map.merge(@empty_state, Map.take(state, Map.keys(@empty_state)))
    else
      _ -> @empty_state
    end
  end

  defp write_state(paths, state) do
    File.mkdir_p!(paths.dir)
    File.write!(paths.state, JSON.encode!(state))
  end

  defp full_output(checks) do
    Enum.map(checks, fn check ->
      [
        "== ",
        Atom.to_string(check.name),
        " (",
        Atom.to_string(check.status),
        ") ==\n",
        Format.strip_ansi(check.output),
        "\n"
      ]
    end)
  end

  defp report(result, failed, blocks, paths) do
    unavailable = Enum.filter(result.checks, &(&1.status == :unavailable))

    header =
      Enum.join(
        [
          "The libdev checks failed: #{names(failed)}. " <>
            "Fix these failures before ending your turn.",
          countdown_line(blocks)
          | unavailable_line(unavailable)
        ],
        "\n"
      )

    footer =
      "Full output: #{paths.output}\n" <>
        "Run the same checks with: #{reproduce_command(result.skipped)}\n" <>
        "The checks run again on your next stop only if you changed files. " <>
        "If you cannot fix the failures, explain why and end your turn without " <>
        "changing files. To force a new check on your next stop, delete #{paths.state}\n"

    budget = @report_budget - String.length(header) - String.length(footer) - 4
    check_budget = div(max(budget, 0), length(failed)) - 2

    sections = Enum.map(failed, &section(&1, check_budget))

    Enum.join([header | sections] ++ [footer], "\n\n")
  end

  defp countdown_line(blocks) do
    sent_back = "You were sent back #{blocks} of #{@max_blocks_per_turn} times in this turn."

    case @max_blocks_per_turn - blocks do
      0 ->
        sent_back <> " This is the last time, the next failure will end the turn."

      left ->
        sent_back <> " You will be sent back at most #{left} more times."
    end
  end

  defp reproduce_command(skipped) do
    Enum.join(
      ["mix libdev.check --tool-output failures" | Enum.map(skipped, &"--skip #{&1}")],
      " "
    )
  end

  defp unavailable_line([]) do
    []
  end

  defp unavailable_line(unavailable) do
    ["Not run, task not found: #{names(unavailable)}."]
  end

  defp section(check, budget) do
    title = "== #{check.name} =="

    body =
      check.output
      |> Runner.output_tail(Runner.tail_lines())
      |> fit(budget - String.length(title) - 1)

    title <> "\n" <> body
  end

  defp fit(text, budget) do
    if String.length(text) <= budget do
      text
    else
      marker = "[truncated]\n"
      keep = max(budget - String.length(marker), 0)

      tail =
        case String.split(String.slice(text, -keep, keep), "\n", parts: 2) do
          [_partial_line, rest] -> rest
          [single] -> single
        end

      marker <> tail
    end
  end

  defp names(checks) do
    Enum.map_join(checks, ", ", &Atom.to_string(&1.name))
  end
end
