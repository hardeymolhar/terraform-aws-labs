# component-architecture

[← Back to overview](../README.md)

**One AWS web stack split into seven Terraform components, each with its own
state, connected only through outputs.**

> [!TIP]
> **Milestone `v0.1.0-file-layout`:** every component is deployed and tested.
> Next step: refactor the duplicated code into reusable modules.

**Contents:** [Overview](#overview) · [Architecture](#architecture) · [Quick start](#quick-start) · [Teardown](#teardown) · [Design decisions](#design-decisions) · [Lessons learnt](#lessons-learnt)

---

## Overview

Each leaf folder is its own root module, with its own state file in the S3
bucket under a key equal to its path.

```
component-architecture/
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

**Proof it works:** after deploying, the state bucket holds one state file per
component, stored under its folder path (plus a `.tflock` file while a run
holds the lock: [see it block a second run](#why-state-locking-needs-no-dynamodb-table)).

![AWS S3 console: the state bucket holds a separate terraform.tfstate under global/s3, stage/network, stage/ssh-key and stage/services/webserver-single](../docs/images/s3-state-per-component.gif)

**The trade-off:** a bad change can only break one component, but Terraform
no longer knows the order between them. You apply them in the order shown
below. Modules will remove the duplication; Terragrunt could automate the order.

---

## Architecture

### Terraform view: who reads what from whom

- **Boxes** are component folders, each with its own state in the `global/s3` bucket.
- **Arrow A → B:** B reads A's outputs through `terraform_remote_state`, so **A is applied first**.
- **Arrow colour** shows who provides the data: blue network, purple ssh-key, teal mysql, green alb.

```mermaid
%%{init: {"flowchart": {"curve": "basis", "nodeSpacing": 40, "rankSpacing": 90}}}%%
flowchart LR
    subgraph L0["Apply step 0 · bootstrap"]
        s3[("global/s3<br/>stores the state of<br/>every component")]
    end

    subgraph L1["Apply step 1 · any order"]
        direction TB
        network("network<br/>VPC lookups + security groups<br/>owns server_port")
        sshkey("ssh-key<br/>EC2 key pair")
        mysql[("mysql<br/>RDS MySQL")]
    end

    subgraph L2["Apply step 2"]
        alb("alb<br/>load balancer + target group")
    end

    subgraph L3["Apply step 3"]
        direction TB
        cluster("webserver-cluster<br/>Auto Scaling group")
        single("webserver-single<br/>one EC2 instance")
    end

    network -- "A · subnets + ALB SG" --> alb
    network -- "B · subnets + instance SG" --> cluster
    network -- "C · instance SG + port" --> single
    alb -- "D · target group" --> cluster
    sshkey -- "E · key name" --> cluster
    sshkey -- "F · key name + .pem" --> single
    mysql -- "G · DB address" --> cluster
    mysql -- "H · DB address" --> single

    linkStyle 0,1,2 stroke:#1F6FEB,stroke-width:2px
    linkStyle 3 stroke:#1A7F37,stroke-width:2px
    linkStyle 4,5 stroke:#8250DF,stroke-width:2px
    linkStyle 6,7 stroke:#0E7C86,stroke-width:2px

    classDef state fill:#7B42BC,stroke:#5C2D91,color:#fff
    classDef base fill:#E8F1FB,stroke:#1F6FEB,color:#0B3D91
    classDef lbc fill:#E6F6EC,stroke:#1A7F37,color:#0F5323
    classDef svc fill:#FFF4E5,stroke:#D97706,color:#7C2D12
    class s3 state
    class network,sshkey,mysql base
    class alb lbc
    class cluster,single svc
```

### AWS view: what gets built and how traffic flows

Each box names the component that builds it.

```mermaid
%%{init: {"flowchart": {"curve": "basis", "nodeSpacing": 40, "rankSpacing": 70}}}%%
flowchart LR
    client(["Browser<br/>allowed CIDR"])
    admin(["You<br/>SSH CIDR"])

    subgraph vpc["Default VPC · eu-north-1"]
        direction LR
        lb("Application Load Balancer<br/>built by: alb")
        tg("Target group<br/>built by: alb")
        asg("Auto Scaling group<br/>built by: webserver-cluster")
        ec2("Standalone EC2<br/>built by: webserver-single")
        db[("RDS MySQL<br/>built by: mysql")]
    end

    client -- "1 · HTTP :server_port" --> lb
    lb -- "2 · forward" --> tg
    tg -- "3 · healthy instances only" --> asg
    admin -- "SSH :22 + .pem" --> asg
    admin -- "SSH :22 + .pem" --> ec2
    asg -. "DB address printed on page" .-> db
    ec2 -. "DB address printed on page" .-> db

    linkStyle 0,1,2 stroke:#1A7F37,stroke-width:2px
    linkStyle 3,4 stroke:#8250DF,stroke-width:2px

    classDef ext fill:#F6F8FA,stroke:#57606A,color:#24292F
    classDef lbc fill:#E6F6EC,stroke:#1A7F37,color:#0F5323
    classDef svc fill:#FFF4E5,stroke:#D97706,color:#7C2D12
    classDef base fill:#E8F1FB,stroke:#1F6FEB,color:#0B3D91
    class client,admin ext
    class lb,tg lbc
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

---

## Quick start

### Prerequisites

> [!IMPORTANT]
> - `AWS_PROFILE` exported in your shell. The ssh-key component calls the AWS CLI, which needs it too.
> - The default VPC exists in eu-north-1 (`aws ec2 create-default-vpc` if not).
> - `stage/network/terraform.tfvars.example` copied to `terraform.tfvars` with your own CIDRs. They control who can SSH in and reach the load balancer.

### Deploy

```bash
cd component-architecture

# 0. state bucket (see the chicken-and-egg note in global/s3/main.tf)
cd global/s3 && terraform init && terraform apply

# 1. no dependencies, any order
cd ../../stage/network   && terraform init && terraform apply
cd ../ssh-key            && terraform init && terraform apply
cd ../data-stores/mysql  && terraform init && terraform apply   # prompts for db_password

# 2. needs network
cd ../../services/alb    && terraform init && terraform apply

# 3. needs network, ssh-key, mysql (and alb for the cluster)
cd ../webserver-cluster  && terraform init && terraform apply
cd ../webserver-single   && terraform init && terraform apply
```

### Test

```bash
cd component-architecture/stage/services/alb  && curl "$(terraform output -raw alb_url)"
cd ../webserver-single                        && curl "$(terraform output -raw web_url)"
```

Instances need a minute or two to start their web server and pass the health check.
Until then the load balancer returns 404 and the instance URL times out.

> [!NOTE]
> `Unsupported attribute` on `data.terraform_remote_state.<name>.outputs`
> means the upstream component hasn't been applied yet. Apply it first.

---

## Teardown

> [!WARNING]
> Destroy in reverse order. Each state file must be gone before the bucket can be removed.

```bash
cd component-architecture/stage/services/webserver-single  && terraform destroy
cd ../webserver-cluster      && terraform destroy
cd ../alb                    && terraform destroy
cd ../../data-stores/mysql   && terraform destroy   # final snapshot unless skip_final_snapshot = true
cd ../../ssh-key             && terraform destroy   # also deletes ~/.ssh/aws/<name>.pem
cd ../network                && terraform destroy
cd ../../global/s3
# comment the backend block out, pull state local, then destroy
terraform init -migrate-state && terraform destroy
```

---

## Design decisions

### Why state locking needs no DynamoDB table

Two Terraform runs that write the same state at the same time can corrupt it.
The usual fix is a DynamoDB lock table, which is one more resource to create,
pay for and tear down.

Instead, each backend sets `use_lockfile = true` ([`backends.tf`](stage/network/backends.tf#L7)).
Terraform 1.10+ then takes the lock by writing a `.tflock` object next to the
state, and S3 only accepts that write if no lock exists yet.

**Proof it works:** in the terminal, `terraform destroy` starts on `stage/network`
and holds the lock. While it runs, a second `terraform plan` on the same
component is refused (S3 returns `412 PreconditionFailed`), and Terraform
reports who holds the lock and why.

![Editor with the terminal below: terraform destroy runs on stage/network; a second terraform plan fails with "Error acquiring the state lock", showing the lock ID, the state path, Operation OperationTypeApply and who holds it](../docs/images/state-lock-poc-full.gif)

For whoever runs the code, a clash fails fast with a clear message instead of
silently overwriting someone's changes, and there is no lock table to
bootstrap before the first `apply`. This is HashiCorp's documented S3 locking
method; the DynamoDB option is deprecated.

**Trade-offs**

| Trade-off | Impact | Mitigation |
|---|---|---|
| Needs Terraform 1.10 or later | Older CLIs can't take the lock | `required_version = "~> 1.12"` in every component ([example](stage/network/main.tf#L14)) |
| A crashed run can leave its lock behind | Everyone else is blocked on that component | `terraform force-unlock <ID>`, using the ID from the error |
| ✅ No DynamoDB table | Nothing extra to create, pay for or destroy | – |

**Exit path:** if state moves to HCP Terraform, locking is built in and the
`backend "s3"` block, including `use_lockfile`, is replaced by a `cloud` block.

### Why the SSH key uses provisioners

The sandbox IAM policy blocks the API call `aws_key_pair` needs, but allows
the call that makes AWS create the key. Terraform has no resource for that
call, so this component runs it through the AWS CLI.

```mermaid
%%{init: {"flowchart": {"curve": "basis"}}}%%
flowchart LR
    tf("terraform apply")

    tf -- "standard way:<br/>aws_key_pair" --> imp("ec2:ImportKeyPair<br/>upload my public key")
    imp --> deny("❌ UnauthorizedOperation<br/>denied by sandbox IAM")

    tf -- "this lab:<br/>terraform_data + local-exec" --> cr("ec2:CreateKeyPair<br/>AWS generates the key")
    cr --> ok("✅ key pair created<br/>private key returned once")

    classDef entry fill:#F6F8FA,stroke:#57606A,color:#24292F
    classDef bad fill:#FFEBE9,stroke:#CF222E,color:#82071E
    classDef good fill:#DAFBE1,stroke:#1A7F37,color:#0F5323
    class tf entry
    class imp,deny bad
    class cr,ok good
```

**How it works**

```mermaid
%%{init: {"flowchart": {"curve": "basis"}}}%%
flowchart LR
    s1("1 · terraform_data<br/>holds key name,<br/>region and file path")
    s2("2 · local-exec runs<br/>aws ec2 create-key-pair")
    keypair[("Key pair in AWS")]
    pem[("Private key saved to<br/>~/.ssh/aws/name.pem")]
    s3("3 · outputs<br/>key_name, key_path")
    s4("4 · web servers read them<br/>via terraform_remote_state")

    s1 -- "then" --> s2
    s2 -- "creates" --> keypair
    s2 -- "saves" --> pem
    s2 -- "then" --> s3
    s3 -- "then" --> s4

    classDef step fill:#E8F1FB,stroke:#1F6FEB,color:#0B3D91
    classDef thing fill:#F6F8FA,stroke:#57606A,color:#24292F
    class s1,s2,s3,s4 step
    class keypair,pem thing
```

<sub>Code: [step 1](stage/ssh-key/main.tf#L39-L48) · [step 2](stage/ssh-key/main.tf#L52-L67) · [step 3](stage/ssh-key/outputs.tf) · [step 4](stage/services/webserver-cluster/main.tf#L104)</sub>

**Trade-offs**

| Trade-off | Impact | Mitigation |
|---|---|---|
| HashiCorp calls provisioners a last resort | The key isn't declared as a resource | Kept in its own small component |
| No drift detection, no `terraform import` | A key deleted outside Terraform goes unnoticed | `terraform apply -replace=terraform_data.key_pair` recreates it |
| The machine running `apply` needs the AWS CLI and `AWS_PROFILE` | Extra dependency | Listed in [Prerequisites](#prerequisites) |
| ✅ The private key never enters Terraform state | Safer than `tls_private_key` | – |

**Exit path:** once the IAM restriction is lifted, switch to `tls_private_key`
+ `aws_key_pair` and keep the same output names, so no consumer changes.

### Other deliberate choices

- **Both security groups live in network.** The instance group's rule references the ALB group, and two compute components share the instance group.
- **`server_port` is defined once** in `network/var.tf` and exported, so the security groups, listener, target group and boot script all read the same value.
- **`t3.micro`, not `t2.micro`.** t2 is not offered in eu-north-1.
- **The ALB listens on `server_port`, not 80**, so one variable drives the whole request path.
- **The cluster serves the page with python3, the single instance with busybox.** busybox.net doesn't answer AWS addresses, so Terraform copies busybox to the single instance over SSH. Auto Scaling launches servers when Terraform isn't running, so the cluster uses python3, which ships with Amazon Linux 2023 ([`user-data.sh`](stage/services/webserver-cluster/user-data.sh)). See [Lessons learnt](#lessons-learnt). If busybox is hosted where instances can download it (for example S3), both can use it again.
- **The page in `user-data.sh` is duplicated** in both web server components. Removing that duplication is the job of the modules step.

---

## Lessons learnt

What broke while building this lab, and how I fixed it.

**The load balancer returned 502.** The cluster's servers never started a web
server, so they failed every health check and Auto Scaling replaced them in a loop.

**Why:** the boot script waited for busybox to be copied in over SSH. Nothing in
this component copies it, and Auto Scaling launches servers when Terraform isn't
running, so the file never arrived.

**What I tried:** I kept getting busybox onto the servers by hand, but every
replacement server started without it, so the failure kept coming back. That
pushed me to look for a web server already on the image. python3 ships with
Amazon Linux 2023: it would have saved the manual installs had I known earlier.

Before ([`user-data.sh`](https://github.com/hardeymolhar/terraform-aws-labs/blob/e0aa0b1/component-architecture/stage/services/webserver-cluster/user-data.sh#L5-L32)):

```bash
# Wait for Terraform to push busybox over SSH (up to 10 minutes)
for i in $(seq 1 120); do
  [ -s /tmp/busybox ] && break
  sleep 5
done
install -m 755 /tmp/busybox /usr/local/bin/busybox   # fails: the file never arrives
...
nohup /usr/local/bin/busybox httpd -f -p "${server_port}" ... &
```

After ([`user-data.sh`](stage/services/webserver-cluster/user-data.sh#L22-L24)):

```bash
# python3 ships with Amazon Linux 2023: nothing to download or push
nohup python3 -m http.server "${server_port}" --directory /var/www ... &
```

**Result:** new servers serve the page as soon as they boot. An instance refresh
replaced the broken ones, and both targets are healthy:

```console
$ curl http://<alb_dns_name>:8080
<h1>Hello, World</h1>
<p>DB address: mydbinstance.cf48mgs20rsd.eu-north-1.rds.amazonaws.com</p>
<p>DB port: 3306</p>
```
