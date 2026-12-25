#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")/.."

version=$(dotnet msbuild src/NoCommentsAnalyzer -getProperty:Version)
if ! grep -qEx '((0|[1-9][0-9]*)\.){2}(0|[1-9][0-9]*)' <<<"$version"; then
  echo "<Version> of src/NoCommentsAnalyzer must be X.Y.Z, not '$version'." >&2
  exit 1
fi
echo "$version"
