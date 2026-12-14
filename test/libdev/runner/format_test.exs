defmodule Libdev.Runner.FormatTest do
  use ExUnit.Case, async: true

  alias Libdev.Runner.Format

  defp plain(ansi_data) do
    ansi_data
    |> IO.ANSI.format(false)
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

  test "the header of a failure tail tells how many lines are shown" do
    assert plain(Format.failure_header(cstate(:fail, 1), 100, 60)) =~
             ~r/^▊ libdev output · last 100 lines ─+ credo ──$/u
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
end
