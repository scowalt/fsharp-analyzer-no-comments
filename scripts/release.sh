#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")/.."

project=src/NoCommentsAnalyzer
package=Scowalt.NoCommentsAnalyzer
feed=https://api.nuget.org/v3-flatcontainer/${package,,}
shipped=("$project" Directory.Build.props Directory.Build.targets Directory.Packages.props)

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

fetch() {
  local status
  status=$(curl -sS -o "$work/response" -w '%{http_code}' "$feed/$1")
  if [ "$status" != 200 ]; then
    echo "NuGet answered HTTP $status for $1" >&2
    exit 1
  fi
  cat "$work/response"
}

released_versions() {
  fetch index.json | grep -Eo '"[0-9]+\.[0-9]+\.[0-9]+"' | tr -d '"' | sort -V
}

built_from() {
  fetch "$1/${package,,}.nuspec" | grep -Eo 'commit="[0-9a-f]{40}"' | cut -d'"' -f2
}

push_tag() {
  git push origin "$2:refs/tags/v$1" ||
    echo "::warning::Could not push tag v$1 at $2. Releases do not depend on it, and a later run tries again."
}

add_missing_tags() {
  local version commit
  for version in $versions; do
    if git rev-parse -q --verify "refs/tags/v$version" >/dev/null; then continue; fi
    if commit=$(built_from "$version"); then
      push_tag "$version" "$commit"
    else
      echo "::warning::Could not read the commit of $version from NuGet, so it has no tag yet."
    fi
  done
}

versions=$(released_versions)
add_missing_tags

git fetch -q origin main
if ! git diff --quiet HEAD FETCH_HEAD -- "${shipped[@]}"; then
  echo "Nothing to release: main now holds other shipped files than this commit, and only those may ship."
  exit 0
fi

last=$(tail -1 <<<"$versions")
released=$(built_from "$last")
if git diff --quiet "$released" HEAD -- "${shipped[@]}"; then
  echo "Nothing to release: the shipped files match $last on NuGet."
  exit 0
fi

IFS=. read -r major minor patch <<<"$last"
manifest=$(./scripts/manifest-version.sh)
version=$(printf '%s\n' "$major.$minor.$((patch + 1))" "$manifest" | sort -V | tail -1)

head=$(git rev-parse HEAD)
nupkg=$work/$package.$version.nupkg
dotnet pack "$project" -c Release -p:Version="$version" -p:RepositoryCommit="$head" -o "$work"
./scripts/smoke-test.sh "$nupkg"
dotnet nuget push "$nupkg" --api-key "$NUGET_API_KEY" --source https://api.nuget.org/v3/index.json --skip-duplicate

echo "Waiting for NuGet to serve $version."
attempts=0
until released_versions | grep -Fx "$version" >/dev/null; do
  attempts=$((attempts + 1))
  if [ "$attempts" -ge 90 ]; then
    echo "NuGet still does not serve $version. Re-run this job, or let the next push to main check again." >&2
    exit 1
  fi
  sleep 20
done

commit=$(built_from "$version")
if [ "$commit" != "$head" ]; then
  echo "NuGet's $version was built from $commit, not $head. Re-run this job." >&2
  exit 1
fi
push_tag "$version" "$head"
echo "Released $package $version from $head."
