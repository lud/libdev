defmodule Libdev.RunnerTest do
  use ExUnit.Case, async: true

  alias Libdev.Runner

  describe "command status" do
    test "a zero exit status passes" do
      assert :pass = Runner.command_status(0, "whatever", "credo")
    end

    test "a missing task of the check is unavailable" do
      output = ["\e[31m** (Mix) The task \"credo\" ", "could not be found\e[0m\n"]
      assert :unavailable = Runner.command_status(1, output, "credo")

      output = ~s[** (Mix) The task "docs" could not be found. Did you mean "do"?\n]
      assert :unavailable = Runner.command_status(1, output, "docs")
    end

    test "a missing task that is not the check's own task is a failure" do
      output = ~s[** (Mix) The task "other" could not be found\n]
      assert :fail = Runner.command_status(1, output, "credo")
    end

    test "other errors are failures" do
      assert :fail = Runner.command_status(1, "1 test, 1 failure\n", "test")
    end
  end

  test "output tail strips colors and keeps the last lines" do
    output = ["\e[32mline 1\e[0m\n", "line 2\nline 3\n\n"]
    assert "line 2\nline 3" = Runner.output_tail(output, 2)
    assert "line 1\nline 2\nline 3" = Runner.output_tail(output, 100)
  end
end
