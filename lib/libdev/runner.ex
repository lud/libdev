defmodule Libdev.Runner do
  @moduledoc false

  alias Libdev.Runner.Cycle
  alias Libdev.Runner.Format

  defmodule CommandState do
    @moduledoc false
    @enforce_keys [
      :id,
      :command,
      :mix_task,
      :opts,
      :port,
      :exit_status,
      :status,
      :output,
      :port_opts,
      :started_at,
      :finished_at
    ]
    defstruct @enforce_keys

    defimpl Inspect do
      def inspect(t, _) do
        "#CommandState<#{status(t)}#{t.id}>"
      end

      defp status(t) do
        case t.status do
          nil -> "."
          :pass -> "✔"
          :fail -> "✘"
          :unavailable -> "?"
        end
      end
    end
  end

  @tail_lines 100

  def tail_lines do
    @tail_lines
  end

  def run(opts) do
    pre_checks = Keyword.fetch!(opts, :pre_checks)
    checks = Keyword.fetch!(opts, :checks)
    all? = Keyword.get(opts, :all, false)
    skip = Keyword.get(opts, :skip, [])
    output = Keyword.get(opts, :output, :all)

    ctx = %{
      elixir_exe: :os.find_executable(~c"elixir"),
      output: output,
      started_at: now(),
      finished_at: nil
    }

    compile_batch = run_batch(prepare_batch(pre_checks), ctx)

    last_batch =
      if batch_status(compile_batch) == :pass do
        run_staged(checks, skip, ctx, all?)
      else
        compile_batch
      end

    status = batch_status(last_batch)
    ctx = %{ctx | finished_at: now()}

    :ok = print_report(last_batch, skip, status, ctx)

    %{status: status, checks: Enum.map(last_batch, &to_result/1), skipped: skip}
  end

  defp to_result(cstate) do
    %{
      name: cstate.command,
      mix_task: cstate.mix_task,
      status: cstate.status,
      exit_status: cstate.exit_status,
      output: IO.iodata_to_binary(cstate.output)
    }
  end

  defp batch_status(batch) do
    statuses = Enum.map(batch, & &1.status)

    cond do
      :fail in statuses -> :fail
      :unavailable in statuses -> :unavailable
      true -> :pass
    end
  end

  def command_status(0, _output, _mix_task) do
    :pass
  end

  # A global archive install of libdev (not recommended) runs the checks in
  # projects that may not depend on the tools libdev pulls in, like Credo or
  # Dialyxir. Their missing tasks are reported as unavailable rather than failed,
  # so that tools built on top of the checks can tell both cases apart.
  def command_status(_exit_status, output, mix_task) do
    if String.contains?(
         IO.iodata_to_binary(output),
         ~s[** (Mix) The task "#{mix_task}" could not be found]
       ) do
      :unavailable
    else
      :fail
    end
  end

  def strip_ansi(output) do
    output
    |> IO.iodata_to_binary()
    |> String.replace(~r/\e\[[0-9;]*[A-Za-z]/, "")
  end

  def output_tail(output, max_lines) do
    output
    |> strip_ansi()
    |> String.trim_trailing()
    |> String.split("\n")
    |> Enum.take(-max_lines)
    |> Enum.join("\n")
  end

  # sobelow_skip ["Traversal.FileModule"]
  defp load_manifest do
    with {:ok, json} <- File.read(manifest_path()),
         {:ok, manifest} when is_map(manifest) <- JSON.decode(json) do
      cast_manifest(manifest)
    else
      _ -> %{}
    end
  end

  # sobelow_skip ["Traversal.FileModule"]
  defp write_manifest(states) do
    json = json_encode_pretty!(states)
    File.write!(manifest_path(), json)
  end

  defp update_manifest(manifest, states, all_ids) do
    {unavailable, settled} = Map.split_with(states, fn {_, status} -> status == :unavailable end)

    manifest =
      manifest
      |> Map.drop(Map.keys(unavailable))
      |> Map.merge(settled)
      |> Map.filter(fn {k, _} -> k in all_ids end)

    write_manifest(manifest)
    manifest
  end

  if Code.ensure_loaded?(:json) and function_exported?(:json, :format, 1) do
    def json_encode_pretty!(term) do
      :json.format(term)
    end
  else
    def json_encode_pretty!(term) do
      JSON.encode_to_iodata!(term)
    end
  end

  defp manifest_path do
    cwd = File.cwd!()
    base = Path.basename(cwd)
    Path.join(System.tmp_dir!(), "libdev-#{unique_id(base, cwd, "-")}.manifest.json")
  end

  defp cast_manifest(map) when is_map(map) do
    Map.new(map, fn
      {k, "pass"} -> {k, :pass}
      {k, "fail"} -> {k, :fail}
    end)
  end

  defp run_staged(checks, skip, ctx, all?) do
    batch_all = prepare_batch(checks)
    all_ids = Enum.map(batch_all, & &1.id)

    skipped_ids =
      for %{command: command, id: id} <- batch_all, command in skip do
        id
      end

    active_ids = all_ids -- skipped_ids

    manifest =
      if all? do
        %{}
      else
        load_manifest()
      end

    cycle = Cycle.new(manifest)
    manifest = update_manifest(Map.drop(manifest, skipped_ids), %{}, all_ids)

    case Cycle.plan(cycle, active_ids) do
      {:done, _cycle} ->
        []

      {:run, ids_stage_1, cycle} ->
        run_cycle(batch_all, active_ids, all_ids, ids_stage_1, cycle, manifest, ctx)
    end
  end

  defp run_cycle(batch_all, active_ids, all_ids, ids_stage_1, cycle, manifest, ctx) do
    # Stage 1 is potentially partial: when the manifest holds prior failures, the
    # cycle only re-runs those (plus brand-new checks) and leaves the stale passes
    # for stage 2.
    {batch_stage_1, states_stage_1} = run_stage(batch_all, ids_stage_1, ctx)
    manifest = update_manifest(manifest, states_stage_1, all_ids)

    case Cycle.plan(cycle, active_ids, states_stage_1) do
      # Stage 1 was the whole picture (all checks ran, or a re-run failure killed
      # the cycle). Stop here, success or failure.
      {:done, _cycle} ->
        batch_stage_1

      # Stage 1 (the failure subset) went green, so the stale passes still need
      # verifying. Stage 2 runs them and always settles to :done.
      {:run, ids_stage_2, cycle} ->
        {batch_stage_2, states_stage_2} = run_stage(batch_all, ids_stage_2, ctx)
        {:done, _cycle} = Cycle.plan(cycle, active_ids, states_stage_2)
        _manifest = update_manifest(manifest, states_stage_2, all_ids)
        batch_stage_1 ++ batch_stage_2
    end
  end

  defp run_stage(batch_all, ids, ctx) do
    batch =
      batch_all
      |> Enum.filter(&(&1.id in ids))
      |> run_batch(ctx)

    states = Map.new(batch, fn cstate -> {cstate.id, cstate.status} end)

    {batch, states}
  end

  defp run_batch(batch, ctx) do
    batch
    |> spawn_batch(ctx)
    |> receive_batch(ctx)
  end

  defp prepare_batch(commands) do
    commands
    |> Enum.map(&build_command/1)
  end

  defp build_command({command, opts}) do
    mix_task = opts[:mix_task] || Atom.to_string(command)

    port_args = [
      "--erl-config",
      erl_config_path(),
      "-S",
      "mix",
      mix_task | Keyword.get(opts, :argv, [])
    ]

    port_opts = [
      :stream,
      :binary,
      :exit_status,
      :hide,
      :use_stdio,
      :stderr_to_stdout,
      args: port_args,
      env: convert_env(Keyword.get(opts, :env, []))
    ]

    %CommandState{
      id: unique_id(command, {command, opts}),
      command: command,
      mix_task: mix_task,
      opts: opts,
      port: nil,
      exit_status: nil,
      status: nil,
      started_at: nil,
      finished_at: nil,
      output: nil,
      port_opts: port_opts
    }
  end

  defp convert_env(env) do
    Enum.map(env, fn {k, v} when is_binary(k) and is_binary(v) ->
      {String.to_charlist(k), String.to_charlist(v)}
    end)
  end

  defp erl_config_path do
    if IO.ANSI.enabled?() do
      Application.app_dir(:libdev, ["priv", "erl-port-ansi"])
    else
      Application.app_dir(:libdev, ["priv", "erl-port"])
    end
  end

  defp unique_id(prefix, data, separator \\ "__") do
    digest =
      data
      |> :erlang.term_to_binary([:deterministic])
      |> then(&:crypto.hash(:sha, &1))
      |> Base.encode32(padding: false, case: :lower)

    String.pad_trailing("#{prefix}#{separator}", 32, digest)
  end

  defp spawn_batch(batch, ctx) do
    if ctx.output != :silent do
      puts(Enum.map_intersperse(batch, "\n", &Format.starting/1))
    end

    Enum.map(batch, fn cstate ->
      %{cstate | port: spawn_port(cstate, ctx), started_at: now()}
    end)
  end

  defp spawn_port(cstate, ctx) do
    Port.open({:spawn_executable, ctx.elixir_exe}, cstate.port_opts)
  end

  defp receive_batch(batch, ctx) do
    Enum.map(batch, fn cstate ->
      stream =
        if ctx.output == :all do
          {:stream, [Format.output_header(cstate, columns()), "\n"], ""}
        else
          :no_stream
        end

      cstate = receive_command(cstate, stream)

      if ctx.output != :silent do
        puts(Format.finished(cstate, blank?(cstate.output)))
      end

      cstate
    end)
  end

  defp receive_command(cstate, stream) do
    {output, exit_status, finished_at} = receive_port(cstate.port, [], stream)

    %{
      cstate
      | output: output,
        exit_status: exit_status,
        status: command_status(exit_status, output, cstate.mix_task),
        finished_at: finished_at
    }
  end

  defp receive_port(port, buffer, stream) do
    receive do
      {^port, {:data, data}} ->
        receive_port(port, [data | buffer], stream_chunk(data, stream))

      {any_port, {:exit_status, exit_status}} ->
        send(self(), {:port_finished, any_port, exit_status, now()})
        receive_port(port, buffer, stream)

      {:port_finished, ^port, exit_status, finished_at} ->
        :ok = end_stream(stream)
        {:lists.reverse(buffer), exit_status, finished_at}
    end
  end

  defp stream_chunk(_data, :no_stream) do
    :no_stream
  end

  defp stream_chunk(data, {:stream, header, held}) do
    if blank?(data) do
      {:stream, header, held <> data}
    else
      text = String.trim_trailing(data)
      IO.write([IO.ANSI.format(header || []), held, text])
      {:stream, nil, binary_part(data, byte_size(text), byte_size(data) - byte_size(text))}
    end
  end

  defp end_stream({:stream, nil, _held}) do
    IO.write([IO.ANSI.format([:reset]), "\n"])
  end

  defp end_stream(_) do
    :ok
  end

  defp blank?(output) do
    output
    |> strip_ansi()
    |> String.trim()
    |> Kernel.==("")
  end

  defp print_report(_batch, _skip, _status, %{output: :silent}) do
    :ok
  end

  defp print_report(batch, skip, status, %{output: :failures} = ctx) do
    batch
    |> Enum.filter(&(&1.status == :fail and not blank?(&1.output)))
    |> Enum.each(fn cstate ->
      puts([
        Format.failure_header(cstate, @tail_lines, columns()),
        "\n",
        output_tail(cstate.output, @tail_lines)
      ])
    end)

    print_summary(batch, skip, status, ctx)
  end

  defp print_report(batch, skip, status, %{output: :all} = ctx) do
    print_summary(batch, skip, status, ctx)
  end

  defp print_summary(batch, skip, status, ctx) do
    puts(Format.summary(batch, skip, status, ctx, columns()))
  end

  defp puts(ansi_data) do
    ansi_data
    |> IO.ANSI.format()
    |> IO.puts()
  end

  defp columns do
    case :io.columns() do
      {:ok, cols} -> cols
      {:error, _} -> 80
    end
  end

  defp now do
    System.monotonic_time(:millisecond)
  end
end
