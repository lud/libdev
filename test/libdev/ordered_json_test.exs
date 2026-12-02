defmodule Libdev.OrderedJSONTest do
  use ExUnit.Case, async: true

  alias Libdev.OrderedJSON

  @json ~s({"zeta": 1, "alpha": {"b": [1, 2.5, "x", true, null], "a": {}}, "empty": []})

  test "decoding keeps the order of keys" do
    assert {:ok, {:object, [{"zeta", 1}, {"alpha", alpha}, {"empty", []}]}} =
             OrderedJSON.decode(@json)

    assert {:object, [{"b", [1, 2.5, "x", true, nil]}, {"a", {:object, []}}]} = alpha
  end

  @tag :requires_json_format
  test "encoding keeps the order of keys" do
    {:ok, term} = OrderedJSON.decode(@json)
    json = OrderedJSON.encode_pretty!(term)

    assert {:ok, ^term} = OrderedJSON.decode(json)
    assert json =~ ~r/"zeta".*"alpha".*"b".*"a".*"empty"/s
    assert json =~ ~s(\n  "alpha": {\n)
    assert String.ends_with?(json, "}\n")
  end

  test "rejects invalid JSON" do
    assert {:error, _} = OrderedJSON.decode("{")
    assert {:error, _} = OrderedJSON.decode("{} {}")
  end

  test "put replaces in place and appends new keys" do
    obj = {:object, [{"a", 1}, {"b", 2}]}
    assert {:object, [{"a", 3}, {"b", 2}]} = OrderedJSON.put(obj, "a", 3)
    assert {:object, [{"a", 1}, {"b", 2}, {"c", 3}]} = OrderedJSON.put(obj, "c", 3)
  end
end
