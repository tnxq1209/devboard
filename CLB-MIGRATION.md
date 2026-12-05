# DevBoard CLB fallback migration

This patch returns Envoy Gateway to the Kubernetes provider and asks the EKS
legacy AWS cloud provider to provision a Classic Load Balancer (CLB).

## Files changed

- `terraform/addons/addons.tf`
  - Sets `enableServiceMutatorWebhook = false` for AWS Load Balancer Controller.
  - This stops the controller webhook from assigning
    `spec.loadBalancerClass: service.k8s.aws/nlb` to newly created
    `LoadBalancer` Services. It does not uninstall the controller.
- `k8s/envoy-proxy.yaml`
  - Changes the Envoy data-plane Service from `NodePort` to `LoadBalancer`.
  - Keeps `externalTrafficPolicy: Cluster`.

No Envoy Gateway chart upgrade, GatewayClass change, HTTPRoute change, IAM
role addition, or AWS ELB-for-Envoy provider is required for this fallback.

## Important constraints

- AWS documents that disabling the Service mutator returns default
  `LoadBalancer` Services to the legacy AWS cloud provider, which provisions
  Classic Load Balancers. This is a legacy path; AWS recommends the AWS Load
  Balancer Controller for normal use.
- The account's previous ELBv2 `OperationNotPermitted` failures do not prove
  that Classic ELB creation is allowed. CLB creation must be tested by the
  actual Kubernetes Service reconciliation.
- The currently running Envoy Service may still have the immutable
  `loadBalancerClass: service.k8s.aws/nlb`. It must be recreated after the
  webhook is disabled. Do not delete it until the steps below and a maintenance
  window are ready.
- Recreating the Envoy Service can change its external hostname and briefly
  interrupt traffic. ExternalDNS should update Cloudflare after the Gateway
  status receives the new address.
- Do not add `service.beta.kubernetes.io/aws-load-balancer-type: nlb`,
  `external`, or an NLB scheme annotation. Those are not CLB settings.

## Phase 0 — Read-only preflight and backups

Run from the repository root:

```bash
aws sts get-caller-identity
aws eks describe-cluster \
  --name devboard-eks \
  --region us-east-1 \
  --query 'cluster.{status:status,version:version}'

kubectl get gateway devboard-gateway-nlb -n devboard -o yaml \
  > /tmp/devboard-gateway-before-clb.yaml

kubectl get envoyproxy devboard-proxy-config -n devboard -o yaml \
  > /tmp/devboard-envoyproxy-before-clb.yaml

kubectl get svc -n envoy-gateway-system -o wide --show-labels \
  > /tmp/devboard-envoy-services-before-clb.txt

kubectl get mutatingwebhookconfiguration \
  > /tmp/devboard-mutating-webhooks-before-clb.txt

helm get values aws-load-balancer-controller -n kube-system --all \
  > /tmp/aws-load-balancer-controller-values-before-clb.yaml
```

Confirm the AWS account and region are the intended ones. Inspect the Envoy
Service list and identify the Service generated for `devboard-gateway-nlb`.
Do not guess its name.

If the Helm release name differs from `aws-load-balancer-controller`, use the
actual release name shown by:

```bash
helm list -n kube-system
```

## Phase 1 — Disable the Service mutator

From the repository root:

```bash
terraform -chdir=terraform/addons init
terraform -chdir=terraform/addons plan -out=/tmp/devboard-clb-mutator.tfplan
terraform -chdir=terraform/addons show /tmp/devboard-clb-mutator.tfplan
```

Review the plan. It should update the AWS Load Balancer Controller Helm
release values to set `enableServiceMutatorWebhook` to false. It must not
replace the EKS cluster, node groups, VPC, or unrelated add-ons.

Only if the plan is limited to the intended controller release:

```bash
terraform -chdir=terraform/addons apply /tmp/devboard-clb-mutator.tfplan
```

Wait for the controller rollout and confirm the mutating webhook no longer
assigns `service.k8s.aws/nlb` to newly created Services. Keep the AWS Load
Balancer Controller installed: it can still manage ALB Ingress resources and
explicitly classed resources.

## Phase 2 — Change EnvoyProxy to LoadBalancer

Commit and push the updated `k8s/envoy-proxy.yaml` so Argo CD applies it.
Do not apply a competing copy with kubectl while Argo CD owns this directory.

