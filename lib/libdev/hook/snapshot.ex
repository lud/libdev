defmodule Libdev.Hook.Snapshot do
  @moduledoc false

  @extensions ~w(.ex .exs .heex .eex)
  @extra_files ~w(mix.lock)
  @skipped_root_dirs ~w(_build deps node_modules doc cover tmp)

  def digest(root) do
    root
    |> files()
    |> :erlang.term_to_binary([:deterministic])
    |> then(&:crypto.hash(:sha256, &1))
    |> Base.encode16(case: :lower)
  end

  def files(root) do
    root
    |> walk(".", [])
    |> Enum.sort()
  end

  defp walk(root, rel_dir, acc) do
    case File.ls(Path.join(root, rel_dir)) do
      {:ok, names} -> Enum.reduce(names, acc, &visit(root, rel_dir, &1, &2))
      {:error, _} -> acc
    end
  end

  defp visit(root, rel_dir, name, acc) do
    rel_path = relative_join(rel_dir, name)
    path = Path.join(root, rel_path)

    case File.lstat(path) do
      {:ok, %File.Stat{type: :directory}} ->
        if skipped_dir?(rel_dir, name) do
          acc
        else
          walk(root, rel_path, acc)
        end

      {:ok, %File.Stat{type: :regular}} ->
        if tracked_file?(name) do
          [{rel_path, content_hash(path)} | acc]
        else
          acc
        end

      _ ->
        acc
    end
  end

  defp content_hash(path) do
    case File.read(path) do
      {:ok, content} -> :crypto.hash(:sha256, content)
      {:error, _} -> nil
    end
  end

  defp relative_join(".", name) do
    name
  end

  defp relative_join(rel_dir, name) do
    Path.join(rel_dir, name)
  end

  defp skipped_dir?(rel_dir, name) do
    String.starts_with?(name, ".") or (rel_dir == "." and name in @skipped_root_dirs)
  end

  defp tracked_file?(name) do
    name in @extra_files or Path.extname(name) in @extensions
  end
end
