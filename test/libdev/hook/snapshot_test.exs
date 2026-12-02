defmodule Libdev.Hook.SnapshotTest do
  use ExUnit.Case, async: true

  alias Libdev.Hook.Snapshot

  @moduletag :tmp_dir

  test "lists Elixir files, config files and the lock file", %{tmp_dir: dir} do
    write(dir, "mix.exs")
    write(dir, "mix.lock")
    write(dir, ".formatter.exs")
    write(dir, "lib/a.ex")
    write(dir, "lib/web/page.html.heex")
    write(dir, "lib/notes.md")
    write(dir, "_build/dev/x.ex")
    write(dir, "deps/dep/lib/x.ex")
    write(dir, ".elixir_ls/x.ex")
    write(dir, "tmp/SomeTest/mix.exs")
    write(dir, "lib/app/doc/x.ex")
    write(dir, "lib/app/.hidden/x.ex")

    assert [
             ".formatter.exs",
             "lib/a.ex",
             "lib/app/doc/x.ex",
             "lib/web/page.html.heex",
             "mix.exs",
             "mix.lock"
           ] = dir |> Snapshot.files() |> Enum.map(&elem(&1, 0))
  end

  test "the digest changes with contents and deletions", %{tmp_dir: dir} do
    write(dir, "lib/a.ex")
    write(dir, "lib/b.ex")
    digest = Snapshot.digest(dir)
    assert digest == Snapshot.digest(dir)

    File.write!(Path.join(dir, "lib/a.ex"), "defmodule A do end")
    changed = Snapshot.digest(dir)
    refute changed == digest

    File.rm!(Path.join(dir, "lib/b.ex"))
    refute changed == Snapshot.digest(dir)
  end

  defp write(dir, rel_path) do
    path = Path.join(dir, rel_path)
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, "")
  end
end
