# AWS Infrastructure and Terraform

## 1. Scope

Terraform provisions the AWS foundation for DevBoard and selected Kubernetes add-ons. The configuration is organized into a bootstrap backend, a core infrastructure state and an add-ons state.

## 2. Terraform layout

```text
terraform/
├── backend-s3/       # Creates the S3 remote-state bucket
├── addons/           # Helm add-ons and supporting IAM resources
├── backend.tf        # Core infrastructure state backend
├── vpc.tf            # VPC and subnet configuration
├── eks.tf            # EKS cluster and managed node group
├── cluster-iam.tf    # Cluster-related IAM resources
├── pod-identity.tf   # Pod identity resources
├── ebs-csi.tf        # EBS CSI driver and IAM integration
├── storageclass.tf   # Kubernetes gp3 StorageClass
├── outputs.tf        # Outputs consumed by other configurations
└── variables.tf      # Infrastructure inputs
```

## 3. Remote state design

The project uses one S3 bucket for two Terraform state keys:

| Configuration | Backend key | Main responsibility |
|---|---|---|
| `terraform/` | `dev/terraform.tfstate` | VPC, EKS, managed node group, IAM, core add-ons and storage |
| `terraform/addons/` | `dev/addons.tfstate` | EKS Blueprints add-ons, Helm releases and add-on IAM |

`terraform/backend-s3/` is used to bootstrap the S3 bucket. It is not a third state for the two application layers above.

Both state backends use S3 and `use_lockfile = true`. The bucket configuration enables versioning, AES256 server-side encryption, public access blocking, bucket-owner-enforced ownership, an HTTPS-only bucket policy, and lifecycle expiration for noncurrent object versions.

Terraform state may contain sensitive values and infrastructure metadata. Access to the bucket should be tightly restricted.

## 4. Bootstrap the remote state bucket

The backend bucket must exist before initializing configurations that use it.

From the repository root:

```bash
cd terraform/backend-s3
terraform init
terraform fmt -check
terraform validate
terraform plan
```

Review the plan carefully before applying:

```bash
terraform apply
```

Do not enable `force_destroy` or delete the bucket casually. It contains the state files needed to manage the infrastructure.

## 5. Core infrastructure

### VPC

`vpc.tf` uses `terraform-aws-modules/vpc/aws` and declares three subnet tiers across the configured Availability Zones:

- Public subnets for internet-facing load-balancer resources.
- Private subnets for EKS worker nodes.
- Intra subnets for EKS control-plane subnet placement.

The configured VPC CIDR is `10.0.0.0/16`. The configuration enables DNS support and hostnames and tags public/private subnets for Kubernetes load-balancer discovery.

The VPC currently uses one NAT Gateway (`single_nat_gateway = true`). This is a cost-conscious development design with a shared failure domain and possible cross-AZ data transfer.

### EKS

`eks.tf` uses `terraform-aws-modules/eks/aws`. The checked-in defaults include:

- Cluster name: `devboard-eks`
- Region: `us-east-1`
- Kubernetes version: `1.36`
- Managed node instance type: `m7i-flex.large`
- Desired node count: 2
- Minimum node count: 1
- Maximum node count: 4
- Node root disk: 30 GiB gp3, encrypted
- Public and private Kubernetes API endpoint access
- Public endpoint CIDR allow-list
- EKS API, audit and authenticator control-plane logs with seven-day retention

The node group uses private subnets. The exact effective values depend on Terraform variables and any supplied variable files or environment overrides.

### EKS add-ons and storage

The EKS configuration declares CoreDNS, kube-proxy, VPC CNI, EKS Pod Identity Agent and Metrics Server.

`ebs-csi.tf` manages the AWS EBS CSI add-on and its IAM permissions. `storageclass.tf` defines a default `gp3` StorageClass using `ebs.csi.aws.com`, `WaitForFirstConsumer`, volume expansion, and a `Delete` reclaim policy.

A `Delete` reclaim policy can delete the underlying EBS volume when the associated persistent volume is released. Protect stateful data with an appropriate retention and backup strategy before deleting PVCs.

## 6. Add-ons state

`terraform/addons/` reads selected information from the core infrastructure state using `terraform_remote_state`.

The checked-in add-ons configuration uses the EKS Blueprints Add-ons module and configures components including:

- AWS Load Balancer Controller (with `enableServiceMutatorWebhook = false`)
- Cluster Autoscaler and its IAM role
- kube-prometheus-stack (Prometheus and Grafana)
- Envoy Gateway
- Argo CD
- Loki
- Grafana Alloy
- External Secrets Operator IAM role and policy

Some other platform components are installed through Argo CD Applications rather than this Terraform Helm map. Check `gitops/argocd/` for the current source of truth.

## 7. Typical workflow

Run commands from the appropriate Terraform directory. For the core infrastructure:

```bash
cd terraform
terraform init
terraform fmt -check
terraform validate
terraform plan
```

For add-ons:

```bash
cd terraform/addons
terraform init
terraform fmt -check
terraform validate
terraform plan
```

Review each plan before applying:

```bash
terraform apply
```

Do not run both configurations from the same working directory. They have different backend keys and independent state.

## 8. Operational safety

- Verify the AWS account and region before every apply or destroy.
- Review the full plan, especially replacements and deletions.
- Keep the EKS API CIDR allow-list restricted.
- Protect the S3 bucket and state objects with least-privilege IAM.
- Avoid committing `.tfvars` files containing secrets.
- Never edit Terraform state manually unless following a carefully reviewed recovery procedure.
- Do not delete the S3 state bucket while the infrastructure is still managed by Terraform.
- Treat `terraform destroy` as a destructive operation; confirm dependencies, persistent data and cost implications first.

## 9. CI checks

The repository's Terraform workflow performs formatting and validation, TFLint, Checkov and Trivy configuration scanning. In the checked-in workflow, Checkov is configured with `soft_fail: true`, and the Trivy job uses `continue-on-error: true`. Therefore, those security scans report findings but are not strict merge/deployment gates in this snapshot.

## 10. Public ingress: Classic Load Balancer fallback

The current Envoy Gateway proxy Service is `type: LoadBalancer` in `envoy-gateway-system`. The AWS Load Balancer Controller Service mutator webhook is explicitly disabled in `terraform/addons/addons.tf`. The Service has no NLB-specific `loadBalancerClass` or annotations, and the live hostname was confirmed through the AWS Classic ELB API as an internet-facing Classic Load Balancer (CLB).

This is an account-specific fallback: the attempted ELBv2 load-balancer creation was rejected by the AWS account. Do not describe the current endpoint as an ALB or NLB. The Gateway object's historical name (`devboard-gateway-nlb`) does not determine the actual AWS load-balancer type.

Useful checks:

```bash
kubectl get svc -n envoy-gateway-system -o wide
kubectl get gateway -n devboard -o wide
kubectl get svc -A --field-selector spec.type=LoadBalancer -o wide

# Use the exact load-balancer name parsed from the external hostname.
aws elb describe-load-balancers --load-balancer-names <classic-lb-name> --region us-east-1
aws elb describe-instance-health --load-balancer-name <classic-lb-name> --region us-east-1
```

The recorded live state had one Kubernetes `LoadBalancer` Service, a `PROGRAMMED=True` Gateway, and two CLB instances in `InService`. Confirm the state again after any Terraform, Envoy Gateway or Kubernetes Service changes.
