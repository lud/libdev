defmodule Libdev.Runner.Format do
  @moduledoc false

  @rule_char "─"
  @gutter "▊ libdev "

  def line(content, emotion) do
    [color(emotion), @gutter, content, :reset]
  end

  def starting(cstate) do
    line(["starting ", :bright, name(cstate), :normal], :neutral)
  end

  def finished(cstate, no_output?) do
    note =
      if no_output? do
        " (no output)"
      else
        []
      end

    line([result(cstate), note], status_color(cstate.status))
  end

  def output_header(cstate, cols) do
    rule("output", [:bright, name(cstate), :normal], :neutral, cols)
  end

  def failure_header(cstate, cols) do
    rule("output", [:bright, name(cstate), :normal], :error, cols)
  end

  def failure_outputs(batch, cols) do
    for %{status: :fail} = cstate <- batch,
        not blank?(cstate.output) do
      text = IO.iodata_to_binary(cstate.output)
      [failure_header(cstate, cols), "\n", trim_trailing_blank(text), :reset, "\n"]
    end
  end

  def strip_ansi(output) do
    output
    |> IO.iodata_to_binary()
    |> String.replace(ansi_regex(), "")
  end

  def blank?(output) do
    output
    |> strip_ansi()
    |> String.trim()
    |> Kernel.==("")
  end

  defp trim_trailing_blank(text) do
    String.replace(text, ~r/(\s|#{Regex.source(ansi_regex())})+\z/, "")
  end

  defp ansi_regex do
    ~r/\e\[[0-9;]*[A-Za-z]/
  end

  def summary(batch, skip, status, timing, cols) do
    [
      rule(
        ["results · ", :bright, format_time(timing), :normal, " total"],
        nil,
        status_color(status),
        cols
      ),
      Enum.map(batch, &["\n", color(status_color(&1.status)), "  ", result(&1), :reset]),
      Enum.map(
        skip,
        &["\n", color(:warning), "  - ", :bright, to_string(&1), :normal, " skipped", :reset]
      )
    ]
  end

  def rule(label, right_label, emotion, cols) do
    left = [@gutter, label, " "]
    right = rule_end(right_label)
    fill = max(3, cols - raw_len(left) - raw_len(right))

    [color(emotion), left, String.duplicate(@rule_char, fill), right, :reset]
  end

  defp rule_end(nil) do
    []
  end

  defp rule_end(label) do
    [" ", label, " ", String.duplicate(@rule_char, 2)]
  end

  def status_color(status) do
    case status do
      :pass -> :success
      :fail -> :error
      :unavailable -> :warning
    end
  end

  defp result(cstate) do
    case cstate.status do
      :pass ->
        [
          "✔ ",
          :bright,
          name(cstate),
          :normal,
          " finished in ",
          :bright,
          format_time(cstate),
          :normal
        ]

      :fail ->
        [
          "✘ ",
          :bright,
          name(cstate),
          :normal,
          " finished in ",
          :bright,
          format_time(cstate),
          :normal,
          " with exit=",
          :bright,
          to_string(cstate.exit_status),
          :normal
        ]

      :unavailable ->
        [
          "? ",
          :bright,
          name(cstate),
          :normal,
          " unavailable, task ",
          :bright,
          cstate.mix_task,
          :normal,
          " not found"
        ]
    end
  end

  defp name(cstate) do
    to_string(cstate.command)
  end

  defp format_time(%{started_at: started_at, finished_at: finished_at}) do
    [to_string(Float.round((finished_at - started_at) / 1000, 2)), "s"]
  end

  defp raw_len(ansi_data) do
    case ansi_data do
      b when is_binary(b) -> String.length(b)
      a when is_atom(a) -> 0
      [h | t] -> raw_len(h) + raw_len(t)
      [] -> 0
    end
  end

  defp color(emotion) do
    case emotion do
      :neutral -> :light_blue
      :success -> :green
      :error -> :red
      :warning -> :yellow
    end
  end
end
