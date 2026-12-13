#!/usr/bin/env bash
# Checks every Terraform configuration without cloud credentials: formatting,
# `terraform validate`, TFLint with the AWS ruleset, native `terraform test`
# files, and a Trivy configuration scan for HIGH and CRITICAL
# misconfigurations (README, Quality gates).
#
# Usage: scripts/check.sh [repository root]
# Needs terraform, tflint, and trivy on PATH (pinned in install-tools.sh).
set -euo pipefail

root="$(cd "${1:-.}" && pwd)"
here="$(cd "$(dirname "$0")" && pwd)"

for tool in terraform tflint trivy; do
  command -v "$tool" > /dev/null || { echo "FAIL: $tool is not on PATH (scripts/install-tools.sh)" >&2; exit 1; }
done

# Work on a copy: init writes .terraform directories, and the test cases in
# scripts/testdata are not part of the repository's configurations.
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
cp -R "$root/." "$work/"
rm -rf "$work/.git" "$work/scripts/testdata"
find "$work" -name .terraform -type d -prune -exec rm -rf {} +

failures=0
fail() {
  echo "FAIL: $*" >&2
  failures=$((failures + 1))
}

# fmt -check lists the unformatted files; it also fails, listing none, when a
# file does not parse.
if ! unformatted="$(cd "$work" && terraform fmt -check -recursive -list=true -no-color)"; then
  if [ -n "$unformatted" ]; then
    fail "files are not formatted: $(paste -sd ' ' - <<< "$unformatted")"
  else
    fail "terraform fmt could not read every file"
  fi
fi

# A configuration is any directory with .tf files: environments and modules.
configurations=()
while IFS= read -r dir; do
  configurations+=("$dir")
done < <(find "$work" -name '*.tf' -printf '%h\n' | sort -u)

# Every configuration is linted with this repository's rules, test cases too.
tflint_config="$here/../.tflint.hcl"
lint=true
if ! tflint --init --config="$tflint_config" > /dev/null; then
  fail "TFLint plugins could not be installed"
  lint=false
fi

for dir in "${configurations[@]}"; do
  name="${dir#"$work"/}"
  [ "$dir" = "$work" ] && name="."
  if ! terraform -chdir="$dir" init -backend=false -input=false -no-color > "$work/.init.log" 2>&1; then
    cat "$work/.init.log" >&2
    fail "$name does not initialize"
    continue
  fi
  terraform -chdir="$dir" validate -no-color >&2 || fail "$name is not a valid configuration"
  if [ "$lint" = true ]; then
    # TFLint exits 2 when it finds issues and 1 when it cannot run.
    result=0
    tflint --chdir="$dir" --config="$tflint_config" --no-color >&2 || result=$?
    case "$result" in
      0) ;;
      2) fail "$name has TFLint issues" ;;
      *) fail "TFLint could not check $name" ;;
    esac
  fi
  # Native tests (*.tftest.hcl, in the configuration or its tests/ directory)
  # use mock providers, so they need no cloud credentials.
  if compgen -G "$dir/*.tftest.hcl" > /dev/null || compgen -G "$dir/tests/*.tftest.hcl" > /dev/null; then
    terraform -chdir="$dir" test -no-color >&2 || fail "$name has failing tests"
  fi
done

# Trivy resolves module calls itself; the .terraform directories init wrote
# hold only providers and module copies. Exit 3 means findings; any other
# non-zero exit means the scan itself failed.
result=0
trivy config --quiet --severity HIGH,CRITICAL --exit-code 3 \
  --skip-dirs '**/.terraform' "$work" >&2 || result=$?
case "$result" in
  0) ;;
  3) fail "the configuration scan found HIGH or CRITICAL misconfigurations" ;;
  *) fail "the configuration scan could not run" ;;
esac

if [ "$failures" -gt 0 ]; then
  echo "$failures check(s) failed" >&2
  exit 1
fi
echo "All checks passed"
