#!/usr/bin/env bash
# The setup script of a hosted environment: in the environment's settings, under
# "Setup script", choose this file. Every environment takes the same one. It holds
# no rules itself, it fetches cornerstone, so it stays right when cornerstone changes.

# A hosted environment gets the rules and skills only. For one that should get a whole
# machine, remove the "#" below: the dialog's own variables are not set yet here.
# export CORNERSTONE_PROFILE=employee

repo="$HOME/cornerstone"
install_cornerstone() {
  [ -d "$repo" ] || git clone -q --depth 1 https://github.com/wangzitian0/cornerstone "$repo" || return
  bash "$repo/init.sh"
}

# A session that does not start is worse than one without the rules, so a failure
# only leaves the agent a note.
if ! install_cornerstone; then
  mkdir -p "$HOME/.claude"
  echo 'cornerstone did not install here: tell the owner.' >>"$HOME/.claude/CLAUDE.md"
fi
