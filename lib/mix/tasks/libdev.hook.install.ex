defmodule Mix.Tasks.Libdev.Hook.Install do
  use Mix.Task

  alias Libdev.Hook.ClaudeCode.Settings
  alias Libdev.OrderedJSON

  @shortdoc "Configures the hooks of a coding agent to run the libdev checks"

  @local_file ".claude/settings.local.json"
  @shared_file ".claude/settings.json"

  @moduledoc """
  Configures the hooks of a coding agent to call `mix libdev.hook`, so that the
  agent is sent back to work when the libdev checks fail.

  ```console
  mix libdev.hook.install claude-code
  ```

  Claude Code is the only supported agent. The hooks are added to the project
  settings, other settings are kept as they are. Running the task again does not
  add the hooks twice.

  ## Options

    * `--shared` - adds the hooks to `#{@shared_file}`, a file meant to be
      committed so that everyone working on the project gets them. By default,
      or with `--no-shared`, the hooks are added to `#{@local_file}`, your own
      settings for the project. When the task creates that file in a Git
      repository where it is not ignored, it adds it to `.git/info/exclude`.
    * `--remove` - removes the hooks from both files instead.
  """

  @impl Mix.Task
  def run(argv) do
    case OptionParser.parse!(argv, strict: [shared: :boolean, remove: :boolean]) do
      {opts, ["claude-code"]} ->
        ensure_json_formatting!(opts)

        if opts[:remove] do
          Enum.each([@local_file, @shared_file], &remove/1)
        else
          install(settings_file(opts))
        end

      _ ->
        Mix.raise("Usage: mix libdev.hook.install claude-code [--shared] [--remove]")
    end
  end

  if OrderedJSON.supports_formatting?() do
    defp ensure_json_formatting!(_opts) do
      :ok
    end
  else
    defp ensure_json_formatting!(opts) do
      Mix.raise("""
      Editing the Claude Code settings requires OTP 27.1 or later.

      Edit #{settings_file(opts)} yourself to add or remove the libdev hooks:

      #{JSON.encode!(Settings.snippet())}
      """)
    end
  end

  defp settings_file(opts) do
    if opts[:shared] do
      @shared_file
    else
      @local_file
    end
  end

  defp install(path) do
    existed? = File.exists?(path)

    settings =
      if existed? do
        read_settings!(path)
      else
        {:object, []}
      end

    case Settings.install(settings) do
      {:changed, new_settings} ->
        File.mkdir_p!(Path.dirname(path))
        File.write!(path, OrderedJSON.encode_pretty!(new_settings))
        Mix.shell().info("Added the libdev hooks to #{path}")

      {:unchanged, _} ->
        Mix.shell().info("The libdev hooks are already in #{path}")

      {:error, errmsg} ->
        Mix.raise("Could not add the libdev hooks to #{path}: #{errmsg}")
    end

    if path == @local_file and not existed? do
      exclude_from_git(path)
    end
  end

  defp remove(path) do
    if File.exists?(path) do
      case Settings.remove(read_settings!(path)) do
        {:changed, new_settings} ->
          File.write!(path, OrderedJSON.encode_pretty!(new_settings))
          Mix.shell().info("Removed the libdev hooks from #{path}")

        {:unchanged, _} ->
          :ok
      end
    end
  end

  defp read_settings!(path) do
    case OrderedJSON.decode(File.read!(path)) do
      {:ok, {:object, _} = settings} -> settings
      {:ok, _} -> Mix.raise("Expected a JSON object in #{path}")
      {:error, errmsg} -> Mix.raise("Could not read #{path}: #{errmsg}")
    end
  end

  defp exclude_from_git(path) do
    with true <- is_binary(System.find_executable("git")),
         {_, 1} <- git(["check-ignore", "-q", path]),
         {exclude_file, 0} <- git(["rev-parse", "--git-path", "info/exclude"]),
         {prefix, 0} <- git(["rev-parse", "--show-prefix"]) do
      exclude_file = String.trim(exclude_file)
      pattern = "/" <> String.trim(prefix) <> path

      File.mkdir_p!(Path.dirname(exclude_file))
      File.write!(exclude_file, exclude_entry(exclude_file, pattern), [:append])
      Mix.shell().info("Added #{pattern} to #{exclude_file}")
    else
      _ -> :ok
    end
  end

  defp exclude_entry(exclude_file, pattern) do
    case File.read(exclude_file) do
      {:ok, content} when content != "" ->
        if String.ends_with?(content, "\n") do
          pattern <> "\n"
        else
          "\n" <> pattern <> "\n"
        end

      _ ->
        pattern <> "\n"
    end
  end

  defp git(args) do
    System.cmd("git", args, stderr_to_stdout: true)
  end
end
