terraform {
  backend "s3" {
    bucket       = "devboard-tfstate-006861957085-us-east-1"
    key          = "dev/terraform.tfstate"
    region       = "us-east-1"
    use_lockfile = true
  }
}

