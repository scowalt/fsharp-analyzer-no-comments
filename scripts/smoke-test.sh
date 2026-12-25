#!/usr/bin/env bash
set -euo pipefail

package=${1:+$(realpath "$1")}

cd "$(dirname "$0")/.."

dotnet build src/NoCommentsAnalyzer -c Release
dotnet restore samples/Sample

analyzers_path="src/NoCommentsAnalyzer/bin/Release/net10.0"
if [ -n "$package" ]; then
  unpacked=$(mktemp -d)
  trap 'rm -rf "$unpacked"' EXIT
  unzip -q "$package" 'analyzers/dotnet/fs/*' -d "$unpacked"
  analyzers_path="$unpacked/analyzers/dotnet/fs"
fi
mkdir -p out
rm -f out/smoke.sarif out/self.sarif

run_analyzer() {
  local project=$1 report=$2
  set +e
  analyzer_output=$(dotnet fsharp-analyzers --project "$project" --analyzers-path "$analyzers_path" --report "$report" --verbosity detailed 2>&1)
  analyzer_exit=$?
  set -e
  if [ ! -s "$report" ]; then
    echo "fsharp-analyzers exited $analyzer_exit and wrote no report for $project"
    echo "$analyzer_output"
    exit 1
  fi
}

run_analyzer samples/Sample/Sample.fsproj out/smoke.sarif

if [ "$analyzer_exit" -eq 0 ]; then
  echo "expected a nonzero exit for the sample project"
  exit 1
fi

python3 - out/smoke.sarif <<'EOF'
import json, sys
results = json.load(open(sys.argv[1]))["runs"][0]["results"]
rules = sorted(r["ruleId"] for r in results)
assert rules == ["NOCOMMENT001", "NOCOMMENT002"], rules
EOF

run_analyzer src/NoCommentsAnalyzer/NoCommentsAnalyzer.fsproj out/self.sarif

if [ "$analyzer_exit" -ne 0 ]; then
  echo "fsharp-analyzers exited $analyzer_exit on its own source"
  echo "$analyzer_output"
  exit 1
fi

python3 - out/self.sarif <<'EOF'
import json, sys
results = json.load(open(sys.argv[1]))["runs"][0]["results"]
assert results == [], results
EOF

echo "smoke test passed"
