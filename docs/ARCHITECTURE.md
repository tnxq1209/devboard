# DevBoard System Architecture

## 1. Purpose

DevBoard is a multi-service application used to demonstrate a cloud-native delivery platform. The system combines application services, AWS infrastructure, Kubernetes orchestration, GitOps, security automation and observability.

This document describes the architecture represented by the repository. It distinguishes the intended service relationships from details that must be verified against the live cluster.

## 2. Application components

| Component | Technology | Responsibility |
|---|---|---|
| Web frontend | React, Vite, Nginx | Browser UI and API requests |
| API backend | Go, Gin | Application API and data access |
| AI service | Python | AI-related API functionality |
| Database | PostgreSQL | Persistent relational data |

The frontend image is built from the React/Vite source and served by Nginx. Nginx also uses a configuration template with `BACKEND_URL` to proxy `/api/` requests.

The Go backend exposes application endpoints and uses PostgreSQL through its configured connection string. The Python service is packaged independently and has a `/health` endpoint used by its container healthcheck.

The local Compose file in this repository snapshot includes frontend, backend and PostgreSQL. The Kubernetes manifests include the AI service as well.

## 3. Request path

The public application entry path is designed around DNS, an AWS load-balancing endpoint and Gateway API:

```mermaid
flowchart LR
  B[Browser] --> D[Cloudflare DNS]
  D --> L[AWS Load Balancer]
  L --> E[Envoy Gateway]
  E --> H[HTTPRoute]
  H --> F[Frontend Service]
  F --> N[Nginx]
  N --> G[Go backend Service]
  G --> P[(PostgreSQL)]
  G <--> A[Python AI Service]
```

The exact listener, route match, backend references, TLS termination point and service ports are defined in the Kubernetes manifests. Inspect `k8s/gateway-nlb.yaml`, `k8s/gatewayclass.yaml`, `k8s/httproute.yml`, `k8s/http-redirect.yaml`, `k8s/envoy-proxy.yaml`, and the service/deployment files before changing traffic routing.

## 4. Platform components

| Concern | Implementation |
|---|---|
| Cloud network | AWS VPC with public, private and intra subnet tiers |
| Kubernetes | Amazon EKS |
| Compute | EKS managed node group |
| Container images | Docker Hub |
| Deployment reconciliation | Argo CD |
| Gateway | Kubernetes Gateway API and Envoy Gateway |
| Load balancing | AWS load-balancing integration |
| DNS | ExternalDNS and Cloudflare |
| TLS | cert-manager and ACME |
| Cloud secrets | AWS Secrets Manager |
| Kubernetes secret synchronization | External Secrets Operator |
| Metrics | Prometheus |
| Dashboards | Grafana |
| Logs | Grafana Alloy and Loki |
| Traces | OpenTelemetry Collector and Tempo |

## 5. Infrastructure and delivery boundaries

The platform is intentionally separated into layers:

1. Terraform infrastructure configuration provisions the VPC, EKS cluster, managed node group, IAM and core EKS capabilities.
2. Terraform add-ons configuration installs selected cluster-level components and supporting IAM resources.
3. The Kubernetes bootstrap script prepares prerequisites and registers Argo CD Applications.
4. Argo CD reconciles resources declared in Git.
5. GitHub Actions performs CI, image publication, manifest updates and post-deployment verification.

The Terraform states are separate; see [Infrastructure](INFRASTRUCTURE.md).

## 6. GitOps ownership

The `k8s/` directory is configured as a source for the `devboard-raw` Argo CD Application. Other Applications and an ApplicationSet are defined under `gitops/argocd/`.

A resource should have one clear reconciliation owner. Do not routinely apply a manifest directly with `kubectl` if Argo CD already manages that same resource. Direct imperative changes may be reverted by Argo CD or cause configuration drift.

## 7. Image identity and deployment traceability

The image workflow builds frontend, backend and AI service images. It publishes SHA-tagged images and captures their registry digests. The manifest workflow verifies the signed digests and writes digest references into the GitOps deployment manifests.

A digest reference (`image@sha256:...`) is content-addressed and more immutable than a mutable tag such as `latest`.

The deployment commit provides a link between source changes and the image references Argo CD applies.

## 8. Design trade-offs

- The VPC configuration enables a single NAT Gateway. This reduces cost compared with one NAT Gateway per Availability Zone but creates a shared availability and cross-AZ traffic dependency.
- The EKS public API endpoint is enabled and restricted by CIDR configuration. Keep the allowed ranges narrow.
- The checked-in node group defaults to one `t3.large` node with a maximum of three. This is a development/portfolio sizing choice, not proof of production capacity or high availability.
- Prometheus retention and persistent volume sizes are finite. They should be tuned to workload volume and budget.
- A single-node development cluster and single NAT Gateway should not be described as a highly available production design.

## 9. Further reading

- [Infrastructure](INFRASTRUCTURE.md)
- [CI/CD](CI-CD.md)
- [Kubernetes and GitOps](KUBERNETES-GITOPS.md)
- [Observability](OBSERVABILITY.md)
