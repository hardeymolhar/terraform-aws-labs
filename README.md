# terraform-aws-labs

Hands-on practice toward the **HashiCorp Certified: Terraform Associate
(TA-004)** exam. The subject is Terraform itself: state, backends, root
modules, data flow between configurations, provisioners and the CLI workflow.
AWS is only the provider used to exercise them.

| Lab | What it practises |
|---|---|
| [`aws/`](aws/) | One root module, environments isolated with workspaces and partial backend configs (`backends/*.hcl`, `envs/*.tfvars`) |
| [`aws-file-layout/`](aws-file-layout/) | State isolated **per component folder**, each its own root module, wired together with `terraform_remote_state` |

The rest of this README covers `aws-file-layout/`. Paths below are relative to
that folder.

**Milestone (tag `v0.1.0-file-layout`):** every component has been deployed
and tested successfully. Next step: extract the duplicated code into reusable
modules.

## aws-file-layout: one state per component

```
aws-file-layout/
├── global/
│   └── s3/                       state bucket; applied first, changed rarely
└── stage/
    ├── network/                  default VPC lookups + BOTH security groups
    ├── ssh-key/                  EC2 key pair + ~/.ssh/aws/<name>.pem
    ├── data-stores/
    │   └── mysql/                RDS MySQL
    └── services/
        ├── alb/                  load balancer, listener, target group, rule
        ├── webserver-cluster/    launch template + Auto Scaling group
        └── webserver-single/     one standalone EC2 instance
```

Every leaf folder is its own root module with its own state file in the
bucket, under a key equal to its path. Terraform builds a dependency graph
only inside one root module, so the order below is **not enforced by
anything**. That is the trade-off: blast-radius isolation in exchange for
manual ordering. Modules, the next step, remove the duplication; Terragrunt
removes the manual ordering.

## Terraform concepts practised

| TA-004 area | Where it shows up |
|---|---|
| Remote state, S3 backend | every `backends.tf`; `global/s3` bootstraps the bucket |
| State locking | `use_lockfile = true` (native S3 lock file, no DynamoDB table) |
| Moving state between backends | `terraform init -migrate-state` in `global/s3` |
| State isolation, blast radius | one root module and one state key per folder |
| Reading another configuration's outputs | `data "terraform_remote_state"` in alb and both webservers |
| Outputs as a contract | each folder's `outputs.tf` (table below) |
| Input variables, `.tfvars`, validation, `sensitive` | `network/terraform.tfvars`, `alb/var.tf` validation, `mysql` `db_password` |
| Data sources | default VPC/subnets, AMI lookup, `aws_caller_identity` |
| Built-in functions | `templatefile`, `base64encode`, `pathexpand` |
| Resource lifecycle | `create_before_destroy`, `replace_triggered_by` |
| `terraform_data`, `triggers_replace` | ssh-key, webserver-single |
| Provisioners (`local-exec`, `file`, `remote-exec`, destroy-time) | ssh-key, webserver-single |
| Version constraints, dependency lock file | `required_version`, `required_providers`, committed `.terraform.lock.hcl` |
| Core workflow | `init`, `plan -out`, `apply`, `output -raw`, `destroy` |

## Why the SSH key uses provisioners, not `aws_key_pair`

The idiomatic way to give EC2 a key is `aws_key_pair` (often fed by
`tls_private_key`). That resource can only **upload an existing public key**,
which calls `ec2:ImportKeyPair`. The IAM policy of the sandbox account this
lab runs in denies that action, so `terraform apply` failed with
`UnauthorizedOperation` on `ImportKeyPair`.

The same policy allows `ec2:CreateKeyPair`, where AWS generates the key pair
and returns the private key once. The AWS provider has no resource that calls
CreateKeyPair, so `stage/ssh-key` wraps the AWS CLI in Terraform:

- A `terraform_data` resource holds the key name, region and local path in
  `input`. `triggers_replace` recreates the key when the name or region
  changes.
- A create-time `local-exec` provisioner runs `aws ec2 create-key-pair`
  (ed25519) and writes the private key to `~/.ssh/aws/<name>.pem` with mode
  400.
- A destroy-time `local-exec` provisioner (`when = destroy`) deletes the key in
  AWS and the local file. It reads its values through `self.input`, because a
  destroy-time provisioner may only reference `self`.
- `key_name` and `key_path` are exported as outputs, so the compute components
  consume the key through `terraform_remote_state` like any other resource.

Trade-offs, and why this is a workaround rather than the default:

- HashiCorp documents provisioners as a last resort. Terraform does not model
  the key pair itself: it cannot detect drift if the key is deleted outside
  Terraform, and `terraform import` does not apply.
