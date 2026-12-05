# Kubernetes and Argo CD GitOps

## 1. Responsibilities

Kubernetes runs the application containers and supporting platform workloads. Argo CD continuously compares the desired state stored in Git with the actual state in the cluster and reconciles differences.

The repository separates application manifests (`k8s/`) from Argo CD and platform GitOps definitions (`gitops/`).

## 2. Application manifests

The `k8s/` directory includes:

| File / group | Purpose |
|---|---|
| `namespace.yml` | Application namespace |
| `frontend-deployment.yml` | Frontend Deployment |
| `frontend-service.yml` | Frontend Service |
| `frontend-hpa.yml` | Frontend HorizontalPodAutoscaler |
| `backend-deployment.yml` | Go backend Deployment |
| `backend-service.yml` | Backend Service |
| `ai-service-deployment.yml` | Python AI service Deployment |
| `ai-service-service.yml` | AI service Service |
| `postgres-statefulset.yml` | PostgreSQL StatefulSet |
| `postgres-service.yml` | PostgreSQL Service |
| `postgres-init.yml` | Database initialization configuration |
| `configmap.yml` | Application configuration |
| `gatewayclass.yaml` | GatewayClass resource |
| `gateway.yaml` | Gateway resource and load-balancer integration |
| `httproute.yml` | HTTP routing rules |
| `http-redirect.yaml` | HTTP-to-HTTPS redirect configuration |
| `envoy-proxy.yaml` | Envoy proxy configuration |
| `certificate.yaml` | cert-manager Certificate |
| `external-secrets/` | SecretStore and ExternalSecret resources |

Always inspect the current manifests for namespace, labels/selectors, image references, probes, resource requests/limits, volumes, security context and ports before making changes.

## 3. Argo CD resources

The `gitops/argocd/` directory contains definitions for:
- `devboard-raw.yaml`: Argo CD Application that manages the `k8s/` path.
- `external-secrets.yaml`: External Secrets Operator Application.
- `external-dns.yaml`: ExternalDNS Application.
- `observability.yaml`: ApplicationSet definition for observability Applications.
- `ollama.yaml`: Ollama Application.
- `app-verifier-rbac.yaml`: Application for verifier RBAC resources.

`gitops/verifier_rbac/` contains the Role and RoleBinding resources used for the DevBoard verifier permissions.

The ApplicationSet generates Applications from its configured generator/template. When deleting the ApplicationSet, understand whether generated Applications and their resources have cascading deletion configured. Review the finalizer and deletion propagation before relying on a cleanup script.

## 4. Bootstrap script

`scripts/devboard-k8s-bootstrap.sh` bridges the infrastructure and GitOps phases. It checks cluster access, prepares prerequisites, waits for required CRDs and External Secrets readiness, and registers Argo CD Applications.

The script supports `apply` and `delete`. Before running `delete`, inspect the current script and verify:
- `apply` and `delete` argument handling.
- Interactive confirmation for destructive actions.
- The observability ApplicationSet is deleted before its generated Applications so it cannot recreate them during cleanup.
- Cascading finalizer behavior.
- Removal of direct resources in reverse dependency order.
- Protection of Terraform-managed AWS infrastructure and persistent data.

Do not assume that deleting Argo CD Applications is harmless. Cascading deletion can remove cluster resources and persistent workloads.

## 5. Resource ownership

Use a single declarative owner for each resource.

If Argo CD manages a manifest, update Git and let Argo CD reconcile it. Avoid separately running `kubectl apply` against the same resource as a normal deployment workflow.

Imperative `kubectl` commands remain useful for diagnostics, emergency recovery and resources intentionally managed outside GitOps.

## 6. Secrets integration

The External Secrets Operator is installed through an Argo CD Application. Kubernetes custom resources configure the AWS Secrets Manager store and individual ExternalSecrets.

The operator reads selected values from AWS Secrets Manager using its IAM identity and creates/updates Kubernetes Secrets in the target namespaces.

The application should consume the resulting Kubernetes Secret through the relevant Deployment configuration. Do not commit secret values to Git.

## 7. Networking and TLS

The repository configures Kubernetes Gateway API resources and Envoy Gateway. The current external entry point is an AWS Classic Load Balancer (CLB) provisioned for the Envoy proxy Service in `envoy-gateway-system`. The Service is `type: LoadBalancer`; it has no NLB `loadBalancerClass` or NLB-specific annotations. Terraform disables the AWS Load Balancer Controller Service mutator webhook.

The Gateway is named `devboard-gateway-nlb` for historical reasons. Its live address was confirmed to be a CLB hostname; do not infer the AWS load-balancer type from the Kubernetes Gateway name. HTTPRoute resources describe how requests are directed to Services.

cert-manager manages certificate resources using the configured ACME ClusterIssuer. Verify the solver type, issuer contact details, DNS/HTTP challenge configuration and Cloudflare permissions in the current manifests before describing the exact certificate validation flow.

ExternalDNS watches `gateway-httproute` resources and updates DNS records through Cloudflare. It is restricted to `devboard.site`, filtered by `external-dns.kubernetes.io/manage=true`, uses TXT ownership with owner ID `devboard-eks-external-dns`, and uses `upsert-only` policy. The configured TXT prefix is `cname-`. Keep the policy `upsert-only` unless you deliberately intend ExternalDNS to delete records it no longer observes.

## 8. Useful commands

```bash
# Confirm current context and cluster
kubectl config current-context
kubectl cluster-info

# Inspect namespaces and nodes
kubectl get namespaces
kubectl get nodes -o wide

# Inspect Argo CD Applications and ApplicationSets
kubectl get applications -n argocd
kubectl get applicationsets -n argocd

# Inspect workloads
kubectl get deployments,statefulsets,pods,services -n devboard

# Inspect Gateway API
kubectl get gatewayclass,gateway,httproute -A

# Inspect certificate and external secrets status
kubectl get certificates,clusterissuers -A
kubectl get externalsecrets,clustersecretstores -A
```

## 9. Troubleshooting sequence

1. Confirm the active Kubernetes context and namespace.
2. Check the Argo CD Application sync and health state.
3. Inspect the owning Application's events and comparison status.
4. Check the workload Deployment/StatefulSet and Pod events.
5. Inspect container logs and probes.
6. Check Service selectors/endpoints and network routing.
7. For storage, inspect PVC, PV, StorageClass and EBS CSI controller events.
8. For secrets, inspect ExternalSecret and SecretStore readiness without printing secret values.
9. For TLS/DNS, inspect Certificate, CertificateRequest, Order/Challenge, Gateway and ExternalDNS logs.

## 10. Current ingress verification

The recorded live verification showed the Envoy proxy Service and Gateway exposing the same CLB hostname, Gateway `PROGRAMMED=True`, and only one Kubernetes Service of type `LoadBalancer`.

```bash
kubectl get svc -n envoy-gateway-system -o wide
kubectl get gateway -n devboard -o wide
kubectl get svc -A --field-selector spec.type=LoadBalancer -o wide
```

The AWS Classic ELB API (not the ELBv2 API) identified the hostname as an internet-facing Classic Load Balancer. Both `devboard.site` and `www.devboard.site` were subsequently confirmed reachable over HTTPS. These are point-in-time results; repeat the checks after ingress changes.
