# terraform-aws-labs

**A load-balanced, auto-scaling AWS web stack with a MySQL database, built
entirely in Terraform and refactored from a single configuration into seven
independently deployable components with isolated, locked remote state.**

![Terraform](https://img.shields.io/badge/Terraform-~%3E%201.12-7B42BC?logo=terraform&logoColor=white)
![AWS provider](https://img.shields.io/badge/AWS%20provider-~%3E%206.0-FF9900?logo=amazonaws&logoColor=white)
![Goal](https://img.shields.io/badge/Goal-TA--004-1F6FEB)

- **Designed for failure containment:** one state file per component, so a bad change can't take down the rest of the stack.
- **Deployed and tested end to end:** ALB, Auto Scaling group, EC2 and RDS MySQL in eu-north-1.
- **Engineered around real constraints:** a restricted IAM policy blocked the standard key-pair resource, so the key is created another way and the trade-offs are documented.
- **Built in stages, like a real codebase:** one flat configuration → component architecture → reusable modules (next).

Built as hands-on preparation for the **HashiCorp Certified: Terraform
Associate (TA-004)**, with the focus on Terraform design rather than on
any single AWS service.

---

## Labs

Each lab builds the same web stack a different way. Start with the overview
here, then open a lab's README for the details.

| Lab | Approach | Status |
|---|---|---|
| [**flat-config**](flat-config/README.md) | Everything in one root module and one state; environments via workspaces and partial backend configs | ✅ Done |
| [**component-architecture**](component-architecture/README.md) | One root module and one state per component, connected through `terraform_remote_state` | ✅ Milestone `v0.1.0-file-layout` |
| modules | The component code refactored into reusable modules | ⏳ Next |

---

## Skills demonstrated

| Skill | Why it matters | See it in the code |
|---|---|---|
| **Remote state with locking** | A team can share state safely, with no two applies at once | [`backends.tf`](component-architecture/stage/network/backends.tf#L2-L8) |
| **State isolation** | A bad change to one component can't break the rest | [component layout](component-architecture/README.md#overview) |
| **Component architecture** | Seven independent configurations linked only through outputs and `terraform_remote_state` | [`webserver-cluster/main.tf`](component-architecture/stage/services/webserver-cluster/main.tf#L29-L63) |
| **Zero-downtime replacement** | `create_before_destroy` on the launch template behind an Auto Scaling group and a load balancer | [`webserver-cluster/main.tf`](component-architecture/stage/services/webserver-cluster/main.tf#L111-L113) |
| **Working within IAM limits** | A blocked API call worked around, with the trade-offs written down | [SSH key decision](component-architecture/README.md#why-the-ssh-key-uses-provisioners) |
| **Reproducible builds** | Pinned versions, committed lock files, no secrets or state in git | [version pins](component-architecture/stage/services/webserver-cluster/main.tf#L11-L20), [`.gitignore`](.gitignore) |

---

## Roadmap

**flat-config** ✅ → **component-architecture** ✅ → **modules** ⏳ → **TA-004** 🎯

---

## Repository conventions

> [!NOTE]
> Real `*.tfvars` files are gitignored because they hold personal IP ranges.
> Copy the matching `*.tfvars.example` and fill in your own values. State
> files, plan files and private keys are never committed.
