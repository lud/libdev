defmodule Libdev.Hook.ClaudeCodeTest do
  use ExUnit.Case, async: true

  alias Libdev.Hook.ClaudeCode

  @moduletag :tmp_dir

  setup %{tmp_dir: tmp_dir} do
    project = Path.join(tmp_dir, "project")
    edit(project, "defmodule A do end")
    test_pid = self()

    opts = [
      project_dir: project,
      state_root: Path.join(tmp_dir, "state"),
      run_checks: fn ->
        send(test_pid, :checks_ran)
        receive_result()
      end
    ]

    {:ok, project: project, opts: opts}
  end

  defp receive_result do
    receive do
      {:result, result} -> result
    after
      0 -> pass()
    end
  end

  defp next_result(result) do
    send(self(), {:result, result})
  end

  defp user_turn_stop(opts) do
    ClaudeCode.handle(%{"hook_event_name" => "Stop", "stop_hook_active" => false}, opts)
  end

  defp sent_back_stop(opts) do
    ClaudeCode.handle(%{"hook_event_name" => "Stop", "stop_hook_active" => true}, opts)
  end

  defp edit(project, content) do
    path = Path.join(project, "lib/a.ex")
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, content)
  end

  defp pass do
    %{status: :pass, checks: [check(:credo, :pass, "")], skipped: []}
  end

  defp fail(output, extra_checks \\ []) do
    %{
      status: :fail,
      checks: [check(:credo, :fail, output) | extra_checks],
      skipped: [:dialyzer]
    }
  end

  defp check(name, status, output) do
    %{name: name, mix_task: Atom.to_string(name), status: status, exit_status: 0, output: output}
  end

  test "the first stop checks the project, then only changes are checked", %{
    project: project,
    opts: opts
  } do
    assert :ok = user_turn_stop(opts)
    assert_received :checks_ran

    assert :ok = user_turn_stop(opts)
    refute_received :checks_ran

    edit(project, "defmodule A do\nend")
    assert :ok = user_turn_stop(opts)
    assert_received :checks_ran
  end

  test "a failure sends Claude back until it stops changing files", %{
    project: project,
    opts: opts
  } do
    next_result(fail("\e[31mlib/a.ex:1 some issue\e[0m"))
    assert {:block, report} = user_turn_stop(opts)
    assert report =~ "failed: credo"
    assert report =~ "lib/a.ex:1 some issue"
    assert report =~ "mix libdev.check --tool-output failures --skip dialyzer"
    assert report =~ "sent back 1 of 5 times"
    assert report =~ "at most 4 more times"
    refute report =~ "\e["
    assert report =~ "state.json"
    assert report =~ "output.txt"

    edit(project, "v2")
    next_result(fail("same issue"))
    assert {:block, report} = sent_back_stop(opts)
    assert report =~ "sent back 2 of 5 times"

    assert :ok = sent_back_stop(opts)
    refute_received {:result, _}
  end

  test "Claude is sent back a limited number of times per turn", %{
    project: project,
    opts: opts
  } do
    max = ClaudeCode.max_blocks_per_turn()

    edit(project, "v1")
    next_result(fail("issue"))
    assert {:block, _} = user_turn_stop(opts)

    reports =
      for n <- 2..max do
        edit(project, "v#{n}")
        next_result(fail("issue"))
        assert {:block, report} = sent_back_stop(opts)
        assert report =~ "sent back #{n} of #{max} times"
        report
      end

    assert List.last(reports) =~ "This is the last time"

    edit(project, "last")
    next_result(fail("issue"))
    assert {:notify, message} = sent_back_stop(opts)
    assert message =~ "#{max} times"

    edit(project, "next turn")
    next_result(fail("issue"))
    assert {:block, report} = user_turn_stop(opts)
    assert report =~ "sent back 1 of #{max} times"
  end

  test "a stop without changes still resets the count of a new turn", %{
    project: project,
    opts: opts
  } do
    next_result(fail("issue"))
    assert {:block, _} = user_turn_stop(opts)
    assert :ok = sent_back_stop(opts)

    assert :ok = user_turn_stop(opts)

    edit(project, "v2")
    next_result(fail("issue"))
    assert {:block, _} = sent_back_stop(opts)

    edit(project, "v3")
    next_result(fail("issue"))
    assert {:block, report} = sent_back_stop(opts)
    assert report =~ "sent back 2 of"
  end

  test "unavailable checks do not send Claude back", %{opts: opts} do
    next_result(%{
      status: :unavailable,
      checks: [check(:dialyzer, :unavailable, "")],
      skipped: []
    })

    assert :ok = user_turn_stop(opts)
  end

  test "unavailable checks are listed with failures", %{opts: opts} do
    next_result(fail("issue", [check(:dialyzer, :unavailable, "not found")]))
    assert {:block, report} = user_turn_stop(opts)
    assert report =~ "Not run, task not found: dialyzer."
  end

  test "deleting the state file forces a check", %{opts: opts} do
    next_result(fail("issue"))
    assert {:block, report} = user_turn_stop(opts)
    [_, state_file] = Regex.run(~r/delete (\S+state\.json)/, report)

    File.rm!(state_file)
    next_result(fail("issue"))
    assert {:block, _} = sent_back_stop(opts)
  end

  test "the report fits in the hook output limit", %{opts: opts} do
    long = Enum.map_join(1..100, "\n", &"line #{&1} #{String.duplicate("x", 200)}")

    others =
      for name <- [:test, :format, :docs] do
        check(name, :fail, long)
      end

    next_result(fail(long, others))
    assert {:block, report} = user_turn_stop(opts)
    assert String.length(report) <= ClaudeCode.report_budget()
    assert report =~ "[truncated]"
    assert report =~ "line 100"
    assert report =~ "== docs =="
  end

  test "other events are ignored", %{opts: opts} do
    assert :ok = ClaudeCode.handle(%{"hook_event_name" => "UserPromptSubmit"}, opts)
    refute_received :checks_ran
  end

  test "files changed while the checks run are checked on the next stop", %{
    project: project,
    opts: opts
  } do
    test_pid = self()

    editing_opts =
      Keyword.put(opts, :run_checks, fn ->
        edit(project, "edited during the checks")
        send(test_pid, :checks_ran)
        pass()
      end)

    assert :ok = user_turn_stop(editing_opts)
    assert_received :checks_ran

    assert :ok = user_turn_stop(opts)
    assert_received :checks_ran
  end

  test "the full output is removed once the checks pass", %{project: project, opts: opts} do
    next_result(fail("issue"))
    assert {:block, report} = user_turn_stop(opts)
    [_, output_file] = Regex.run(~r/Full output: (\S+)/, report)
    assert File.exists?(output_file)

    edit(project, "fixed")
    assert :ok = sent_back_stop(opts)
    refute File.exists?(output_file)
  end
end
