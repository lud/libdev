# Libdev

This is a meta-package for Elixir library authors to simplify the management of
development libraries when working on multiple projects.

This package includes the following packages:

<!-- rdmx libdev:readme_deps -->

* [credo](https://hex.pm/packages/credo)
* [dialyxir](https://hex.pm/packages/dialyxir)
* [ex_doc](https://hex.pm/packages/ex_doc)
* [sobelow](https://hex.pm/packages/sobelow)

<!-- rdmx /libdev:readme_deps -->

## Installation

To pull all the included packages, install the dependency for `:dev` and `:test`
environments:

```elixir
def deps do
  [
    {:libdev, ">= 0.0.0", only: [:dev, :test], runtime: false}
  ]
end
```

## Claude Code hook

Libdev can keep Claude Code from ending a turn while your checks fail. When
Claude is about to stop after changing Elixir files, a hook runs the checks of
`mix libdev.check` and sends Claude back to fix the failures, with the end of
the output of each failing check.

Install the hook in your project:

```console
mix libdev.hook.install claude-code
```

The hook goes to `.claude/settings.local.json`, your own settings for the
project. Pass `--shared` to add it to `.claude/settings.json` instead and commit
it for your whole team. Start a new Claude Code session to load it.

The hook only runs the checks when the code changed since the last check, and
skips the slow `:dialyzer` and `:hex_audit` checks by default. It never traps
Claude in a loop: Claude ends its turn by not changing anything after a
failure, and is sent back at most 5 times per turn.

See `mix libdev.hook` for the details and the configuration, and
`mix libdev.hook.install claude-code --remove` to remove the hook.

## Dependabot

This meta package relies on daily dependabot updates and is published to [Hex](https://hex.pm/) weekly, on Sundays, when its dependencies have been updated during the week.

You should also setup
[Dependabot](https://docs.github.com/en/code-security/getting-started/dependabot-quickstart-guide)
for your repository in order to get updates from libdev.
