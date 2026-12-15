# Public site: bucket, distribution and publication role

Creates the always-on public site of ADR-011, with its state in the bucket
of `bootstrap/`:

- in eu-north-1, the private S3 bucket `formula-insights-public-site-660e9c`:
  public access blocked, encrypted with SSE-S3, reachable only over TLS, and
  readable only by the distribution through Origin Access Control;
- one CloudFront distribution at a `*.cloudfront.net` address, with
  `PriceClass_100` (North America, Europe and Israel), HTTPS only, the managed
  `CachingOptimized` cache policy, and the site's `404.html` for missing
  pages;
- the CloudFront Function `formula-insights-directory-index` (`index.js`):
  `/seasons/2024/` serves `/seasons/2024/index.html`, and `/seasons/2024`
  redirects to `/seasons/2024/`;
- the GitHub OIDC provider and the role `formula-insights-publication`, which
  only a job of `fabriciolelis/formula-insights-api` running in its
  `public-site` environment can assume. The role can sync the bucket and
  invalidate the distribution, nothing else.

Every resource carries `project`, `environment = public-site`, `managed-by`
and `owner` through the provider's default tags, and no `expires-at`.

## Pricing

The distribution is pay-as-you-go. The account is on the AWS Free plan, which
cannot subscribe to a CloudFront flat-rate plan (issue #8). CloudFront's
always-free tier (1 TB out, 10 million requests and 2 million function
invocations a month) covers today's traffic. Once the account is upgraded,
subscribe the distribution to the flat-rate Free plan: it already uses a
cache policy and Origin Access Control, which the plan requires. The plan
also requires a WAF web ACL; it is included in the plan, but billed without
it, so the distribution has none until then.

## Before you start

Sign in as the IAM user and use the profile Terraform reads (ADR-011,
amendment of 2026-12-12):

```bash
aws login --profile formula-admin-login
export AWS_PROFILE=formula-admin
aws sts get-caller-identity
```

## Apply

Run from this directory:

```bash
terraform init
terraform plan -out=public-site.tfplan
```

Put the plan output in the pull request, after checking that it shows no
account ID (ARNs are only known after apply, so it should not). Then apply
the reviewed plan and delete it:

```bash
terraform apply public-site.tfplan
rm -f public-site.tfplan
```

A new distribution takes a few minutes to deploy.

## Check the site

1. Upload a test file and fetch it through the distribution, then directly
   from the bucket, which must refuse it:

   ```bash
   bucket="$(terraform output -raw site_bucket)"
   domain="$(terraform output -raw distribution_domain)"
   echo "public site test" > test.txt
   aws s3 cp test.txt "s3://$bucket/test.txt"
   curl -sS "https://$domain/test.txt"
   curl -sS -o /dev/null -w '%{http_code}\n' \
     "https://$bucket.s3.eu-north-1.amazonaws.com/test.txt"
   ```

   The first `curl` prints `public site test`; the second prints `403`.

2. Remove the test file: `aws s3 rm "s3://$bucket/test.txt"`, and
   `rm test.txt`.

3. Once the publication has uploaded the site (formula-insights-api issue
   #86), `https://$domain/seasons/2024/` shows the 2024 season page, and a
   missing page shows the site's 404 page with status 404.

## Connect the publication

The publication workflow of formula-insights-api needs, before issue #86:

1. A GitHub environment named `public-site` in formula-insights-api that only
   accepts deployments from `main` (Settings, Environments, "Deployment
   branches and tags": selected branches, `main`). Without that rule, a job
   on another branch could use the environment and assume the role.
2. The outputs as repository settings. `site_bucket`, `distribution_id` and
   `distribution_domain` can be variables. `publication_role_arn` holds the
   account ID, which stays out of public settings: store it as a secret.

## Teardown

1. Empty the bucket (`aws s3 rm "s3://$bucket" --recursive`); Terraform
   cannot delete a bucket with objects in it.
2. Plan the destroy, check that it lists only the resources above, then
   apply that plan (never `terraform destroy -auto-approve`):

   ```bash
   terraform plan -destroy -out=destroy.tfplan
   terraform apply destroy.tfplan
   rm -f destroy.tfplan
   ```

   CloudFront disables the distribution before it deletes it, so the destroy
   takes several minutes.
3. Remove the `public-site` environment and the settings of "Connect the
   publication" from formula-insights-api, and point visitors back to GitHub
   Pages if they were moved (issue #88).

`bootstrap/` stays: the budget and the state bucket go last (its README,
Teardown).
