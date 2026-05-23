# Demo: HCP Boundary + Terraform → AWS EC2

End-to-end demo: spin up an HCP Boundary cluster, point it at AWS EC2 instances
provisioned by Terraform, and broker SSH sessions to those instances using
short‑lived Boundary credentials — no public SSH keys on the operator's laptop.

> **Security note:** never paste real tokens/keys into chat or shared docs. If a
> credential is exposed, rotate it immediately. Use a sandbox AWS account.

---

## What you'll have at the end

- An **HCP Boundary** cluster (Plus tier — required for SSH targets + credential
  injection).
- An AWS sandbox with **N EC2 Ubuntu instances** tagged `boundary-demo=true`.
- A Boundary **`demo-org` → `aws-ec2`** scope hierarchy.
- An AWS **dynamic host catalog** that discovers those instances by tag.
- An **SSH target** that injects a private‑key credential into the session — the
  end user never sees the key.
- A `demo` user that can run `boundary connect ssh -target-id=...` and land on
  any discovered host.

---

## Architecture

```
                          ┌────────────────────────────────┐
       boundary CLI ────▶ │  HCP Boundary (managed)        │
       (demo user)        │  - org / project scopes        │
                          │  - AWS host catalog (plugin)   │
                          │  - SSH target + injected creds │
                          └──────────────┬─────────────────┘
                                         │ session proxied through
                                         ▼
                          ┌────────────────────────────────┐
                          │  AWS sandbox VPC (default)     │
                          │  ┌──────────────────────────┐  │
                          │  │ self-managed worker EC2  │  │
                          │  │ (boundary-enterprise)    │  │
                          │  └─────────────┬────────────┘  │
                          │                ▼               │
                          │  ┌──────────────┐ ┌──────────┐ │
                          │  │ EC2 target 0 │ │ target 1 │ │
                          │  │ tag: boundary│ │ tag: …   │ │
                          │  └──────────────┘ └──────────┘ │
                          └────────────────────────────────┘
```

---

## Prerequisites

| Tool | Install |
|---|---|
| `terraform` ≥ 1.7 | https://developer.hashicorp.com/terraform/install |
| `boundary` CLI ≥ 0.17 | https://developer.hashicorp.com/boundary/install |
| `aws` CLI | configured against a sandbox account |
| `jq` | standard |

