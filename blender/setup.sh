#!/usr/bin/env bash
# Installs Blender as a Python module plus the plug-ins that passed testing.
set -euo pipefail
cd "$(dirname "$0")"
command -v uv >/dev/null || pip install -q uv
[ -d .venv ] || uv venv -q -p 3.13 .venv
uv pip install -q -p .venv/bin/python -r requirements.txt
npm install --silent --no-audit --no-fund

addon() { # name, repo, pinned commit
  local dir="addons/scripts/addons/$1"
  [ "$(git -C "$dir" rev-parse HEAD 2>/dev/null)" = "$3" ] && [ -e "$dir/__init__.py" ] && return
  rm -rf "$dir"; mkdir -p "$dir"
  git -C "$dir" init -q
  git -C "$dir" fetch -q --depth 1 "https://github.com/$2" "$3"
  git -C "$dir" checkout -q FETCH_HEAD
}
addon building_tools ranjian0/building_tools 0216534645b15b3f8aac0bd1d7e6674e2972b9b3
addon treegen friggog/tree-gen 01e872182a0f955349e51bb1a68ed4dfd665f81c
echo "Blender kit ready"
