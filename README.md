# terraform-aws-labs

**A website on Amazon Web Services that grows with traffic and keeps running
when one server fails, built entirely with code using Terraform.**

I first built it as one large configuration, then split it into seven smaller
parts that can each be changed safely on their own.

![Terraform](https://img.shields.io/badge/Terraform-~%3E%201.12-7B42BC?logo=terraform&logoColor=white)
![AWS provider](https://img.shields.io/badge/AWS%20provider-~%3E%206.0-FF9900?logo=amazonaws&logoColor=white)
![Goal](https://img.shields.io/badge/Goal-TA--004-1F6FEB)

- **Safe to change:** each part is managed separately, so a mistake in one can't break the others. <sub>(one Terraform state file per component)</sub>
- **Proven to work:** deployed and tested in AWS: a load balancer sharing traffic across servers that scale up and down, plus a database. <sub>(ALB, Auto Scaling group, EC2, RDS MySQL)</sub>
- **Solved a real problem:** an account permission blocked the usual way to create a login key, so I found another way and wrote down the pros and cons. <sub>(IAM denied `ImportKeyPair`)</sub>
- **Built step by step:** one big setup → seven separate parts → reusable building blocks (next).

Built while preparing for the **HashiCorp Terraform Associate (TA-004)**
certification.

---

## Labs

Each lab builds the same website a different way. Open a lab for the
technical details.

| Lab | In plain words | Status |
|---|---|---|
| [**flat-config**](flat-config/README.md) | Everything in one place. Simple to start, but one mistake can affect everything. | ✅ Done |
| [**component-architecture**](component-architecture/README.md) | Split into seven parts that talk to each other only through agreed outputs, so each can be changed on its own. | ✅ Milestone `v0.1.0-file-layout` |
| modules | Turn the parts into reusable building blocks. | ⏳ Next |

---

## Skills demonstrated

| Skill | What it means | Code |
|---|---|---|
| **Shared, locked state** | Several people can work on it without overwriting each other | [`backends.tf`](component-architecture/stage/network/backends.tf#L2-L8), [proof: a second run is blocked](component-architecture/README.md#why-state-locking-needs-no-dynamodb-table) |
| **Separated parts** | A mistake in one part can't take down the rest | [component layout](component-architecture/README.md#overview) |
| **Clear connections** | Parts share only the details they need, like a contract | [`webserver-cluster/main.tf`](component-architecture/stage/services/webserver-cluster/main.tf#L29-L63) |
| **No-downtime updates** | New servers start before old ones stop | [`webserver-cluster/main.tf`](component-architecture/stage/services/webserver-cluster/main.tf#L111-L113) |
| **Working within limits** | A blocked permission solved another way, with pros and cons written down | [SSH key decision](component-architecture/README.md#why-the-ssh-key-uses-provisioners) |
| **Repeatable and secure** | Same versions every time; no passwords or private data in the repo | [version pins](component-architecture/stage/services/webserver-cluster/main.tf#L11-L20), [`.gitignore`](.gitignore) |

---

## Roadmap

**One big setup** ✅ → **Seven separate parts** ✅ → **Reusable building blocks** ⏳ → **TA-004 certification** 🎯

---

## For people running the code

> [!NOTE]
> Settings with personal details (like IP addresses) are not in the repo.
> Copy each `*.tfvars.example` file and fill in your own. State files and
> private keys are never committed.
