defmodule Libdev.ChecksTest do
  use ExUnit.Case, async: true

  alias Libdev.Checks

  @checks [credo: [], docs: [], dialyzer: false]

  test "no skip option" do
    assert {:ok, []} = Checks.parse_skip([], @checks)
  end

  test "repeated names are accepted" do
    assert {:ok, [:credo, :docs]} = Checks.parse_skip(["credo", "docs"], @checks)
    assert {:ok, [:credo, :docs]} = Checks.parse_skip(["credo", "docs", "credo"], @checks)
  end

  test "disabled checks can be named and are dropped" do
    assert {:ok, [:credo]} = Checks.parse_skip(["dialyzer", "credo"], @checks)
  end

  test "unknown names are rejected with the list of known checks" do
    assert {:error, errmsg} = Checks.parse_skip(["credo", "doc"], @checks)
    assert errmsg =~ ~s("doc")
    assert errmsg =~ "credo, docs, dialyzer"
  end

  test "pre-checks cannot be skipped" do
    assert {:error, _} = Checks.parse_skip(["compile"], @checks)
  end

  describe "hook skip" do
    test "defaults to slow and network bound checks" do
      assert {:ok, [:dialyzer, :hex_audit]} = Checks.hook_skip(%{}, Checks.default_checks())
    end

    test "is read from the :hook :skip configuration" do
      assert {:ok, [:credo]} = Checks.hook_skip([hook: [skip: [:credo]]], Checks.default_checks())
      assert {:ok, []} = Checks.hook_skip([hook: [skip: []]], Checks.default_checks())
    end

    test "rejects unknown checks and invalid values" do
      assert {:error, errmsg} = Checks.hook_skip([hook: [skip: [:nope]]], Checks.default_checks())
      assert errmsg =~ "in :hook :skip"

      assert {:error, _} = Checks.hook_skip([hook: [skip: ["credo"]]], Checks.default_checks())
    end
  end
end
