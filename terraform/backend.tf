terraform {
  backend "s3" {
    bucket       = "devboard-tfstate-565905128295-us-east-1"
    key          = "dev/terraform.tfstate"
    region       = "us-east-1"
    use_lockfile = true
  }
}

