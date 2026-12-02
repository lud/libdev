defmodule Libdev.Hook.ClaudeCode.Settings do
  @moduledoc false

  alias Libdev.OrderedJSON

  @command ~s(cd "$CLAUDE_PROJECT_DIR" && mix libdev.hook claude-code)
  @command_marker "mix libdev.hook claude-code"
  @events ["Stop"]

  def command do
    @command
  end

  def snippet do
    %{
      "hooks" =>
        Map.new(@events, &{&1, [%{"hooks" => [%{"type" => "command", "command" => @command}]}]})
    }
  end

  def install({:object, _} = settings) do
    case OrderedJSON.get(settings, "hooks", {:object, []}) do
      {:object, _} = hooks ->
        with {:ok, new_hooks} <- install_events(hooks) do
          changed(settings, OrderedJSON.put(settings, "hooks", new_hooks))
        end

      _ ->
        {:error, ~s("hooks" is not a JSON object)}
    end
  end

  defp install_events(hooks) do
    Enum.reduce_while(@events, {:ok, hooks}, fn event, {:ok, hooks} ->
      case OrderedJSON.get(hooks, event, []) do
        groups when is_list(groups) -> {:cont, {:ok, install_event(hooks, event, groups)}}
        _ -> {:halt, {:error, ~s("hooks"."#{event}" is not a JSON array)}}
      end
    end)
  end

  defp install_event(hooks, event, groups) do
    if Enum.any?(groups, &group_has_command?/1) do
      hooks
    else
      OrderedJSON.put(hooks, event, groups ++ [hook_group()])
    end
  end

  def remove({:object, _} = settings) do
    case OrderedJSON.get(settings, "hooks", nil) do
      {:object, pairs} ->
        new_pairs = Enum.flat_map(pairs, &remove_from_event/1)

        new_settings =
          case new_pairs do
            ^pairs -> settings
            [] -> OrderedJSON.delete(settings, "hooks")
            _ -> OrderedJSON.put(settings, "hooks", {:object, new_pairs})
          end

        changed(settings, new_settings)

      _ ->
        {:unchanged, settings}
    end
  end

  defp changed(settings, settings) do
    {:unchanged, settings}
  end

  defp changed(_settings, new_settings) do
    {:changed, new_settings}
  end

  defp hook_group do
    {:object, [{"hooks", [{:object, [{"type", "command"}, {"command", @command}]}]}]}
  end

  defp group_has_command?({:object, _} = group) do
    case OrderedJSON.get(group, "hooks", nil) do
      hooks when is_list(hooks) -> Enum.any?(hooks, &our_hook?/1)
      _ -> false
    end
  end

  defp group_has_command?(_) do
    false
  end

  defp our_hook?({:object, _} = hook) do
    case OrderedJSON.get(hook, "command", nil) do
      command when is_binary(command) -> String.contains?(command, @command_marker)
      _ -> false
    end
  end

  defp our_hook?(_) do
    false
  end

  defp remove_from_event({event, groups}) do
    case remove_from_groups(groups) do
      ^groups -> [{event, groups}]
      [] -> []
      new_groups -> [{event, new_groups}]
    end
  end

  defp remove_from_groups(groups) when is_list(groups) do
    Enum.flat_map(groups, &remove_from_group/1)
  end

  defp remove_from_groups(other) do
    other
  end

  defp remove_from_group({:object, _} = group) do
    case OrderedJSON.get(group, "hooks", nil) do
      hooks when is_list(hooks) -> remove_from_hooks(group, hooks)
      _ -> [group]
    end
  end

  defp remove_from_group(other) do
    [other]
  end

  defp remove_from_hooks(group, hooks) do
    case Enum.reject(hooks, &our_hook?/1) do
      ^hooks -> [group]
      [] -> []
      kept -> [OrderedJSON.put(group, "hooks", kept)]
    end
  end
end
