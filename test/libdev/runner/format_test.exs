defmodule Libdev.Runner.FormatTest do
  use ExUnit.Case, async: true

  alias Libdev.Runner.Format

  defp plain(ansi_data) do
    ansi_data
    |> IO.ANSI.format(false)
    |> IO.iodata_to_binary()
  end

  defp colored(ansi_data) do
    ansi_data
    |> IO.ANSI.format_fragment(true)
    |> IO.iodata_to_binary()
  end

  defp cstate(status, exit_status \\ 0) do
    %{
      command: :credo,
      mix_task: "credo",
      status: status,
      exit_status: exit_status,
      started_at: 1000,
      finished_at: 4600
    }
  end

  test "a rule fills the width between the label and the right label" do
    rule = plain(Format.rule("output", "credo", :neutral, 40))
    assert "▊ libdev output ─────────────── credo ──" = rule
    assert 40 = String.length(rule)
  end

  test "a rule without right label runs to the width" do
    assert "▊ libdev results ───" = plain(Format.rule("results", nil, :neutral, 20))
  end

  test "a rule keeps a short fill when the labels are wider than the terminal" do
    assert "▊ libdev output ─── credo ──" = plain(Format.rule("output", "credo", :neutral, 10))
  end

  test "the header of a tool output ends with the check name" do
    assert plain(Format.output_header(cstate(nil), 40)) =~ ~r/^▊ libdev output ─+ credo ──$/u
  end

  test "the header of a failure output reads like the output header, in the error color" do
    failure_header = Format.failure_header(cstate(:fail, 1), 60)
    output_header = Format.output_header(cstate(:fail, 1), 60)

    assert plain(failure_header) =~ ~r/^▊ libdev output ─+ credo ──$/u
    assert plain(output_header) == plain(failure_header)

    assert String.starts_with?(colored(failure_header), IO.ANSI.red())
    refute String.starts_with?(colored(output_header), IO.ANSI.red())
  end

  test "libdev lines start with the gutter" do
    assert "▊ libdev starting credo" = plain(Format.starting(cstate(nil)))
    assert "▊ libdev some warning" = plain(Format.line("some warning", :warning))
  end

  test "a finished line tells the result" do
    assert "▊ libdev ✔ credo finished in 3.6s" = plain(Format.finished(cstate(:pass), false))

    assert "▊ libdev ✘ credo finished in 3.6s with exit=1" =
             plain(Format.finished(cstate(:fail, 1), false))

    assert "▊ libdev ? credo unavailable, task credo not found" =
             plain(Format.finished(cstate(:unavailable), false))
  end

  test "a finished line tells when the check printed nothing" do
    assert "▊ libdev ✔ credo finished in 3.6s (no output)" =
             plain(Format.finished(cstate(:pass), true))
  end

  test "the summary lists checks and skipped checks under a rule" do
    summary =
      plain(
        Format.summary(
          [cstate(:pass)],
          [:dialyzer],
          :pass,
          %{started_at: 0, finished_at: 12_400},
          50
        )
      )

    assert [rule, "  ✔ credo finished in 3.6s", "  - dialyzer skipped"] =
             String.split(summary, "\n")

    assert rule =~ ~r/^▊ libdev results · 12.4s total ─+$/u
  end

  describe "failure report" do
    defp check(command, status, output) do
      Map.merge(cstate(status), %{command: command, output: output})
    end

    defp header(cstate, cols) do
      colored(Format.failure_header(cstate, cols)) <> "\n"
    end

    test "no failing check gives an empty report" do
      batch = [
        check(:credo, :pass, ["all good\n"]),
        check(:dialyzer, :unavailable, ["** (Mix) The task \"dialyzer\" could not be found\n"])
      ]

      assert "" == colored(Format.failure_outputs(batch, 60))
    end

    test "a failing check shows its header then every line of an output longer than 100 lines" do
      lines = Enum.map(1..150, &"line #{&1}")
      text = Enum.map_join(lines, &(&1 <> "\n"))
      {a, rest} = String.split_at(text, 700)
      {b, c} = String.split_at(rest, 3)
      failing = check(:credo, :fail, [a, b, c])

      assert header(failing, 60) <> Enum.join(lines, "\n") <> "\e[0m\n" ==
               colored(Format.failure_outputs([failing], 60))
    end

    test "a failing check output ends with its last non blank text, a color reset and a line break" do
      failing = check(:credo, :fail, ["error\n", "\e[", "0m\n", "\n"])

      assert header(failing, 60) <> "error\e[0m\n" ==
               colored(Format.failure_outputs([failing], 60))
    end

    test "a failing check output keeps its colors as captured" do
      failing = check(:credo, :fail, ["\e[31mbad", "\e[0m thing\n"])

      assert header(failing, 60) <> "\e[31mbad\e[0m thing\e[0m\n" ==
               colored(Format.failure_outputs([failing], 60))
    end

    test "a failing check with a blank output shows nothing" do
      failing = check(:credo, :fail, ["\e[0m", "  \n", "\e[31m\n"])

      assert "" == colored(Format.failure_outputs([failing], 60))
    end

    test "several failing checks show one section each, in the order of the batch" do
      credo = check(:credo, :fail, ["credo failed\n"])
      format = check(:format, :pass, ["formatted\n"])
      dialyzer = check(:dialyzer, :fail, ["dialyzer ", "failed\n"])

      assert header(dialyzer, 60) <>
               "dialyzer failed\e[0m\n" <>
               header(credo, 60) <>
               "credo failed\e[0m\n" ==
               colored(Format.failure_outputs([dialyzer, format, credo], 60))
    end
  end
end