- Whatever runs `apply` needs the AWS CLI and the same credentials
  (`AWS_PROFILE`) in its environment.
- One upside: the private key never enters Terraform state, which it would
  with `tls_private_key`.

If the IAM restriction is lifted, replace the component with `tls_private_key`
+ `aws_key_pair` (or `aws_key_pair` with a local `.pub`), and keep the same
output names so no consumer changes.

## Component contracts

Cross-folder references go one way only: a producer declares an `output`, a
consumer reads it with `data "terraform_remote_state"`. Nothing references
another folder's resources directly.

The architecture is shown twice: first how the Terraform components depend on
each other, then what those components build in AWS once applied.

### 1. Terraform view: who reads what from whom

How to read it:

- **Boxes** are component folders. Each one is a separate root module with its
  own state file.
- **Solid arrow A → B**: B reads A's outputs through `terraform_remote_state`,
  so **A must be applied before B**. The label says what B does with the data,
  and the outputs it reads are in [square brackets].
- **Dotted arrows**: every component stores its state in the bucket from
  `global/s3`, and the `terraform_remote_state` reads go through that bucket.
- The numbered groups are the apply order (reverse it to destroy).

```mermaid
flowchart LR
    subgraph L0["0 · Bootstrap"]
        s3[("global/s3<br/>S3 bucket that holds<br/>every component's state")]
    end

    subgraph L1["1 · Foundation: no dependencies, any order"]
        direction TB
        network["network<br/>VPC + subnet lookups<br/>ALB and instance security groups<br/>defines server_port once"]
        sshkey["ssh-key<br/>EC2 key pair created by<br/>terraform_data + local-exec"]
        mysql[("mysql<br/>RDS MySQL database")]
    end

    subgraph L2["2 · Load balancer"]
        alb["alb<br/>ALB + listener on server_port<br/>target group + listener rule"]
    end

    subgraph L3["3 · Compute"]
        direction TB
        cluster["webserver-cluster<br/>launch template +<br/>Auto Scaling group"]
        single["webserver-single<br/>one standalone EC2 instance"]
    end

    s3 -. "state files" .- L1
    s3 -. "state files" .- L2
    s3 -. "state files" .- L3

    network -- "places the ALB in the subnets,<br/>attaches the ALB security group,<br/>target group listens on server_port<br/>[vpc_id, subnet_ids,<br/>alb_security_group_id, server_port]" --> alb

    network -- "launches instances in the subnets<br/>with the instance security group;<br/>httpd listens on server_port<br/>[subnet_ids, instance_security_group_id,<br/>server_port]" --> cluster

    network -- "attaches the instance security group;<br/>httpd listens on server_port<br/>[instance_security_group_id, server_port]" --> single

    alb -- "ASG registers its instances<br/>in the ALB target group<br/>[target_group_arn, alb_url]" --> cluster

    sshkey -- "instances launch with the key<br/>[key_name]" --> cluster

    sshkey -- "instance launches with the key;<br/>Terraform SSHes in with the .pem<br/>[key_name, key_path]" --> single

    mysql -- "boot script writes the DB<br/>endpoint into the web page<br/>[address, port]" --> cluster

    mysql -- "boot script writes the DB<br/>endpoint into the web page<br/>[address, port]" --> single

    classDef state fill:#7B42BC,stroke:#5C2D91,color:#fff
    classDef base fill:#E8F1FB,stroke:#1F6FEB,color:#0B3D91
    classDef lb fill:#E6F6EC,stroke:#1A7F37,color:#0F5323
    classDef svc fill:#FFF4E5,stroke:#D97706,color:#7C2D12
    class s3 state
    class network,sshkey,mysql base
    class alb lb
    class cluster,single svc
```

### 2. AWS view: what gets built and how traffic flows

Each box is labelled with the component that creates it, so you can match it
to the Terraform view above.

```mermaid
flowchart LR
    client(["Browser<br/>from an allowed CIDR"])
    admin(["You<br/>from an SSH CIDR"])

    subgraph vpc["Default VPC, eu-north-1"]
        direction LR
        lb["Application Load Balancer<br/>listener on server_port<br/>(alb)"]
        tg["Target group<br/>health check on /<br/>(alb)"]
        asg["Auto Scaling group<br/>EC2 instances running busybox httpd<br/>(webserver-cluster)"]
        ec2["Standalone EC2 instance<br/>busybox httpd<br/>(webserver-single)"]
        db[("RDS MySQL<br/>(mysql)")]
    end

    client -- "HTTP :server_port<br/>allowed by ALB security group" --> lb
    lb -- "forwards" --> tg
    tg -- "routes to healthy instances,<br/>allowed by instance security group<br/>(source: ALB security group only)" --> asg
    client -- "HTTP :server_port direct<br/>allowed by instance security group" --> ec2
    admin -- "SSH :22 with the ssh-key .pem" --> asg
    admin -- "SSH :22 with the ssh-key .pem" --> ec2
    asg -. "page shows DB endpoint" .-> db
    ec2 -. "page shows DB endpoint" .-> db

    classDef ext fill:#F6F8FA,stroke:#57606A,color:#24292F
    classDef lb fill:#E6F6EC,stroke:#1A7F37,color:#0F5323
    classDef svc fill:#FFF4E5,stroke:#D97706,color:#7C2D12
    classDef base fill:#E8F1FB,stroke:#1F6FEB,color:#0B3D91
    class client,admin ext
    class lb,tg lb
    class asg,ec2 svc
    class db base
```

