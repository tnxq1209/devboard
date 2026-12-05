# Operations and Troubleshooting

## 1. Before operating the cluster

Confirm the active AWS identity, region and Kubernetes context. Commands against the wrong account or cluster can cause destructive changes.

```bash
aws sts get-caller-identity
aws configure get region
kubectl config current-context
kubectl cluster-info
```

## 2. Terraform

Run plans from the correct state directory:

```bash
terraform -chdir=terraform plan
terraform -chdir=terraform/addons plan
```

Investigate unexpected replacement or deletion actions before applying. The two configurations have separate state keys and should be managed independently.

## 3. Argo CD

```bash
kubectl get applications -n argocd
kubectl get applicationsets -n argocd
```

For an application with sync/health problems:
1. Inspect the Application status and events.
2. Check repository URL, revision and path.
3. Check whether manifests render successfully.
4. Inspect the affected Kubernetes resource and Pod events.
5. Check whether another controller or imperative command is modifying the same resource.

## 4. Workloads

```bash
kubectl get pods -A -o wide
kubectl get deployments,statefulsets -n devboard
kubectl describe pod <pod-name> -n devboard
kubectl logs <pod-name> -n devboard --all-containers
kubectl get events -n devboard --sort-by=.lastTimestamp
```

Typical symptoms:

| Symptom | First checks |
|---|---|
| `ImagePullBackOff` | Image repository/tag/digest, registry availability, pull secret |
| `CrashLoopBackOff` | Container logs, startup configuration, probes, dependencies |
| `Pending` Pod | Node capacity, taints/tolerations, PVC binding, scheduling constraints |
| `OOMKilled` | Memory requests/limits, actual memory use, workload behavior |
| Service has no endpoints | Service selector versus Pod labels and readiness |
| PVC pending | StorageClass, EBS CSI controller, topology and IAM |
| Secret missing | ExternalSecret status, SecretStore readiness, IAM and remote secret name |

## 5. Gateway, DNS and TLS

```bash
kubectl get gatewayclass,gateway,httproute -A
kubectl get certificates,certificaterequests -A
kubectl get challenges,orders -A
```

Check:
- GatewayClass controller and Gateway conditions.
- Listener hostname, protocol and TLS configuration.
- HTTPRoute parent references and backend Service/port.
- cert-manager issuer and challenge status.
- ExternalDNS filters, domain scope, credentials and controller logs.

Do not expose Cloudflare tokens or certificate private keys when collecting diagnostics.

### Envoy Gateway / Classic Load Balancer checks

```bash
kubectl get svc -n envoy-gateway-system -o wide
kubectl get gateway -n devboard -o wide
kubectl get svc -A --field-selector spec.type=LoadBalancer -o wide
kubectl describe gateway devboard-gateway-nlb -n devboard
```

The current public endpoint is an AWS Classic Load Balancer created for the Envoy proxy Service. Do not use the ELBv2 API to identify this CLB; use the Classic ELB API:

```bash
aws elb describe-load-balancers --region us-east-1
aws elb describe-instance-health --load-balancer-name <classic-lb-name> --region us-east-1
```

The Gateway's `PROGRAMMED` condition and the Service's external hostname should agree. A `404` from the raw load-balancer hostname can be expected because the HTTPRoutes match `devboard.site` and `www.devboard.site`; test with the intended Host header/domain instead.

## 6. External Secrets

```bash
kubectl get clustersecretstores
kubectl get externalsecrets -A
kubectl describe externalsecret <name> -n <namespace>
```

Check the SecretStore readiness, AWS identity permissions, remote secret identifier, target namespace and ExternalSecret refresh/status conditions. Do not print Secret data in support logs or screenshots.

## 7. Observability

- Metrics: confirm ServiceMonitor discovery, scrape targets and Prometheus query results.
- Logs: confirm Alloy is running and forwarding to Loki; inspect labels and datasource configuration.
- Traces: confirm instrumentation/exporter endpoint, Collector receiver/exporter health and Tempo availability.

## 8. Safe cleanup

The bootstrap script is `scripts/devboard-k8s-bootstrap.sh`:

```bash
./scripts/devboard-k8s-bootstrap.sh apply
./scripts/devboard-k8s-bootstrap.sh delete
```

The `delete` action is destructive. It removes the observability ApplicationSet and generated Applications, Argo CD-managed workloads, directly applied prerequisite resources and bootstrap namespaces. Deleting the `devboard` namespace can delete the PostgreSQL PVC; the StorageClass uses a `Delete` reclaim policy, so the backing EBS volume may also be deleted. Back up data before proceeding.

Before deleting Kubernetes resources:
- Confirm the active cluster context.
- Identify whether Terraform or Argo CD owns the resource.
- Check whether a PVC/PV or cloud resource contains persistent data.
- Understand ApplicationSet generated Application deletion behavior.
- Review finalizers and namespace deletion effects.
- Keep AWS infrastructure teardown separate from Kubernetes application cleanup.

A Kubernetes bootstrap script's delete action should never silently imply that the EKS cluster, VPC, Terraform states or AWS data stores are also deleted.
