defmodule Libdev.OrderedJSON do
  @moduledoc false

  @decoders [
    object_start: &__MODULE__.object_start/1,
    object_push: &__MODULE__.object_push/3,
    object_finish: &__MODULE__.object_finish/2
  ]

  def decode(json) do
    case JSON.decode(json, [], @decoders) do
      {term, _acc, ""} -> {:ok, term}
      {_term, _acc, rest} -> {:error, "unexpected data after JSON value: #{inspect(rest)}"}
      {:error, reason} -> {:error, "invalid JSON: #{inspect(reason)}"}
    end
  end

  def object_start(_old_acc) do
    []
  end

  def object_push(key, value, acc) do
    [{key, value} | acc]
  end

  def object_finish(acc, old_acc) do
    {{:object, :lists.reverse(acc)}, old_acc}
  end

  def get({:object, pairs}, key, default) do
    case List.keyfind(pairs, key, 0) do
      {^key, value} -> value
      nil -> default
    end
  end

  def put({:object, pairs}, key, value) do
    if List.keymember?(pairs, key, 0) do
      {:object, List.keyreplace(pairs, key, 0, {key, value})}
    else
      {:object, pairs ++ [{key, value}]}
    end
  end

  def delete({:object, pairs}, key) do
    {:object, List.keydelete(pairs, key, 0)}
  end

  @supports_formatting Code.ensure_loaded?(:json) and
                         function_exported?(:json, :format, 3) and
                         function_exported?(:json, :format_key_value_list_checked, 3)

  def supports_formatting? do
    @supports_formatting
  end

  if @supports_formatting do
    def encode_pretty!(term) do
      IO.iodata_to_binary(:json.format(term, &format_value/3, %{indent: 2}))
    end

    defp format_value({:object, pairs}, encode, state) do
      :json.format_key_value_list_checked(pairs, encode, state)
    end

    defp format_value(nil, encode, state) do
      :json.format_value(:null, encode, state)
    end

    defp format_value(other, encode, state) do
      :json.format_value(other, encode, state)
    end
  else
    def encode_pretty!(_term) do
      raise "formatting JSON requires OTP 27.1 or later"
    end
  end
end
