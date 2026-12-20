# Changelog

All notable changes to this project will be documented in this file.

## [0.7.1] - 2026-12-20

### 🚀 Features

- Default to --tool-output failures and print failures in full

### 📚 Documentation

- Hide deprecated --failures-only option

## [0.7.0] - 2026-12-14

**New `--tool-output` option.** `mix libdev.check --tool-output failures` hides the output of passing checks and prints the last 100 lines of each failing check at the end. `--tool-output all` streams the output of every check as it runs, and is the default.

**Deprecation.** `--failures-only` still works as an alias of `--tool-output failures`, and prints a warning on stderr. When both are given, `--tool-output` wins.

**New output layout.** The full-width colored bars are gone. Every line printed by libdev now starts with a `▊ libdev` gutter, and the output of each check sits under a thin rule that ends with the check name.

A check that prints nothing now takes a single line, and libdev no longer adds blank lines between its own messages. Scripts that matched the old `libdev>` prefix need updating.

### 🚀 Features

- Add --tool-output option and lighter check output

### ⚙️ Miscellaneous Tasks

- Setup test excuses

## [0.6.0] - 2026-12-02

### 🚀 Features

- Add Claude Code hook for Claude users

## [0.5.3] - 2026-11-29

### 📦 Dependencies

- Updated dependency ex_doc 0.40.5

## [0.5.2] - 2026-11-22

### 📦 Dependencies

- Updated dependencies sobelow 0.19.0, dialyxir 1.4.9

## [0.5.1] - 2026-11-01

### 📦 Dependencies

- Updated dependency sobelow 0.18.1

## [0.5.0] - 2026-10-28

### 🚀 Features

- Add --skip option to mix libdev.check

## [0.4.4] - 2026-10-04

### 📦 Dependencies

- Updated dependency sobelow 0.16.0

## [0.4.3] - 2026-09-20

### 📦 Dependencies

- Updated dependency dialyxir 1.4.8

## [0.4.2] - 2026-09-06

### 📦 Dependencies

- Updated dependency ex_doc 0.40.4

## [0.4.1] - 2026-08-09

### 📦 Dependencies

- Updated dependency sobelow 0.15.0

## [0.4.0] - 2026-07-22

### 🚀 Features

- Add warnings, warnings_test and unused_deps checks

### 🧪 Testing

- Pass return_diagnostics to ParallelCompiler in docs test

### ⚙️ Miscellaneous Tasks

- Make manifest more readable

## [0.3.4] - 2026-07-07

### 🚀 Features

- Change publishing schedule, daily dependabot, fixed weekly publishing
- Removed mix_audit in favor of hex 2.5 hex.audit

### 📦 Dependencies

- Updated dependencies

## [0.3.3] - 2026-07-01

### 🚀 Features

- Display line/col for reports in mix libdev.check.docs

## [0.3.2] - 2026-07-01

### 🚀 Features

- Support --all in mix libdev.check to ignore manifest

### 🚜 Refactor

- Rename auto_updated_deps to meta_package_deps

## [0.3.1] - 2026-06-30

### 📦 Dependencies

- Updated dependencies

## [0.3.0] - 2026-06-30

### 🚀 Features

- Replaced ex_check and doctor with built-in commands

## [0.2.15] - 2026-06-07

### 📦 Dependencies

- Updated dependency credo 1.7.19

## [0.2.14] - 2026-06-01

### ⚙️ Miscellaneous Tasks

- Generate meaningful commit messages for new updates
- Remove useless configuration of Git in CI

### 📦 Dependencies

- Updated dependencies ex_doc 0.40.3, ex_check 0.16.0, doctor 0.23.0

## [0.2.0] - 2025-08-17

### 🐛 Bug Fixes

- Fixed mix.exs updater

## [0.1.2] - 2025-06-17

### ⚙️ Miscellaneous Tasks

- Disable auto package publication on push
- Prepare for new dependencies submissions
- Trigger auto package publication on merged PR
- Configure libcheck
- Configure libcheck for dependabot

## [0.1.1] - 2025-05-28

### 🚀 Features

- Initialize meta package
- Added basic set of dependencies
- Generate README from deps
- Added task to update versions in mix.exs
- Autopublish to hex.pm

### ⚙️ Miscellaneous Tasks

- Allow Elixir 1.17

