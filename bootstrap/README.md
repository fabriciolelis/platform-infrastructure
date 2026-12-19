# Bootstrap: Terraform state and cost controls

Creates, in eu-north-1, the first always-on resources of ADR-011:

- the S3 bucket `formula-insights-terraform-state-745d74`, which holds the
  Terraform state of every configuration in this repository: versioned,
  encrypted with SSE-S3, public access blocked, reachable only over TLS,
  locked with `use_lockfile`
  (no DynamoDB table);
- the AWS Budget `formula-insights-monthly`: USD 20 of actual monthly cost,
  counted before credits, with e-mail alerts to the budget owner at 50, 80
  and 100% (`runbooks/aws-cost-control.md` in platform-docs).

Every resource carries `project`, `environment = public-site`, `managed-by`
and `owner` through the provider's default tags, and no `expires-at`.

The account ID and the budget e-mail stay out of Git. The e-mail goes in
`terraform.tfvars`, which Git ignores; the variable is sensitive, so plans
print it as `(sensitive value)`. Sensitive only hides it on screen: the
e-mail is stored in the state, in the private, encrypted state bucket.

## Before you start

- Sign in as the IAM user and use the profile Terraform reads (ADR-011,
  amendment of 2026-12-12):

  ```bash
  aws login --profile formula-admin-login
  export AWS_PROFILE=formula-admin
  aws sts get-caller-identity
  ```

- Set the e-mail: `cp terraform.tfvars.example terraform.tfvars`, then edit
  `terraform.tfvars`. `plan` refuses the example address, which reaches no
  one.

## First apply

The bucket that will hold this configuration's state does not exist yet, so
the first apply runs with local state, then moves the state into the bucket.
Run from this directory:

1. Set the backend aside and initialize with local state:

   ```bash
   mv backend.tf backend.tf.off
   terraform init
   ```

2. Plan, and put the plan output in the pull request (check that it shows no
   account ID or e-mail):

   ```bash
   terraform plan -out=bootstrap.tfplan
   ```

3. Apply the reviewed plan:

   ```bash
   terraform apply bootstrap.tfplan
   ```

4. Bring the backend back and move the state into the bucket; answer `yes`
   when Terraform asks to copy the existing state:

   ```bash
   mv backend.tf.off backend.tf
   terraform init -migrate-state
   ```

5. Check that the state is in the bucket and that nothing is left to change,
   then delete the local copies:

   ```bash
   aws s3 ls s3://formula-insights-terraform-state-745d74/bootstrap/
   terraform plan
   rm -f terraform.tfstate terraform.tfstate.backup bootstrap.tfplan
   ```

Later changes run `terraform init`, `plan` and `apply` as usual: the state is
read from and locked in the bucket.

## Check the alerts

AWS Budgets delivers its e-mails through AWS User Notifications, which sends
nothing to an address it has not verified. After the first apply with a new
address, AWS sends a "Verify ... for AWS accountId ..." e-mail to it: sign in
to the console with the account and open its "Verify email" link within 12
hours. One verification covers every alert of the budget. To read whether
the address is verified (`active`) or still waiting (`inactive`):

```bash
aws notificationscontacts list-email-contacts --region us-east-1 \
  --query 'emailContacts[].[name,status]' --output text
```

AWS Budgets has no test button, and an alert fires only when the cost goes
past its threshold, a few times a day at most. To prove that an alert reaches
the e-mail, add for one apply a fourth notification of actual cost greater
than USD 0.01 (`threshold = 0.01`, `threshold_type = "ABSOLUTE_VALUE"`), wait
up to a day for the e-mail, then remove it and apply again.

The test proves something only once the e-mail is in hand. While the month's
actual cost is still zero, no alert fires: run the test again once the
account has a cost. If a notification is already in `ALARM` and no e-mail
came, change its threshold (for example to 0.02) so AWS creates a new one,
instead of waiting for the old one to send again.

## Activate the cost allocation tag

The runbook asks for `environment` as a cost allocation tag, so Cost Explorer
can tell `public-site` from `dev`. AWS lists a tag key only after a tagged
resource exists, up to a day after the apply. Then, in the Billing console,
under "Cost allocation tags", activate `environment`.

## Teardown

The budget and the bucket stay while any AWS resource exists in the account
(lab design, "Always-on public site resources", Teardown). Remove them last,
only when no other Terraform configuration keeps its state in the bucket:

1. Move the state back to the local disk: `mv backend.tf backend.tf.off`,
   then `terraform init -migrate-state` and answer `yes`.
2. Remove the `prevent_destroy` lifecycle block from `aws_s3_bucket.state` in
   `main.tf`.
3. Empty the bucket, every object version and delete marker included,
   because the bucket is versioned (for example in the S3 console, "Empty").
4. Plan the destroy, check that it lists only the bucket, its settings and
   the budget, then apply that plan (never `terraform destroy
   -auto-approve`):

   ```bash
   terraform plan -destroy -out=destroy.tfplan
   terraform apply destroy.tfplan
   ```
5. Check in the console and in Cost Explorer that no `environment =
   public-site` resource is left, then delete the local `terraform.tfstate`.
