terraform {
  backend "s3" {
    bucket       = "novasphere-equipe3-tfstate"
    key          = "novasphere/dev/terraform.tfstate"
    region       = "us-east-1"
    encrypt      = true
    use_lockfile = true
  }
}
