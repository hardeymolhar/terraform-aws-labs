terraform {
  backend "s3" {
    bucket       = "tfstate-file-layout-931253429525"
    key          = "stage/ssh-key/terraform.tfstate"
    region       = "eu-north-1"
    encrypt      = true
    use_lockfile = true
  }
}
