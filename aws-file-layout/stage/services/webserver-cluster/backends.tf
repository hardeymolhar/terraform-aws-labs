terraform {
  backend "s3" {
    bucket       = "tfstate-file-layout-931253429525"
    key          = "stage/services/webserver-cluster/terraform.tfstate"
    region       = "eu-north-1"
    encrypt      = true
    use_lockfile = true
  }
}
