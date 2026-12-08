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

| Skill | Why it matters | See it in the code |
|---|---|---|
| **Remote state with locking** | A team can share state safely, with no two applies at once | [`backends.tf` L2-L8](aws-file-layout/stage/network/backends.tf#L2-L8) |
| **State isolation** | A bad change to one component can't break the rest | [folder layout](#aws-file-layout-one-state-per-component) |
| **Component architecture** | Seven independent configurations linked only through outputs and `terraform_remote_state` | [`webserver-cluster/main.tf` L29-L63](aws-file-layout/stage/services/webserver-cluster/main.tf#L29-L63) |
| **Zero-downtime replacement** | `create_before_destroy` on the launch template behind an Auto Scaling group and a load balancer | [`webserver-cluster/main.tf` L111-L113](aws-file-layout/stage/services/webserver-cluster/main.tf#L111-L113) |
| **Working within IAM limits** | A blocked API call worked around, with the trade-offs written down | [SSH key section](#why-the-ssh-key-uses-provisioners-not-aws_key_pair) |
| **Reproducible builds** | Pinned versions, committed lock files, no secrets or state in git | [version pins](aws-file-layout/stage/services/webserver-cluster/main.tf#L11-L20), [`.gitignore`](.gitignore) |

## Why the SSH key uses provisioners, not `aws_key_pair`

The sandbox account's IAM policy blocks the API call that `aws_key_pair`
depends on, but allows a different call that creates a key. Terraform has no
resource for that second call, so this lab makes it through the AWS CLI.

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

| | `aws_key_pair` (standard) | `terraform_data` + `local-exec` (used here) |
|---|---|---|
| AWS API call | `ec2:ImportKeyPair` | `ec2:CreateKeyPair` |
| Allowed by the sandbox IAM policy | ❌ `UnauthorizedOperation` | ✅ |
| Who generates the key | You (a local `.pub`, or `tls_private_key`) | AWS, which returns the private key once |
| Private key stored in Terraform state | Yes, with `tls_private_key` | No |
| Terraform tracks the real key (drift, `import`) | Yes | No |
| Needs the AWS CLI where `apply` runs | No | Yes |

### How it works

```mermaid
%%{init: {"flowchart": {"curve": "basis"}}}%%
flowchart LR
    subgraph apply["terraform apply"]
        direction LR
        s1("1 · terraform_data<br/>stores name, region, path")
        s2("2 · local-exec<br/>aws ec2 create-key-pair")
        keypair[("AWS key pair<br/>ed25519")]
        pem[("~/.ssh/aws/name.pem<br/>chmod 400")]
        s4("4 · outputs<br/>key_name, key_path")
        consumers("webserver-cluster<br/>webserver-single")
    end

    subgraph destroy["terraform destroy"]
        direction LR
        s3("3 · local-exec, when = destroy<br/>reads self.input")
        gone("key pair and .pem<br/>deleted")
    end

    s1 -- "env vars" --> s2
    s2 -- "creates" --> keypair
    s2 -- "saves private key" --> pem
    s1 -- "output" --> s4
    s4 -- "terraform_remote_state" --> consumers
    s1 -. "self.input" .-> s3
    s3 -- "deletes" --> gone

    classDef step fill:#E8F1FB,stroke:#1F6FEB,color:#0B3D91
    classDef thing fill:#F6F8FA,stroke:#57606A,color:#24292F
    classDef del fill:#FFEBE9,stroke:#CF222E,color:#82071E
    class s1,s2,s4 step
    class keypair,pem,consumers thing
    class s3,gone del
```

| Step | What it does | Code |
|---|---|---|
| 1 | `terraform_data` keeps the key name, region and file path in `input`. `triggers_replace` makes a new key if the name or region changes. | [`ssh-key/main.tf` L39-L48](aws-file-layout/stage/ssh-key/main.tf#L39-L48) |
| 2 | Create-time `local-exec` runs `aws ec2 create-key-pair` (ed25519) and writes the private key to `~/.ssh/aws/<name>.pem` with mode 400. | [`ssh-key/main.tf` L52-L67](aws-file-layout/stage/ssh-key/main.tf#L52-L67) |
| 3 | Destroy-time `local-exec` deletes the key in AWS and the local file. It reads `self.input`, because a destroy-time provisioner may only reference `self`. | [`ssh-key/main.tf` L70-L78](aws-file-layout/stage/ssh-key/main.tf#L70-L78) |
| 4 | `key_name` and `key_path` are outputs, read by the web servers through `terraform_remote_state`. | [`ssh-key/outputs.tf`](aws-file-layout/stage/ssh-key/outputs.tf), [cluster L104](aws-file-layout/stage/services/webserver-cluster/main.tf#L104), [single L122](aws-file-layout/stage/services/webserver-single/main.tf#L122) and [L141](aws-file-layout/stage/services/webserver-single/main.tf#L141) |

### Trade-offs

| Trade-off | Impact | Mitigation |
|---|---|---|
| HashiCorp calls provisioners a last resort | The key isn't declared as a resource | Kept in its own small component |
| No drift detection, no `terraform import` | A key deleted outside Terraform goes unnoticed | `terraform apply -replace=terraform_data.key_pair` recreates it |
| The machine running `apply` needs the AWS CLI and `AWS_PROFILE` | Extra dependency | Listed in [Prerequisites](#prerequisites) |
| ✅ The private key never enters Terraform state | Safer than `tls_private_key` | – |

**Exit path:** if the IAM restriction is lifted, replace this component with
`tls_private_key` + `aws_key_pair` and keep the same output names, so no
consumer changes.

## Component contracts

### 1. Terraform view: who reads what from whom

- **Boxes** are component folders. Each one is its own root module with its own state, all stored in the `global/s3` bucket.
- **Arrow A → B** means B reads A's outputs through `terraform_remote_state`, so **A must be applied first**. Each arrow has a letter; the table below explains it.
- **Arrow colour** shows which component provides the data: blue network, purple ssh-key, teal mysql, green alb.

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

| Arrow | From → to | What the consumer does with it | Outputs read |
|---|---|---|---|
| A | network → alb | Places the ALB in the subnets with the ALB security group; target group on `server_port` | `vpc_id`, `subnet_ids`, `alb_security_group_id`, `server_port` |
| B | network → webserver-cluster | Launches instances in the subnets with the instance security group; httpd on `server_port` | `subnet_ids`, `instance_security_group_id`, `server_port` |
| C | network → webserver-single | Attaches the instance security group; httpd on `server_port` | `instance_security_group_id`, `server_port` |
| D | alb → webserver-cluster | The Auto Scaling group registers its instances in the target group | `target_group_arn`, `alb_url` |
| E | ssh-key → webserver-cluster | Instances launch with the key pair | `key_name` |
| F | ssh-key → webserver-single | Instance launches with the key; Terraform SSHes in with the `.pem` | `key_name`, `key_path` |
| G | mysql → webserver-cluster | Boot script prints the DB address on the web page | `address`, `port` |
| H | mysql → webserver-single | Boot script prints the DB address on the web page | `address`, `port` |

### 2. AWS view: what gets built and how traffic flows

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

| Hop | Allowed by |
|---|---|
| 1 · Browser → load balancer | ALB security group: `server_port` from the allowed CIDRs |
| 2 · Load balancer → target group | Internal to the ALB (listener rule) |
| 3 · Target group → instances | Instance security group: `server_port` from the ALB security group only; the health check on `/` decides which instances get traffic |
| SSH → instances | Instance security group: port 22 from the SSH CIDRs, using the key from ssh-key |
| Dotted · instances → RDS | No connection is made: the boot script only writes the DB address and port into the page |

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
