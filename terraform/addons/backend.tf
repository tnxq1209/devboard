terraform {
  backend "s3" {
    bucket       = "devboard-tfstate-006861957085-us-east-1"
    key          = "dev/addons.tfstate"
    region       = "us-east-1"
    use_lockfile = true
  }
}

