# Terraform

This directory contains the AWS infrastructure and Kubernetes add-on Terraform configurations for DevBoard.

## Layout

- Root `terraform/`: VPC, EKS cluster, managed node group, IAM, EKS add-ons and storage.
- `terraform/addons/`: EKS Blueprints add-ons, Helm releases and related IAM resources.
- `terraform/backend-s3/`: bootstrap configuration for the S3 remote-state bucket.

## State separation

| Working directory | S3 key |
|---|---|
| `terraform/` | `dev/terraform.tfstate` |
| `terraform/addons/` | `dev/addons.tfstate` |

The backend bucket is shared, but the state keys are separate. `backend-s3/` is used to create the backend bucket and is not a third application state.

## Commands

```bash
terraform -chdir=backend-s3 init
terraform -chdir=backend-s3 plan

terraform -chdir=. init
terraform -chdir=. fmt -check
terraform -chdir=. validate
terraform -chdir=. plan

terraform -chdir=addons init
terraform -chdir=addons fmt -check
terraform -chdir=addons validate
terraform -chdir=addons plan
```

Review plans before applying. Confirm AWS account, region, state key and intended resource changes. Never delete the state bucket or run destroy without reviewing dependencies and persistent data.

See [Infrastructure documentation](../docs/INFRASTRUCTURE.md).
