# DevBoard — Cloud-Native DevOps Platform

A full-stack application deployed to Amazon EKS using Terraform, Docker, GitHub Actions, and Argo CD GitOps. The repository demonstrates an end-to-end delivery workflow, AWS infrastructure provisioning, Kubernetes operations, secrets integration, and an observability stack.

> **Project status:** Personal engineering / portfolio project. The documentation describes the repository snapshot and the implementation decisions recorded during development. It is not a claim of production certification, formal SLA, disaster-recovery readiness, or compliance.

## At a glance

| Area | Implementation |
|---|---|
| Frontend | React + Vite, served by Nginx in the Kubernetes image |
| Backend | Go + Gin |
| AI service | Python application |
| Database | PostgreSQL |
| Containerization | Docker, multi-stage builds for frontend and Go backend |
| Cloud | AWS, region configured as `us-east-1` |
| Kubernetes | Amazon EKS |
| Infrastructure as Code | Terraform, split into infrastructure and add-ons states |
| CI | GitHub Actions: tests, lint/quality checks, dependency and secret scanning |
| Image security | Hadolint, Trivy, SBOM generation, Cosign keyless signing |
| Image registry | Docker Hub |
| CD / GitOps | Argo CD reconciles Kubernetes resources from Git |
| Networking | Kubernetes Gateway API, Envoy Gateway, AWS Classic Load Balancer (CLB) |
| TLS | cert-manager and ACME issuer configuration |
| DNS | ExternalDNS with Cloudflare |
| Secrets | AWS Secrets Manager and External Secrets Operator |
| Metrics | Prometheus and Grafana |
| Logging | Loki and Grafana Alloy |
| Tracing | OpenTelemetry Collector and Tempo |

## Architecture

```mermaid
flowchart TB
    U[User / Browser] --> DNS[Cloudflare DNS]
    DNS --> GW[AWS Classic Load Balancer]
    GW --> EG[Envoy Gateway]
    EG --> FE[React frontend]
    FE --> BE[Go API]
    BE --> DB[(PostgreSQL)]
    BE <--> AI[Python AI service]

    subgraph AWS[AWS account / us-east-1]
      subgraph EKS[Amazon EKS]
        GW
        EG
        FE
        BE
        DB
        AI
        ESO[External Secrets Operator]
        MON[Prometheus and Grafana]
        LOG[Loki and Alloy]
        TRACE[OpenTelemetry Collector and Tempo]
        ARGO[Argo CD]
      end
      SM[AWS Secrets Manager] --> ESO
    end

    GH[GitHub repository] --> CI[GitHub Actions CI]
    CI --> REG[Docker Hub images]
    CI --> MAN[Commit image digests to Git]
    MAN --> ARGO
    ARGO --> EKS
```

The diagram is a conceptual view. Confirm the current manifests and Argo CD Application sources before using it as an exact network-flow or deployment diagram.

## Delivery workflow

1. A code change is pushed to `master`.
2. GitHub Actions runs the configured quality, test, secret, dependency, and SonarQube jobs.
3. The image workflow builds the frontend, backend, and AI service images.
4. Trivy scans the images; the workflow generates SBOM artifacts and signs image digests with Cosign.
5. The manifest workflow downloads the image digest artifacts and verifies the signatures.
6. It updates the corresponding Kubernetes image references in Git and pushes the manifest commit.
7. Argo CD detects the Git change and reconciles the cluster.
8. The post-deployment workflow checks Argo CD sync/health and exercises the restricted verifier permissions.

GitHub Actions builds and publishes the images; Argo CD is responsible for Kubernetes reconciliation. The workflow does not use GitHub Actions as the Kubernetes deployment engine.

## Repository layout

```text
.
├── .github/workflows/     CI, security, Terraform and verification workflows
├── frontend/              React + Vite application
├── backend/               Go + Gin API
├── ai-service/            Python AI service
├── init/postgres/         PostgreSQL initialization SQL
├── k8s/                   Application Kubernetes resources
├── gitops/                Argo CD Applications and platform GitOps resources
├── observability/
│   ├── metrics/           ServiceMonitors, Prometheus rules and dashboards
│   ├── logging/           Loki, Alloy and logging dashboard configuration
│   └── tracing/           Tempo and OpenTelemetry Collector configuration
├── terraform/
│   ├── backend-s3/        Bootstrap for the remote state bucket
│   └── addons/            Cluster add-ons and supporting IAM
├── scripts/               Kubernetes bootstrap script
├── docker-compose.yml     Local frontend/backend/PostgreSQL stack
├── Makefile               Local development shortcuts
└── docs/                  Architecture, operations and engineering notes
```

## Run locally

### Prerequisites

- Docker Engine
- Docker Compose plugin
- `make` (optional)

### Start

```bash
cp .env.example .env
# Edit .env and replace demo credentials before using beyond local development.
docker compose config
docker compose up --build
```

The checked-in Compose file describes the frontend, Go backend, and PostgreSQL services. It does not currently include the Python AI service. The frontend host port maps to Nginx container port `80`.

Useful local commands:

```bash
make help
make up
make logs
make ps
make down
```

`make reset` runs `docker compose down -v` before starting again. This deletes named Compose volumes, including the local PostgreSQL data. Do not use it if you need to retain local database contents.

