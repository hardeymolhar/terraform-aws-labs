# CLAUDE.md

Guidance for Claude when working in this repository.

## Purpose of the repo

Proof of hands-on Terraform practice, on the path to the **HashiCorp Terraform
Associate (TA-004)** certification and a cloud / infrastructure engineering role.
**Terraform is the subject; AWS is only the provider used to exercise it.**
The repo is public and is read by recruiters and hiring managers as well as
engineers.

- Never reference or credit *Terraform: Up & Running*, its author or "the book".
  This is the owner's own work.
- Never claim more than was done: say "deployed and tested", not "production".
- **Docs are a walkthrough: what I built, what broke, and how I fixed it.**
  Apply this to new or changed sections going forward. Don't rewrite existing
  READMEs just to fit it.

## Layout

| Path | What it is |
|---|---|
| `README.md` | Overview for all readers; links to each lab's README |
| `flat-config/` | Lab 1: one root module, one state; environments via `backends/*.hcl`, `envs/*.tfvars`, workspaces |
| `component-architecture/` | Lab 2: one root module and one state per component, linked by `terraform_remote_state` (milestone tag `v0.1.0-file-layout`) |
| `modules/` | Lab 3 (next): the components refactored into reusable modules |

Each lab folder has its own `README.md`. The root README stays a short overview.

## Working rules

- AWS sandbox constraints: `ec2:ImportKeyPair` and `ssm:GetParameter` are
  denied (hence `terraform_data` + `local-exec` for keys, AMI lookup by name).
  `t2` instances don't exist in eu-north-1; use `t3.micro`.
- `AWS_PROFILE` must be set; local-exec provisioners call the AWS CLI.
- Never commit state, plan files (`tfplan`, `plan.txt`, `*.tfplan.json`),
  `.terraform/`, private keys or real `*.tfvars`. Add or update a
  `*.tfvars.example` with placeholder CIDRs (`203.0.113.0/24`, `198.51.100.0/24`).
- Commit `.terraform.lock.hcl` files.
- Mark each finished lab with an annotated tag (`v0.N.0-<lab>`).
- Before changing infrastructure code, run `terraform fmt` and `terraform validate`
  in the affected root module; run `plan` before any `apply` and show the summary.

---

## Writing documentation

### Audience

Write for two readers at once:

1. **Non-technical** (recruiters, HR, managers): they need *what was built*,
   *why it matters* and *proof it works*, in under a minute.
2. **Engineers**: they need the exact Terraform mechanism and a link to the code.

Rules that serve both:

- **Plain sentence first, technical term after**, in brackets, `<sub>` text or
  a code column. Example: "New servers start before old ones stop
  (`create_before_destroy`)."
- Short sentences and everyday words. Explain every acronym on first use, or
  don't use it in overview text.
- **Layered docs**: the root README is the overview; technical depth lives in
  each lab's README. Link down, and link back ("← Back to overview").
- Don't undersell: lead with the outcome and the engineering judgement, put
  "built while preparing for TA-004" last.

### Articulating design decisions

Adapted from Tom Greever's *Articulating Design Decisions*, keeping only what
applies to technical documentation and decision records (not UI/UX).

**1. Every decision follows the IDEAL order.**

| Step | In a Terraform decision record |
|---|---|
| **I**dentify the problem | The constraint or goal, stated plainly (e.g. "IAM denies `ImportKeyPair`") |
| **D**escribe the solution | What was built and the mechanism, with links to the exact lines |
| **E**mpathise with the user | What it means for whoever runs, reviews or inherits the code |
| **A**ppeal to the goal | How it serves reliability, safety, cost or the TA-004 objective |
| **L**ock it in | Status, trade-offs and the exit path ("if X changes, switch to Y") |

**2. Justify with one of four kinds of reason**, never with preference
("I like", "cleaner"):

| Kind | Examples in this repo |
|---|---|
| Goal | Limits blast radius; enables zero-downtime replacement |
| Standard pattern | HashiCorp recommended practice; documented Terraform behaviour |
| Evidence | `plan` output, a successful `curl` test, an error message that was hit |
| Constraint | IAM policy, region limits, provider capability, cost |

**3. Answer the two questions** for every decision: *What problem does it
solve?* and *How does it affect the person running or reading this code?*

**4. Show the comparison.** When there was an alternative, name it and say why
it lost. Prefer a small diagram (blocked path vs chosen path) over prose.

**5. Reduce cognitive load.** One idea per section, per diagram, per table.
Remove anything that does not serve the reader's goal. If a diagram needs a
table to be understood, fix the diagram instead.

**6. Use the reader's vocabulary.** "Website", "servers", "database" in
overview text; resource names and outputs in technical text. Keep one term per
concept across all READMEs.

**7. Write decisions down, with what happens next.** Each decision ends with
its trade-offs (table: Trade-off | Impact | Mitigation) and a concrete exit
path, so nobody has to re-argue it later.

**8. Show the vision.** Keep a roadmap that shows where the work is going
(flat config → components → modules → TA-004), so readers see direction, not
just a snapshot.

### Formatting

- One H1 per README; H2 for sections, H3 at most. `---` between major sections.
- Open each section with one summary sentence, then a diagram, table or code.
- Tables only where they compare or map things; paragraphs at most 3 lines.
- GitHub callouts, sparingly: `[!TIP]` milestones, `[!IMPORTANT]`
  prerequisites, `[!WARNING]` destructive or order-sensitive steps,
  `[!NOTE]` conventions.
- Link claims to code with repo-relative line anchors (`path#L10-L20`);
  re-check line numbers after editing code.
- Commands must work from the repo root (`cd <lab>/...`).

### Mermaid diagrams

- A diagram must explain itself: no supporting table underneath. Keep any
  code links to one small `<sub>` line.
- Rounded boxes `id("...")`; cylinders only for storage (S3, databases).
- Node text: at most 3 short lines, plain words.
- Arrows carry short labels. Use one flow direction and avoid branches that
  leave a reader unsure of the order; split into two diagrams instead.
- Colour arrows (`linkStyle`) and boxes (`classDef`) by meaning, and say what
  the colours mean in one line above the diagram.
- Avoid reserved or ambiguous ids (`end`, `key`, a class named like a node).
- Mermaid can't be rendered locally here; ask the user to check it on GitHub
  after pushing.