Accounts: AWS, [HCP](https://portal.cloud.hashicorp.com).

---

## Step 1 — Create the HCP Boundary cluster (UI)

In the [HCP portal](https://portal.cloud.hashicorp.com):

1. **Boundary** → **Deploy Boundary**.
2. Tier: **Plus** (SSH targets and credential injection need Plus).
3. Set an **initial admin login name** and **password** — save both.
4. Wait for the cluster to be **Running**, then capture from the overview page:
   - **Cluster URL** (the `https://<id>.boundary.hashicorp.cloud` address)
   - **Cluster ID** — the `<id>` UUID portion of that URL (needed by the
     self-managed worker config).
   - **Global auth method ID** — in the Boundary **admin web UI**, switch the
     scope selector (top-left) to **Global** → **Auth Methods** → copy the
     `ampw_xxxxxxxxxx` of the password auth method created by HCP. **This is
     where your admin user lives** — do not use the org-scope auth method that
     Terraform creates later.

You now have everything the Terraform `boundary` provider needs.

---

## Step 2 — Provision AWS targets

This stack creates: an ED25519 SSH keypair (private key written to
`./boundary-demo.pem`), N tagged EC2 Ubuntu instances in the default VPC, and an
IAM user `boundary-host-catalog` with `ec2:DescribeInstances` whose access key
Boundary will use to enumerate hosts.

```bash
cd terraform/aws

export AWS_REGION="us-east-1"
# AWS_ACCESS_KEY_ID / AWS_SECRET_ACCESS_KEY from your sandbox admin profile

terraform init
terraform apply
```

Capture the outputs — you'll feed them into the next stack:

```bash
terraform output -raw boundary_aws_access_key_id
terraform output -raw boundary_aws_secret_access_key
terraform output -raw private_key_path
terraform output target_public_ips
```

---

## Step 3 — Configure Boundary (scopes, target, self-managed worker)

This stack also launches a small EC2 instance in your AWS sandbox that runs
`boundary-enterprise` as a self-managed **egress worker** — HCP Boundary needs
one to reach targets in your network. It registers itself via a controller-led
activation token baked into cloud-init.

```bash
cd ../boundary

export BOUNDARY_ADDR="https://<your-cluster>.boundary.hashicorp.cloud"

export TF_VAR_boundary_addr="$BOUNDARY_ADDR"
export TF_VAR_boundary_auth_method_id="ampw_xxxxxxxxxx"
export TF_VAR_boundary_admin_login="<admin login from step 1>"
export TF_VAR_boundary_admin_password="<admin password from step 1>"
export TF_VAR_hcp_boundary_cluster_id="<cluster UUID from step 1>"

# Reuse the IAM key the AWS stack just minted (for the host catalog plugin)
export TF_VAR_aws_access_key_id="$(cd ../aws && terraform output -raw boundary_aws_access_key_id)"
export TF_VAR_aws_secret_access_key="$(cd ../aws && terraform output -raw boundary_aws_secret_access_key)"

# AWS_ACCESS_KEY_ID / AWS_SECRET_ACCESS_KEY (admin) must still be in env so the
# stack can launch the worker EC2.

terraform init
terraform apply
```

After `apply`, give the worker ~2 minutes to install `boundary-enterprise`,
register itself, and show up in **HCP Boundary → Workers**. Confirm it's
healthy before continuing:

```bash
boundary workers list -recursive -addr="$BOUNDARY_ADDR"
```

---

## Step 4 — Connect as the demo user

```bash
export BOUNDARY_ADDR="https://<your-cluster>.boundary.hashicorp.cloud"
cd terraform/boundary

boundary authenticate password \
  -auth-method-id="$(terraform output -raw org_auth_method_id)" \
  -login-name=demo
# password: ChangeMe-Demo-1!   (or whatever you set in TF_VAR_demo_user_password)

# List targets you can reach
boundary targets list -recursive

# Open an SSH session — Boundary injects the key, you never see it
boundary connect ssh -target-id="$(terraform output -raw target_id)"
```

You should land on one of the EC2 instances as `ubuntu` without ever touching
the private key on disk.

The demo user can also use the Boundary **Desktop client** with the same
credentials.

---

## Cleanup

```bash
cd terraform/boundary && terraform destroy
cd ../aws            && terraform destroy
```

Then delete the HCP Boundary cluster from the portal.

---

## Notes

- **Worker placement:** HCP Boundary does **not** provide managed egress
  workers — every demo / production deployment needs at least one self-managed
  worker in your network. This demo runs one on a `t3.small` (boundary-enterprise
  needs >1 GiB RAM — `t3.micro` gets OOM-killed in a loop) registered via
  controller-led PKI. For private subnets, drop `associate_public_ip_address`
  and place the worker behind a NAT gateway (it only needs egress 443 to HCP).
- **Egress worker filter:** the target sets
  `egress_worker_filter = "\"aws\" in \"/tags/type\""` so sessions pin to our
  self-managed worker. Without it Boundary tries any worker, HCP-managed ones
  cannot egress to your VPC, and you get `No egress workers can handle this
  session`.
- **Credential rotation:** the AWS host catalog plugin is configured with
  `disable_credential_rotation = true` for demo simplicity. In production, drop
  that flag and let Boundary rotate the IAM key it was given.
- **Brokered vs injected:** the target uses `injected_application_credential_source_ids`
  so the end user never sees the SSH key. Switch to `brokered_credential_source_ids`
  if you want the key returned to the client (e.g. for non‑SSH tools).
