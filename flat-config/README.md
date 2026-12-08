# flat-config

[← Back to overview](../README.md)

**The whole stack in one root module and one state file, with environments
selected at `init` and `plan` time.**

This was the first lab. It works, but one state means one blast radius: a
mistake in any resource can affect all of them. That limit led to
[component-architecture](../component-architecture/README.md).

---

## What it builds

All in a single configuration, in `us-east-1`:

- EC2 key pair (`terraform_data` + AWS CLI, see the [SSH key decision](../component-architecture/README.md#why-the-ssh-key-uses-provisioners))
- Security groups for the load balancer and the instances
- A standalone EC2 instance and a launch template + Auto Scaling group
- An Application Load Balancer with listener, target group and rule
- An S3 bucket and DynamoDB table for remote state

---

## How environments are separated

| Mechanism | Files | What it controls |
|---|---|---|
| Partial backend configuration | [`backends/*.hcl`](backends/) | Which state file `init` connects to |
| Variable files | [`envs/*.tfvars.example`](envs/) | Names, CIDRs and regions per environment |
| Workspaces | `workspace_key_prefix` in the backend files | A separate state per workspace under one key |

[`backend.tf`](backend.tf) also documents the other AWS backend options
(S3 with a DynamoDB lock, cross-account state, workspaces, PostgreSQL).

---

## Usage

```bash
cd flat-config
cp envs/dev.tfvars.example envs/dev.tfvars     # fill in your CIDRs

terraform init -reconfigure -backend-config=backends/dev.hcl
terraform plan  -var-file=envs/dev.tfvars
terraform apply -var-file=envs/dev.tfvars
```

> [!NOTE]
> `AWS_PROFILE` must be set in the shell: the key pair is created through the
> AWS CLI.