Wait for Envoy Gateway to reconcile the generated Service. Inspect it:

```bash
kubectl get svc -n envoy-gateway-system -o wide --show-labels
kubectl get svc -n envoy-gateway-system <ENVoy_SERVICE_NAME> -o yaml
```

Replace `<ENVoy_SERVICE_NAME>` with the exact Service name identified during
preflight.

If its `spec.loadBalancerClass` is still `service.k8s.aws/nlb`, it is still
owned by the old class and cannot be converted in place. During a maintenance
window, delete **only that Envoy-generated Service**:

```bash
kubectl delete svc <ENVoy_SERVICE_NAME> -n envoy-gateway-system
```

Envoy Gateway should recreate it from the updated EnvoyProxy configuration.
Do not delete the Gateway, GatewayClass, HTTPRoutes, TLS Secret, Deployments,
or the AWS Load Balancer Controller.

Check the recreated Service:

```bash
kubectl get svc -n envoy-gateway-system -o wide
kubectl get svc <NEW_ENVoy_SERVICE_NAME> -n envoy-gateway-system \
  -o jsonpath='{.spec.type}{" class="}{.spec.loadBalancerClass}{" ingress="}{.status.loadBalancer.ingress}{"\n"}'
```

Expected:
- `type` is `LoadBalancer`.
- `loadBalancerClass` is empty/unset.
- The legacy AWS cloud provider provisions a Classic Load Balancer.
- Service status eventually contains the CLB hostname.

## Phase 3 — Verify Gateway and DNS

```bash
kubectl get gateway devboard-gateway-nlb -n devboard -o yaml
kubectl get httproutes -n devboard
kubectl get svc -n envoy-gateway-system -o wide
kubectl get events -n envoy-gateway-system --sort-by=.lastTimestamp
```

The Gateway should report `Programmed=True` and a hostname address. The
ExternalDNS Gateway API source should then publish `devboard.site` and
`www.devboard.site` according to the Gateway hostnames and configured
annotation filter.

Verify DNS:

```bash
dig +short devboard.site
dig +short www.devboard.site
```

Verify HTTP and HTTPS:

```bash
curl -I http://devboard.site
curl -I https://devboard.site
curl -I https://www.devboard.site
```

## Rollback

If the legacy provider does not provision a CLB, first inspect Service events
and the AWS account error. Do not repeatedly delete/recreate the Service.

To restore the previous Kubernetes Service mode, revert
`k8s/envoy-proxy.yaml` to `type: NodePort` and sync Argo CD.

To restore the AWS Load Balancer Controller mutator, remove the
`enableServiceMutatorWebhook` override from `terraform/addons/addons.tf` (or
set it to `"true"`), then run a reviewed Terraform plan and apply. This restores
the previous default controller behavior for newly created LoadBalancer
Services; it does not automatically restore any deleted load balancer.

## Expected Terraform diff

The only intended Terraform change is the addition of:

```hcl
{
  name  = "enableServiceMutatorWebhook"
  value = "false"
}
```

to the existing `aws_load_balancer_controller.set` list.

The Envoy Gateway version remains `v1.9.2`.


## Final verified state (2026-12-05)

The live Envoy proxy Service is a Kubernetes `LoadBalancer` Service in `envoy-gateway-system`. Its external hostname was identified through the AWS Classic ELB API as an internet-facing Classic Load Balancer (CLB), not an ELBv2 NLB. The Gateway `devboard-gateway-nlb` reports `PROGRAMMED=True` and advertises the same hostname. The cluster reports exactly one `LoadBalancer` Service, and the CLB target instances were reported `InService`. Both `devboard.site` and `www.devboard.site` were confirmed reachable over HTTPS.

The Gateway's `-nlb` suffix is a historical Kubernetes resource name only. It does not describe the actual AWS load-balancer type. It is intentionally not renamed as part of this migration to avoid unnecessary Gateway recreation and coordinated HTTPRoute changes.

The Terraform add-ons configuration keeps `enableServiceMutatorWebhook = false` for AWS Load Balancer Controller. The Envoy proxy Service has no NLB `loadBalancerClass` or NLB-specific annotations.

See [Infrastructure](docs/INFRASTRUCTURE.md), [Architecture](docs/ARCHITECTURE.md), and [Operations](docs/OPERATIONS.md) for current operating details.
