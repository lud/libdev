defmodule Libdev.Checks do
  @moduledoc false

  alias Libdev.XConf

  @pre_checks [
    compile: [],
    compile_test: [mix_task: "compile", env: %{"MIX_ENV" => "test"}]
  ]

  @default_checks [
    warnings: [mix_task: "compile", argv: ~w(--warnings-as-errors)],
    warnings_test: [
      mix_task: "compile",
      argv: ~w(--warnings-as-errors),
      env: %{"MIX_ENV" => "test"}
    ],
    credo: [argv: ~w(--all --strict)],
    format: [argv: ~w(--check-formatted)],
    test: [argv: ~w(--warnings-as-errors)],
    docs: [],
    docs_check: [mix_task: "libdev.check.docs"],
    unused_deps: [mix_task: "deps.unlock", argv: ~w(--check-unused)],
    hex_audit: [mix_task: "hex.audit"],
    sobelow: [argv: ~w(--skip)],
    dialyzer: []
  ]

  @default_hook_skip [:dialyzer, :hex_audit]

  def pre_checks do
    @pre_checks
  end

  def default_checks do
    @default_checks
  end

  def default_hook_skip do
    @default_hook_skip
  end

  def load_config(dir) do
    XConf.read_config_file(Path.join(dir, ".libdev.exs"))
  end

  def merged_checks(conf) do
    case XConf.fetch(conf, :checks, {:keyword, &validate_check/1}, []) do
      {:ok, raw_user_checks} -> {:ok, merge_checks(@default_checks, raw_user_checks)}
      {:error, _} = err -> err
    end
  end

  def enabled_checks(merged) do
    Enum.flat_map(merged, fn
      {_, false} -> []
      {key, true} -> [{key, []}]
      kv -> [kv]
    end)
  end

  def parse_skip(raw_names, merged_checks) do
    known = Map.new(merged_checks, fn {key, _} -> {Atom.to_string(key), key} end)

    case Enum.reject(raw_names, &Map.has_key?(known, &1)) do
      [] -> {:ok, active_skip(Enum.map(raw_names, &Map.fetch!(known, &1)), merged_checks)}
      [name | _] -> {:error, unknown_check_error(name, "given to --skip", merged_checks)}
    end
  end

  def parse_tool_output(tool_output, failures_only?) do
    case {tool_output, failures_only?} do
      {nil, true} ->
        {:ok, :failures}

      {nil, _} ->
        {:ok, :all}

      {"all", _} ->
        {:ok, :all}

      {"failures", _} ->
        {:ok, :failures}

      {other, _} ->
        {:error,
         "invalid value #{inspect(other)} given to --tool-output, expected one of: all, failures"}
    end
  end

  def hook_skip(conf, merged_checks) do
    with {:ok, names} <- XConf.fetch(conf, [:hook, :skip], &cast_atom_list/1, @default_hook_skip) do
      case Enum.reject(names, &Keyword.has_key?(merged_checks, &1)) do
        [] -> {:ok, active_skip(names, merged_checks)}
        [name | _] -> {:error, unknown_check_error(name, "in :hook :skip", merged_checks)}
      end
    end
  end

  defp active_skip(keys, merged_checks) do
    keys
    |> Enum.uniq()
    |> Enum.reject(&(merged_checks[&1] == false))
  end

  defp unknown_check_error(name, location, merged_checks) do
    "unknown check #{inspect(name)} #{location}, known checks: " <>
      Enum.map_join(merged_checks, ", ", fn {key, _} -> Atom.to_string(key) end)
  end

  defp cast_atom_list(list) do
    if is_list(list) and Enum.all?(list, &is_atom/1) do
      {:ok, list}
    else
      {:error, "expected a list of check names as atoms, got: #{inspect(list)}"}
    end
  end

  defp merge_checks(checks_a, checks_b) do
    Keyword.merge(checks_a, checks_b, fn
      _, _, false ->
        false

      _, check_a, true ->
        check_a

      _, check_a, check_b ->
        Keyword.merge(check_a, check_b, &deep_merge/3)
    end)
  end

  defp deep_merge(_key, value1, value2) do
    if Keyword.keyword?(value1) and Keyword.keyword?(value2) do
      Keyword.merge(value1, value2, &deep_merge/3)
    else
      value2
    end
  end

  defp validate_check(bool) when is_boolean(bool) do
    {:ok, bool}
  end

  defp validate_check(raw) do
    with {:keyword?, true} <- {:keyword?, Keyword.keyword?(raw)},
         :ok <- validate_option(:argv, raw),
         :ok <- validate_option(:mix_task, raw),
         :ok <- validate_option(:env, raw) do
      {:ok, raw}
    else
      {:keyword?, false} ->
        {:error, "invalid check, expected a keyword or boolean, got: #{inspect(raw)}"}

      {:error, _} = err ->
        err
    end
  end

  defp validate_option(key, raw) do
    case Keyword.fetch(raw, key) do
      {:ok, value} -> validate_option_value(key, value)
      :error -> :ok
    end
  end

  defp validate_option_value(:argv, argv) do
    if is_list(argv) and Enum.all?(argv, &is_binary/1) do
      :ok
    else
      {:error, ":argv must be a list of binaries, got: #{inspect(argv)}"}
    end
  end

  defp validate_option_value(:mix_task, mix_task) do
    if is_binary(mix_task) do
      :ok
    else
      {:error, ":mix_task must be a binary, got: #{inspect(mix_task)}"}
    end
  end

  defp validate_option_value(:env, env) when is_map(env) or is_list(env) do
    if Enum.all?(env, fn
         {k, v} -> is_binary(k) and is_binary(v)
         _ -> false
       end) do
      :ok
    else
      {:error, ":env must be a map or a list of {string, string} tuples, got: #{inspect(env)}"}
    end
  end

  defp validate_option_value(:env, env) do
    {:error, ":env must be a map or a list of {string, string} tuples, got: #{inspect(env)}"}
  end
end
