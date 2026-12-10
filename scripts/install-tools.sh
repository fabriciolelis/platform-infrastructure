#!/usr/bin/env bash
# Installs the pinned tools that check.sh needs (terraform, tflint, trivy) into
# one directory, checking each download against its upstream SHA-256. CI and
# local runs use the same versions from this one place.
#
# Usage: scripts/install-tools.sh <directory>
# Then put <directory> on PATH. Supports Linux, amd64.
set -euo pipefail

dir="${1:?usage: scripts/install-tools.sh <directory>}"
mkdir -p "$dir"
dir="$(cd "$dir" && pwd)"
[ "$(uname -s)-$(uname -m)" = Linux-x86_64 ] || { echo "unsupported system: $(uname -s)-$(uname -m)" >&2; exit 1; }

# The TFLint AWS ruleset is pinned in .tflint.hcl; tflint --init fetches it.
terraform_version=1.17.3
tflint_version=0.66.0
trivy_version=0.77.0

declare -A sha256=(
  [terraform]=c020da3e2b9e6ab1484119034bfe4233aa2b1669fc10e2455edded020ccd0510
  [tflint]=22be11cadc25cd02401e94c0ccc91aa63467debb8485c2a755d98f4c0a9d1e2e
  [trivy]=c9504e6ff8184b91e8e7266c84ad8538f76347f1e5488e07cb083855883cd9a6
)

work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

# fetch <tool> <url> <file>: downloads into the work directory and verifies it.
fetch() {
  curl -fsSLo "$work/$3" "$2"
  echo "${sha256[$1]}  $work/$3" | sha256sum -c --quiet -
}

fetch terraform "https://releases.hashicorp.com/terraform/${terraform_version}/terraform_${terraform_version}_linux_amd64.zip" terraform.zip
unzip -qo "$work/terraform.zip" terraform -d "$dir"

fetch tflint "https://github.com/terraform-linters/tflint/releases/download/v${tflint_version}/tflint_linux_amd64.zip" tflint.zip
unzip -qo "$work/tflint.zip" tflint -d "$dir"

fetch trivy "https://github.com/aquasecurity/trivy/releases/download/v${trivy_version}/trivy_${trivy_version}_Linux-64bit.tar.gz" trivy.tar.gz
tar -xzf "$work/trivy.tar.gz" -C "$dir" trivy

echo "Installed terraform, tflint, and trivy in $dir"
