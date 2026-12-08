# backends/workspaces.hcl
#
# Partial S3 backend config for the WORKSPACES approach: one backend, and each
# environment is a workspace. Not loaded automatically. Pass it to init:
#
#   terraform init -reconfigure -backend-config=backends/workspaces.hcl
#   terraform workspace new dev        (or: terraform workspace select dev)
#   terraform plan -var-file=envs/dev.tfvars
#
# State paths:
#   default  ->  <key>                                  e.g. busybox.tfstate
#   others   ->  <workspace_key_prefix>/<name>/<key>    e.g. workspaces/dev/busybox.tfstate
#
# Every workspace shares the same file name (key). Only the folder changes.
# Editing this file does nothing until `terraform init` runs again.

bucket               = "emma-tfstate-210265990613"
workspace_key_prefix = "workspaces"
key                  = "terraform.tfstate"
region               = "us-east-1"

# -----------------------------------------------------------------------------
# Changing `key` or `workspace_key_prefix` after workspaces exist
# -----------------------------------------------------------------------------
# Terraform does NOT move existing state when these change. After
# `init -reconfigure` it just looks at the new path, finds nothing, and
# `terraform workspace list` shows only `default`. The old files stay in S3.
#
# First check whether any workspace tracks real resources:
#
#   terraform workspace select <name>
#   terraform state list        # empty output = nothing deployed
#
# Then pick ONE option. Never both.
#
# --- Option 1: Migrate (workspaces have real state) --------------------------
# Copies every workspace's state to the new path, so Terraform keeps track of
# the deployed resources.
#
#   1. With the OLD key/prefix still in this file, make sure it's the active
#      config (needed if you already ran -reconfigure with the new values):
#        terraform init -reconfigure -backend-config=backends/workspaces.hcl
#   2. Edit key / workspace_key_prefix above to the new values.
#   3. terraform init -migrate-state -backend-config=backends/workspaces.hcl
#        -> answer "yes" to migrating all workspaces
#   4. Check: terraform workspace list      (all workspaces listed)
#             terraform plan -var-file=envs/<env>.tfvars   (no changes)
#   5. Delete the OLD copies only (they are now duplicates):
#        aws s3 rm "s3://<bucket>/<old-prefix>/<name>/<old-key>"
#
# Don't delete and recreate the workspaces after migrating. That throws away
# the migrated state, and the next apply fails with "already exists".
#
# --- Option 2: Delete and recreate (workspaces are EMPTY) --------------------
# Nothing deployed, so there is nothing to keep. Quicker than migrating.
#
#   1. Delete the old workspace state files:
#        terraform workspace select default
#        terraform workspace delete <name>
#      (or, if the active config no longer sees them:
#        aws s3 rm "s3://<bucket>/<old-prefix>/<name>/<old-key>")
#   2. Edit key / workspace_key_prefix above to the new values.
#   3. terraform init -reconfigure -backend-config=backends/workspaces.hcl
#   4. Recreate each workspace under the new path:
#        terraform workspace new <name>
#
# Using option 2 on workspaces that DO track resources leaves those resources
# in AWS with no state, so Terraform will try to create them again.
