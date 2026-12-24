#!/usr/bin/env bash
# Prints "true" if anything that can affect the released app differs between two commits, otherwise "false".
# Usage: app-changed.sh <last-released-commit> [<commit>]
set -euo pipefail

# Files that never reach the app. Anything not listed counts as an app change, so that a new
# file is released by default rather than silently left out.
ignored=(
    ':(exclude).github'
    ':(exclude).gitignore'
    ':(exclude)*.md'
    ':(exclude)LICENSE'
    ':(exclude)docs'
    ':(exclude)griddle.png'
    ':(exclude)screenshot.png'
    ':(exclude)screenshots'
    ':(exclude)Sources/GriddleDemo'
    ':(exclude)Tests'
)

changed=$(git diff --name-only "$1" "${2:-HEAD}" -- . "${ignored[@]}")
if [ -n "$changed" ]; then
    echo "App files changed since the last release:" >&2
    echo "$changed" >&2
    echo true
else
    echo "No app files changed since the last release." >&2
    echo false
fi
