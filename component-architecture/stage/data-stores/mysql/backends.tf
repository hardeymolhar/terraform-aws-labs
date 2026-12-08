terraform {
    backend "s3" {
        bucket         = "tfstate-file-layout-931253429525"
        key            = "stage/data-stores/mysql/terraform.tfstate"
        region         = "eu-north-1"
        # workspace_key_prefix = "workspaces"
        encrypt        = true
        use_lockfile   = true
    }
}