<details>
<summary>Full list of outputs per component</summary>

| Component | Reads from | Exports |
|---|---|---|
| global/s3 | – | s3_bucket_name, s3_bucket_arn, region |
| network | – | vpc_id, subnet_ids, availability_zones, alb_security_group_id, instance_security_group_id, server_port |
| ssh-key | – | key_name, key_path |
| mysql | – | address, port, host, db_instance_endpoint |
| alb | network | alb_dns_name, alb_url, target_group_arn, listener_arn |
| webserver-cluster | network, ssh-key, alb, mysql | asg_name, alb_url |
| webserver-single | network, ssh-key, mysql | public_ip, web_url, ssh_command |

</details>

`server_port` is needed by the security groups, the listener and target
group, and the boot script. It is set once in `network/var.tf` and exported,
so every consumer reads the same value instead of repeating it.

## Prerequisites

- `AWS_PROFILE=aws-project` exported (it is in `~/.zshrc`). The ssh-key
  component shells out to the AWS CLI, which needs it too.
- The default VPC in eu-north-1 exists (`aws ec2 create-default-vpc` if not).
- Copy `network/terraform.tfvars.example` to `network/terraform.tfvars`
  (gitignored). It lists the CIDRs allowed to SSH in and to reach
  httpd. The ALB only accepts traffic from those CIDRs as well.

## Deploy order

```bash
cd aws-file-layout

# 1. state bucket (already done; see the chicken-and-egg note in global/s3/main.tf)
cd global/s3 && terraform init && terraform apply

# 2. no dependencies, any order
cd ../../stage/network   && terraform init && terraform apply
cd ../ssh-key            && terraform init && terraform apply
cd ../data-stores/mysql  && terraform init && terraform apply   # prompts for db_password

# 3. needs network
cd ../../services/alb    && terraform init && terraform apply

# 4. needs network, ssh-key, alb, mysql / network, ssh-key, mysql
cd ../webserver-cluster  && terraform init && terraform apply
cd ../webserver-single   && terraform init && terraform apply
```

Test:

```bash
cd aws-file-layout/stage/services/alb              && curl "$(terraform output -raw alb_url)"
cd ../webserver-single             && curl "$(terraform output -raw web_url)"
```

Instances take a minute or two to download busybox and pass the health check.
Until then the ALB returns 404 (no healthy target) and the direct URL times out.

If a downstream folder is planned before its upstream exists, the error is
`Unsupported attribute` on `data.terraform_remote_state.<name>.outputs`: the
state file it reads is empty. Apply the upstream first.

## Teardown

Reverse order. Each state file must be gone before the bucket can be removed.

```bash
cd aws-file-layout/stage/services/webserver-single  && terraform destroy
cd ../webserver-cluster             && terraform destroy
cd ../alb                           && terraform destroy
cd ../../data-stores/mysql          && terraform destroy   # final snapshot unless skip_final_snapshot = true
cd ../../ssh-key                    && terraform destroy   # also deletes ~/.ssh/aws/<name>.pem
cd ../network                       && terraform destroy
cd ../../global/s3
# comment the backend block out, pull state local, then destroy
terraform init -migrate-state && terraform destroy
```

## Deliberate choices

- **No DynamoDB lock table.** Terraform 1.10+ locks with a `.tflock` object in
  S3 (`use_lockfile = true`).
- **Both security groups in network.** The instance group's rule references
  the ALB group, and the instance group is shared by two compute components.
  One state keeps that in one graph.
- **`t3.micro`, not `t2.micro`.** t2 does not exist in eu-north-1.
- **`vpc_zone_identifier`, not `availability_zones`, on the ASG.** Same
  result in the default VPC, read from network instead of a second lookup.
- **`user-data.sh` is duplicated** in webserver-cluster and webserver-single.
  Without modules each component is self-contained. The duplication is the
  problem the module step solves.
- **The ALB listens on `server_port`, not 80**, so one variable drives the
  whole request path. `alb_url` includes the port.
