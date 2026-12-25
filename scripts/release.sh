#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")/.."

project=src/NoCommentsAnalyzer
package=Scowalt.NoCommentsAnalyzer
feed=https://api.nuget.org/v3-flatcontainer/${package,,}
shipped=("$project" Directory.Build.props Directory.Build.targets Directory.Packages.props)

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

published() {
  local status
  status=$(curl -sS -o "$work/published.nuspec" -w '%{http_code}' "$feed/$1/${package,,}.nuspec")
  case $status in
    200) return 0 ;;
    404) return 1 ;;
  esac
  echo "NuGet answered HTTP $status for $1" >&2
  exit 1
}

published_commit() {
  grep -Eo 'commit="[0-9a-f]{40}"' "$work/published.nuspec" | cut -d'"' -f2
}

tag_release() {
  git tag "v$1" "$2"
  git push origin "refs/tags/v$1"
}

while true; do
  last=$(git tag -l | grep -Ex 'v[0-9]+\.[0-9]+\.[0-9]+' | sort -V | tail -1)
  if git merge-base --is-ancestor HEAD "$last"; then
    echo "Nothing to release: $last already contains this commit."
    exit 0
  fi
  if git diff --quiet "$last" HEAD -- "${shipped[@]}"; then
    echo "Nothing to release: the shipped files match $last."
    exit 0
  fi
  IFS=. read -r major minor patch <<<"${last#v}"
  manifest=$(dotnet msbuild "$project" -getProperty:Version)
  version=$(printf '%s\n' "$major.$minor.$((patch + 1))" "$manifest" | sort -V | tail -1)
  published "$version" || break
  echo "NuGet already has $version without a tag; tagging the commit it was built from."
  tag_release "$version" "$(published_commit)"
done

head=$(git rev-parse HEAD)
nupkg=$work/$package.$version.nupkg
dotnet pack "$project" -c Release -p:Version="$version" -p:RepositoryCommit="$head" -o "$work"
./scripts/smoke-test.sh "$nupkg"
dotnet nuget push "$nupkg" --api-key "$NUGET_API_KEY" --source https://api.nuget.org/v3/index.json --skip-duplicate

echo "Waiting for NuGet to serve $version."
attempts=0
until published "$version"; do
  attempts=$((attempts + 1))
  if [ "$attempts" -ge 90 ]; then
    echo "NuGet still does not serve $version. Re-run this job once it does." >&2
    exit 1
  fi
  sleep 20
done

if [ "$(published_commit)" != "$head" ]; then
  echo "NuGet's $version was built from $(published_commit), not $head. Re-run this job." >&2
  exit 1
fi
tag_release "$version" "$head"
echo "Released $package $version from $head."
