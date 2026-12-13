#!/usr/bin/env bash
# Checks that check.sh accepts a valid configuration and rejects each kind of
# problem, for the right reason, using the cases in scripts/testdata.
set -uo pipefail

here="$(cd "$(dirname "$0")" && pwd)"
status=0

# Providers are downloaded once for all cases.
if [ -z "${TF_PLUGIN_CACHE_DIR:-}" ]; then
  TF_PLUGIN_CACHE_DIR="$(mktemp -d)"
  trap 'rm -rf "$TF_PLUGIN_CACHE_DIR"' EXIT
  export TF_PLUGIN_CACHE_DIR
fi

# expect <case> <expected message, or "valid">
expect() {
  output="$("$here/check.sh" "$here/testdata/$1" 2>&1)"
  result=$?
  if [ "$2" = valid ] && [ "$result" -eq 0 ]; then
    echo "ok   $1"
  elif [ "$2" != valid ] && [ "$result" -ne 0 ] && grep -qF "$2" <<< "$output"; then
    echo "ok   $1"
  else
    echo "FAIL $1: expected \"$2\""
    echo "$output" | sed 's/^/     /'
    status=1
  fi
}

expect valid valid
expect unformatted "FAIL: files are not formatted: main.tf"
expect invalid "FAIL: . is not a valid configuration"
expect tflint-error "FAIL: . has TFLint issues"
expect misconfiguration "FAIL: the configuration scan found HIGH or CRITICAL misconfigurations"
expect failing-test "FAIL: . has failing tests"

exit "$status"
