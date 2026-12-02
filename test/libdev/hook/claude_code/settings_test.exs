defmodule Libdev.Hook.ClaudeCode.SettingsTest do
  use ExUnit.Case, async: true

  alias Libdev.Hook.ClaudeCode.Settings
  alias Libdev.OrderedJSON

  defp decode!(json) do
    {:ok, term} = OrderedJSON.decode(json)
    term
  end

  test "adds the hooks to empty settings" do
    assert {:changed, settings} = Settings.install({:object, []})

    assert %{
             "hooks" => %{
               "Stop" => [%{"hooks" => [%{"type" => "command", "command" => cmd}]}]
             }
           } = to_plain(settings)

    assert cmd == Settings.command()
  end

  test "keeps other settings and hooks, in order" do
    settings =
      decode!("""
      {
        "permissions": {"allow": ["Bash(mix test *)"]},
        "hooks": {
          "Stop": [{"hooks": [{"type": "command", "command": "say done"}]}],
          "PreToolUse": [{"matcher": "Bash", "hooks": [{"type": "command", "command": "check"}]}]
        },
        "model": "opus"
      }
      """)

    assert {:changed, installed} = Settings.install(settings)
    assert ["permissions", "hooks", "model"] = keys(installed)
    hooks = OrderedJSON.get(installed, "hooks", nil)
    assert ["Stop", "PreToolUse"] = keys(hooks)
    assert [_say_done, _ours] = OrderedJSON.get(hooks, "Stop", nil)

    assert {:unchanged, ^installed} = Settings.install(installed)

    assert {:changed, removed} = Settings.remove(installed)
    assert removed == settings
  end

  test "removing drops emptied entries only" do
    assert {:changed, installed} = Settings.install({:object, [{"model", "opus"}]})
    assert {:changed, {:object, [{"model", "opus"}]}} = Settings.remove(installed)

    untouched = decode!(~s({"hooks": {"Stop": []}}))
    assert {:unchanged, ^untouched} = Settings.remove(untouched)
  end

  defp to_plain({:object, pairs}) do
    Map.new(pairs, fn {key, value} -> {key, to_plain(value)} end)
  end

  defp to_plain(list) when is_list(list) do
    Enum.map(list, &to_plain/1)
  end

  defp to_plain(scalar) do
    scalar
  end

  defp keys({:object, pairs}) do
    Enum.map(pairs, &elem(&1, 0))
  end

  test "installing rejects hooks of an unexpected shape" do
    assert {:error, errmsg} = Settings.install(decode!(~s({"hooks": []})))
    assert errmsg =~ ~s("hooks")

    assert {:error, errmsg} = Settings.install(decode!(~s({"hooks": {"Stop": {}}})))
    assert errmsg =~ ~s("Stop")
  end

  test "a group whose hooks are not a list is kept as is" do
    settings =
      decode!(~s({"hooks": {"Stop": [{"hooks": {"command": "mix libdev.hook claude-code"}}]}}))

    assert {:changed, installed} = Settings.install(settings)

    assert [_kept, _ours] =
             installed |> OrderedJSON.get("hooks", nil) |> OrderedJSON.get("Stop", nil)

    assert {:changed, ^settings} = Settings.remove(installed)
  end
end