### Local ports

The ports are controlled by `.env.example`. Check the Compose file and the actual container listening ports before relying on the host mappings. In the uploaded repository snapshot, the frontend Dockerfile uses Nginx on port 80 while the Compose frontend mapping targets container port 4173; this needs to be reconciled before presenting the Compose setup as a verified one-command local experience.

## Infrastructure overview

Terraform is split into two application states stored in an S3 backend:

| Configuration | State key | Responsibility |
|---|---|---|
| `terraform/` | `dev/terraform.tfstate` | VPC, EKS, node group, cluster IAM, EKS add-ons, storage configuration |
| `terraform/addons/` | `dev/addons.tfstate` | EKS Blueprints add-ons, Helm releases, add-on IAM resources |

`terraform/backend-s3/` is a separate bootstrap configuration used to create and secure the S3 backend bucket. It is not a third state for the application infrastructure.

Read [Infrastructure](docs/INFRASTRUCTURE.md) before running Terraform. Never run `terraform destroy` against a shared or portfolio environment without reviewing the plan and understanding state ownership.

## Kubernetes and GitOps

- `k8s/` contains application workloads, Services, Gateway API resources, TLS resources, and External Secrets custom resources.
- `gitops/argocd/` contains Argo CD Application and ApplicationSet definitions.
- `gitops/` also contains cert-manager and Ollama resources.
- Argo CD owns the resources it synchronizes. Avoid applying the same GitOps-managed manifests directly with `kubectl`, because doing so creates competing ownership paths.
- The current public entry point is an AWS Classic Load Balancer created for the Envoy proxy Service (`type: LoadBalancer`). The AWS Load Balancer Controller Service mutator webhook is disabled, and the Service has no NLB `loadBalancerClass` or NLB annotations. This is the selected fallback after the account rejected the attempted ELBv2 load-balancer creation.

See [Kubernetes and GitOps](docs/KUBERNETES-GITOPS.md) and [CLB migration notes](CLB-MIGRATION.md).

## Observability

| Signal | Components | Repository guide |
|---|---|---|
| Metrics | Prometheus, Grafana, ServiceMonitors, PrometheusRules | [Metrics README](observability/metrics/README.md) |
| Logs | Loki, Grafana Alloy, Grafana datasource/dashboard | [Logging README](observability/logging/README.md) |
| Traces | OpenTelemetry Collector, Tempo, Grafana datasource | [Tracing README](observability/tracing/README.md) |

Observability configuration and dashboards are maintained under `observability/`. See [Observability overview](docs/OBSERVABILITY.md).

## Documentation

- [System architecture](docs/ARCHITECTURE.md)
- [Infrastructure and Terraform](docs/INFRASTRUCTURE.md)
- [CI/CD and supply-chain workflow](docs/CI-CD.md)
- [Kubernetes and Argo CD GitOps](docs/KUBERNETES-GITOPS.md)
- [Secrets and security](docs/SECURITY.md)
- [Observability](docs/OBSERVABILITY.md)
- [Operations and troubleshooting](docs/OPERATIONS.md)
- [Contributing and change workflow](CONTRIBUTING.md)
- [Terraform guide](terraform/README.md)
- [GitOps guide](gitops/README.md)
- [Kubernetes manifest guide](k8s/README.md)
- [Scripts guide](scripts/README.md)
- [Workflow guide](.github/workflows/README.md)

## Configuration and secrets

- `.env.example` contains local development defaults only. Replace demo values for any non-local use.
- Never commit `.env`, access keys, API tokens, kubeconfigs, private keys, or unredacted secret values.
- The EKS workloads obtain selected application secrets from AWS Secrets Manager through External Secrets Operator.
- GitHub-to-AWS access should use the configured GitHub Actions OIDC role rather than long-lived AWS access keys.
- Restrict the EKS public API endpoint CIDRs to trusted addresses.

See [Security](docs/SECURITY.md).

## Known limitations and verification items

1. The local Compose stack includes frontend, backend and PostgreSQL; the Python AI service is not included in Compose.
2. Terraform security scans include non-blocking settings (`soft_fail` / `continue-on-error`). A passing workflow does not mean every finding is fixed.
3. The reusable DAST workflow runs after manifest updates, waits for the configured gateway to return HTTP 200, and runs OWASP ZAP. ZAP findings are currently configured not to fail the workflow.
4. PostgreSQL backup/restore and persistent-volume recovery must be documented and tested before describing the platform as disaster-recovery ready.
5. The bootstrap `delete` action removes Kubernetes workloads and namespaces, including persistent-volume claims. Review the warning and current context before using it.
6. Verify chart versions, action versions, image references, and cloud resource settings against the live repository and AWS account before reproducing the deployment.

## Project goals

This project is intended to demonstrate practical understanding of:

- Building and testing multi-service applications.
- Containerizing services and publishing immutable image references.
- Provisioning AWS infrastructure using Terraform.
- Running application workloads on Amazon EKS.
- Implementing GitOps using Argo CD.
- Integrating cloud secrets with Kubernetes.
- Collecting metrics, logs and distributed traces.
- Applying security checks throughout the delivery lifecycle.
