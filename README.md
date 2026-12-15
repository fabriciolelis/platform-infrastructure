# Platform Infrastructure

Terraform-managed infrastructure for the Formula Insights Platform.

## Purpose

This repository defines the cloud foundations and shared infrastructure required by Formula Insights. It makes infrastructure changes reviewable, reproducible, and auditable.

No cloud resource may be created or changed manually when an equivalent Terraform change is possible.

## Scope

- Terraform remote state and locking.
- AWS account baseline, tagging, and budget controls.
- Networking and required security boundaries.
- Managed Kubernetes and supporting cloud resources, when approved.
- Shared services required by the platform.

## Out of scope

- Application source code and image builds.
- Kubernetes workload versions.
- Runtime secrets and their plaintext values.

## Intended structure

```text
bootstrap/            # Terraform state bucket and AWS Budget, applied first
  tests/              # native terraform test files, with a mock AWS provider
modules/              # reusable Terraform modules
environments/
  public-site/        # always-on site bucket, CloudFront and publication role
  dev/                # time-boxed three-node K3s validation environment
policies/             # optional policy-as-code checks
docs/                 # provider setup and teardown notes
.tflint.hcl           # TFLint rules, with the pinned AWS ruleset
scripts/
  check.sh            # what CI runs, without AWS credentials
  test-check.sh       # proves each check rejects what it should
```

`public-site` holds the always-on resources of ADR-011.
`dev` is used for short-lived test sessions only. A `prod` environment is future work and requires a new cost
review before it is added.

## Workflow

1. Make a small, reviewed Terraform change.
2. Run format, validation, linting, and security checks (`scripts/check.sh`).
3. Review the Terraform plan before applying it.
4. Apply only through the approved pipeline or documented local break-glass procedure.
5. Record significant architecture changes in `platform-docs/adr`.

**Check before pushing.** Install the pinned tools once (Linux, amd64) into a
directory on your `PATH` (needs `curl` and `unzip`), then run the same checks
as CI:

```bash
scripts/install-tools.sh ~/.local/bin
scripts/test-check.sh
scripts/check.sh
```

`check.sh` runs `terraform fmt -check -recursive`, then `terraform init
-backend=false` and `terraform validate` in every directory with `.tf` files,
TFLint with the AWS ruleset (`.tflint.hcl`), `terraform test` where a
configuration has `*.tftest.hcl` files (in the directory or its `tests/`),
and a Trivy configuration scan that fails on HIGH or CRITICAL findings.
Tests use mock providers, so they check the values a change sets (budget
limit, alert thresholds, bucket protections) without AWS credentials. CI runs it on every pull request and
on `main`, with no AWS credentials; `Check Terraform` is a required status
check on `main`.

## Cost control

Cloud provisioning starts only after a monthly budget ceiling, cost alert, resource-tagging convention, and teardown runbook are documented. Local development uses Kind or k3d until then.

Every resource must include, where supported:

```text
project = formula-insights
environment = dev
managed-by = terraform
owner = fabricio
expires-at = ISO-8601 timestamp
```

These tags follow the time-boxed validation environment design in
`platform-docs/architecture/aws-time-boxed-validation-environment.md`. The
always-on resources of ADR-011 (`bootstrap/` and the public site) carry
`environment = public-site` and no `expires-at`, as that design's
"Always-on public site resources" section says.

## Quality gates

Every merge request must pass:

- `terraform fmt -check`;
- `terraform validate`;
- TFLint with the AWS ruleset;
- `terraform test` with mock providers, where a configuration has tests;
- a plan for affected environments;
- infrastructure security scanning (Trivy, no HIGH or CRITICAL findings);
- review of any destructive or cost-increasing change.

## Related documents

See ADR-004 in `platform-docs` for the local-first and cost-control decision. Deployment state belongs in `platform-gitops`, not in this repository.
