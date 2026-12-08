terraform {
  backend "s3" {
    # bucket       = "emma-tfstate-475055912313"
    # key          = "global/s3/terraform.tfstate"
    # region       = "us-east-1"
    encrypt      = true # when Terraform uploads the state file, it asks S3 to encrypt that object at rest.
    use_lockfile = true
  }
}

# =============================================================================
# Alternative backends on AWS
# =============================================================================
# A backend is where Terraform stores its state file. Rules that apply to all
# of the options below:
#   - Only ONE backend block can be active per configuration. Uncomment one.
#   - Backend blocks cannot use variables, locals or data sources. Every value
#     must be a literal, or passed at init time:
#       terraform init -backend-config="bucket=my-bucket"
#   - After switching backends, run `terraform init -migrate-state` so
#     Terraform copies the existing state to the new location.
#   - The bucket, table or database must exist BEFORE `terraform init`.
#     Terraform does not create its own backend storage.
#
# Attributes of the S3 backend above:
#   bucket       S3 bucket that holds the state file.
#   key          Path of the state file inside the bucket. Use a different key
#                per project or environment so state files don't overwrite
#                each other.
#   region       Region the bucket lives in.
#   encrypt      Server-side encryption of the state file at rest. State can
#                hold secrets (passwords, keys), so always leave this on.
#   use_lockfile Native S3 locking (Terraform 1.11+). Writes a .tflock object
#                next to the state so two people can't apply at once. Needs no
#                extra infrastructure.


# -----------------------------------------------------------------------------
# 1. S3 + DynamoDB locking (legacy)
# -----------------------------------------------------------------------------
# Why: the locking method used before Terraform 1.11. You'll see it in most
# existing codebases and tutorials. It is deprecated now that use_lockfile
# exists, so use it only for teams still on Terraform < 1.11.
#
# terraform {
#   backend "s3" {
#     bucket         = "emma-tfstate-<account-id>"
#     key            = "global/s3/terraform.tfstate"
#     region         = "us-east-1"
#     encrypt        = true
#     dynamodb_table = "terraform-locks"
#   }
# }
#
#   dynamodb_table  DynamoDB table used as the lock. Its partition key must be
#                   a String named exactly "LockID". Terraform writes a row
#                   while running and deletes it when finished.


# -----------------------------------------------------------------------------
# 2. S3 with a customer-managed KMS key
# -----------------------------------------------------------------------------
# Why: `encrypt = true` alone uses an AWS-managed key. A KMS key you own lets
# you control who can decrypt the state through the key policy, and
# CloudTrail logs every decrypt. Common in regulated environments.
#
# terraform {
#   backend "s3" {
#     bucket       = "emma-tfstate-<account-id>"
#     key          = "global/s3/terraform.tfstate"
#     region       = "us-east-1"
#     encrypt      = true
#     kms_key_id   = "arn:aws:kms:us-east-1:<account-id>:key/<key-id>"
#     use_lockfile = true
#   }
# }
#
#   kms_key_id  ARN of the KMS key that encrypts the state. Anyone running
#               Terraform needs kms:Encrypt, kms:Decrypt and
#               kms:GenerateDataKey on this key.


# -----------------------------------------------------------------------------
# 3. S3 in a separate account (assume role)
# -----------------------------------------------------------------------------
# Why: many organisations keep state in a central "shared services" or
# "security" account, away from the workloads. Terraform assumes a role in
# that account just to read and write state, while the provider deploys
# resources into the workload account.
#
# terraform {
#   backend "s3" {
#     bucket       = "central-tfstate-bucket"
#     key          = "busybox-web/terraform.tfstate"
#     region       = "us-east-1"
#     encrypt      = true
#     use_lockfile = true
#
#     assume_role {
#       role_arn     = "arn:aws:iam::<state-account-id>:role/TerraformStateAccess"
#       session_name = "terraform-backend"
#     }
#   }
# }
#
#   assume_role    Role Terraform assumes ONLY for state access. It does not
#                  affect where the provider deploys resources.
#   role_arn       The role in the state account. Its trust policy must allow
#                  your user or role to assume it.
#   session_name   Label for the session, shown in CloudTrail.


# -----------------------------------------------------------------------------
# 4. S3 with workspaces
# -----------------------------------------------------------------------------
# Why: one configuration, several environments (dev, staging, prod), each
# with its own state. `terraform workspace new dev` then stores that state
# at <workspace_key_prefix>/dev/<key>.
#
# terraform {
#   backend "s3" {
#     bucket               = "emma-tfstate-<account-id>"
#     key                  = "busybox-web/terraform.tfstate"
#     region               = "us-east-1"
#     encrypt              = true
#     use_lockfile         = true
#     workspace_key_prefix = "env"
#   }
# }
#
#   workspace_key_prefix  Folder that non-default workspaces are stored
#                         under. Default is "env:". The "default" workspace
#                         still uses `key` directly.


# -----------------------------------------------------------------------------
# 5. PostgreSQL on Amazon RDS / Aurora ("pg" backend)
# -----------------------------------------------------------------------------
# Why: for teams that already run Postgres and want state in a database
# instead of object storage. Locking uses Postgres advisory locks, so it is
# built in. Less common than S3, and you must run and back up the database
# yourself.
#
# terraform {
#   backend "pg" {
#     conn_str    = "postgres://<user>@<rds-endpoint>:5432/terraform_state?sslmode=require"
#     schema_name = "busybox_web"
#   }
# }
#
#   conn_str     Connection string for the database. Leave the password out
#                and set PGPASSWORD in the environment instead, so it isn't
#                committed to git. sslmode=require encrypts the connection.
#   schema_name  Postgres schema Terraform creates to hold the state table.
#                Use one schema per project. Each workspace is a row.


# -----------------------------------------------------------------------------
# 6. Local (the default)
# -----------------------------------------------------------------------------
# Why: what Terraform uses when no backend block is active (terraform.tfstate
# in this folder). Fine for learning and labs. Not for teams, because there is
# no shared copy, no locking between machines, and secrets sit in a plain file
# on disk.
#
# terraform {
#   backend "local" {
#     path = "terraform.tfstate"
#   }
# }
# #
#   path  Where the state file is written, relative to this folder.


# -----------------------------------------------------------------------------
# 7. Local, one state file per environment (partial config)
# -----------------------------------------------------------------------------
# Why: practise the per-environment workflow without a bucket. The block stays
# empty and each environment's path comes from its own file in backends/:
#
#   backends/local-dev.hcl    path = "state/dev.tfstate"
#   backends/local-prod.hcl   path = "state/prod.tfstate"
#
# To use it, comment out the S3 block at the top and uncomment this one:
#
# terraform {
#   backend "local" {}
# }
#
# Switch environments. State stays where it is, so use -reconfigure, and pair
# each backend file with the same environment's variables:
#
#   terraform init -reconfigure -backend-config=backends/local-dev.hcl
#   terraform apply -var-file=envs/dev.tfvars
#
#   terraform init -reconfigure -backend-config=backends/local-prod.hcl
#   terraform apply -var-file=envs/prod.tfvars
#
# Moving from the S3 backend to this one for the first time? Use
# -migrate-state instead, so the current state is copied down from S3.
#
#   path  Local file the state is written to, relative to this folder. Each
#         environment needs its own path, or they overwrite each other.
#         Keep state/ in .gitignore: state holds secrets in plain text.