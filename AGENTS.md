# AGENTS.md — DevBoard / DevOps Project Context

## Purpose

This file gives coding agents (including OpenAI Codex) durable context for working in this repository. Treat the checked-out repository and live cloud configuration as the source of truth. Some details below describe the project's known history and may have changed; verify them before making changes.

## Working style

- First state briefly what you intend to inspect or change, then do the work.
- Be concise and task-focused. Avoid long tutorials unless asked.
- When troubleshooting, explain the error and likely cause, then apply a targeted fix step by step.
- Prefer practical prevention advice only when it materially helps.
- Do not repeatedly ask the user to run validation commands. Run relevant checks yourself when the environment permits, and report exactly what was and was not verified.
- Do not invent infrastructure, file paths, secrets, resource IDs, or successful deployment states.
- Inspect the existing implementation before editing. Preserve established conventions unless there is a clear reason to change them.
- Make the smallest safe change that solves the task.
- Never expose, print, commit, or place credentials, tokens, kubeconfigs, private keys, or secret values in logs or generated files.

## Project overview

The main project is **DevBoard**, a multi-service application with a React frontend, Go backend, and PostgreSQL database. The repository has also been used to practice and demonstrate an AWS/EKS-based DevOps workflow.

Known components from the project's history:

- Frontend: React with Vite.
- Backend: Go using the Gin framework.
- AI service: Python service, with its application entry point at `ai-service/app/main.py`.
- Database: PostgreSQL (previously `postgres:16-alpine` in local/container setup).
- Backend routes include `/health`, `/projects`, `/tasks`, `PATCH /tasks/:id`, and `GET /search`. Confirm exact methods, middleware, and route behavior in `backend/main.go`.
- AI service routes include `/health`, `/model/check`, `/summarise`, and `/ask`. Confirm exact behavior in `ai-service/app/main.py`.
- Backend and AI service include Prometheus and OpenTelemetry instrumentation.
- The repository includes observability configuration for metrics, logging, and tracing under `observability/`.
- Container images are built and pushed to Docker Hub.
- Kubernetes manifests are stored in a `k8s/` directory; inspect the current tree to determine the exact layout.
- GitOps configuration is stored in a `gitops/` directory; inspect before assuming the current Argo CD application layout.
- Terraform configuration provisions AWS infrastructure, with modules previously organized around VPC, IAM, and EKS.

## Known deployment architecture and history

The intended deployment flow has been:

1. GitHub Actions runs CI workflows for code quality, dependency/security checks, and container builds.
2. Images are pushed to Docker Hub.
3. A manifest-update workflow updates Kubernetes image tags in the repository.
4. Argo CD watches the GitOps configuration and reconciles the Kubernetes cluster.
5. The application runs on AWS EKS.

Important historical details:

- Checked-in Terraform defaults currently specify AWS region `us-east-1`.
- EKS cluster name: `devboard-eks`.
- Checked-in Terraform defaults currently specify node instance type `m7i-flex.large` and a maximum node count of 4. Read `variables.tf` and `docs/INFRASTRUCTURE.md` (and the relevant Terraform module files) for the full current desired/minimum/maximum settings.
- These are repository defaults, not proof of live AWS configuration. Do not infer live state from Terraform defaults; inspect the configured backend/state and query AWS only when authorized.
- Argo CD previously reported the application `devboard-raw` as Synced and Healthy.
- Kubernetes rollout checks previously succeeded for the AI service, backend, and frontend deployments.
- Previously observed image names included:
  - `tnxq1209/devboard-ai-service`
  - `tnxq1209/devboard-backend`
  - `tnxq1209/devboard-frontend`
- The current build workflow publishes SHA-based image tags and signs the images. Do not assume it publishes `latest`.
- The separate manifest-update workflow verifies image signatures, resolves the built image, and writes its immutable digest (`image@sha256:...`) into the Kubernetes manifests. The checked-in deployment manifests use digest-pinned images rather than `sha-...` tags.
- Preserve this supply-chain flow: build and push SHA-tagged image, verify/sign as implemented, then deploy by immutable digest. Inspect `.github/workflows/build-push.yml`, `.github/workflows/update-manifest.yml`, and `k8s/` before changing it.

Do not assume the live cluster still exists, is running, or has the same resources. Confirm current state before making cloud changes.

## CI/CD conventions

The project uses reusable GitHub Actions workflows (`workflow_call`) and a CI/CD pipeline with responsibilities including:

- Code quality, linting, and SonarQube analysis.
- Dependency and vulnerability scanning.
- Secret scanning.
- Dockerfile linting with Hadolint.
- Container image scanning with Trivy.
- DAST security testing.
- Terraform formatting/validation and infrastructure checks.
- Docker Buildx builds with GitHub Actions cache (`type=gha`).
- Image publishing and image signing.
- SBOM generation, with SBOM files uploaded as GitHub Actions artifacts (not published to Docker Hub or the image registry).
- Signature verification and immutable image-digest updates in Kubernetes manifests.
- Argo CD-based GitOps deployment.
- Post-deployment verification.

Inspect `.github/workflows/` for the authoritative workflow names, triggers, reusable-workflow contracts, permissions, and execution order. The post-deployment verification workflow currently specifies `runs-on: ubuntu-latest`; confirm the checked-in workflow before relying on runner details.

Historical implementation notes:

- The build workflow used `docker/setup-buildx-action` and `docker/build-push-action`.
- Image tags included `latest` and `sha-${{ github.sha }}`.
- The manifest update logic targeted services including `ai-service`, `backend`, and `frontend`.
- Artifact upload steps were intended to run even when earlier checks failed (for example, with `if: always()`), while preserving the workflow's failure status.
- CD was intentionally moved away from GitHub Actions and handled by Argo CD on EKS.

When changing workflows:

- Preserve reusable workflow inputs, secrets, permissions, and caller/callee contracts.
- Use least-privilege `permissions`.
- Pin third-party actions to verified versions or full commit SHAs according to repository policy.
- Do not put secrets in workflow arguments, command output, artifacts, or manifests.
- Keep immutable SHA-based deployment tags; do not silently replace them with mutable-only tags.
- Ensure a failed security or quality check still fails the workflow even if reports are uploaded afterward.
- Avoid adding a second CD mechanism if Argo CD is already the deployment controller.
- Check workflow triggers carefully to avoid accidental loops when automation commits manifest changes.
- Do not assume a self-hosted runner is available; inspect runner labels and workflow configuration.

## Terraform and AWS practices

Terraform is organized into separate configurations/modules for:

- S3 backend bucket bootstrap resources in `terraform/backend-s3/`.
- The root `terraform/` configuration, which consumes the S3 backend for remote state.
- VPC networking (subnets, internet gateway, NAT gateway, route tables).
- IAM roles and policies.
- EKS cluster and node groups.
- Cluster add-ons, including Helm-managed platform components.
- EKS add-ons, including the EBS CSI driver.

Read `terraform/README.md` and the current Terraform directory structure before assuming module boundaries or applying changes.

Known historical issue:

- The EBS CSI controller previously failed with `AssumeRoleWithWebIdentity` / STS `AccessDenied` (HTTP 403).
- The root cause was investigated in the IAM trust policy's OIDC condition key format.
- The EBS CSI add-on also previously timed out waiting to become `ACTIVE`, and the cluster temporarily reported a degraded state due to insufficient replicas.
- The cluster was later observed as `ACTIVE`.

When working on AWS/Terraform:

- Inspect Terraform modules, state configuration, provider versions, variables, and outputs before proposing changes.
- Run `terraform fmt` and, where credentials and backend access permit, `terraform validate` and `terraform plan` before applying.
- Never run `terraform apply`, `terraform destroy`, or other billable/destructive cloud operations without explicit user approval for that operation.
- Explain expected cost and resource impact before creating or scaling billable AWS resources.
- Prefer plans and targeted diagnosis over speculative changes.
- Do not expose Terraform state contents or secrets. Treat state files as sensitive.
- Do not change IAM trust policies, OIDC provider configuration, or cluster networking without checking the exact service account, issuer, role ARN, and condition keys.
- Avoid hardcoding account IDs, ARNs, subnet IDs, or credentials.
- Do not assume the historical region, cluster name, node size, or capacity is still current; read the current configuration.

## Kubernetes and Argo CD practices

- Treat Git as the source of truth for declarative application configuration.
- Prefer changing manifests or Helm/Kustomize sources tracked by Git, then let Argo CD reconcile them.
- Do not make untracked live-cluster changes unless the user explicitly asks for an emergency/manual change.
- Before changing a workload, inspect its Deployment/StatefulSet, Service, ConfigMap, Secret references, probes, resource requests/limits, and image policy.
- Never print Secret values. It is acceptable to inspect Secret names and key names when needed.
- Use rollout status and Argo CD sync/health state to verify deployment progress when cluster access is available.
- Do not claim a deployment succeeded based only on a successful Git commit or image push.
- Avoid deleting or replacing cluster resources without explaining the impact and obtaining approval.

## Containers and application build

- Inspect each service's existing Dockerfile and build context before editing.
- Preserve multi-stage builds where they reduce runtime image size or attack surface.
- Use non-root runtime users where practical.
- Prefer minimal, maintained base images and rebuild regularly for security updates.
- Do not blindly upgrade all dependencies or base images; check compatibility with the project's runtime and lockfiles.
- The frontend previously used Node-based multi-stage builds. The backend is Go. Confirm current versions from `package.json`, lockfiles, `go.mod`, and Dockerfiles.
- The current backend module requires Go 1.26, while the backend Dockerfile build stage uses Go 1.27.3. Keep local development, CI, and container builds compatible with the module's declared Go version; inspect `go.mod` and the Dockerfile before changing toolchain versions.
- A previous frontend dependency issue involved a Vite major-version mismatch with `@vitejs/plugin-react`. Check peer dependency compatibility before changing frontend versions.
- Run vulnerability scans when available, but distinguish newly introduced findings from pre-existing findings and explain severity and reachability where possible.

## Observability

- The backend and AI service have Prometheus and OpenTelemetry instrumentation.
- Observability configuration for metrics, logging, and tracing is stored under `observability/`.
- Before changing instrumentation or deployment configuration, inspect the application code and the corresponding collector/exporter, dashboards, and Kubernetes configuration.
- Do not assume a telemetry backend is currently running or reachable merely because configuration exists in the repository.
- Avoid exposing sensitive telemetry attributes, authorization headers, tokens, or personal data in logs and traces.

## Security expectations

- Follow least privilege for AWS IAM, GitHub Actions, Kubernetes RBAC, and application permissions.
- Never commit `.env` files, credentials, kubeconfigs, Terraform state, private keys, or generated secret material.
- Check `.gitignore` and repository secret-scanning configuration before generating files that may contain sensitive data.
- Use Kubernetes Secrets or an approved secret manager for secret values; do not place secret values directly in manifests.
- Do not weaken or disable security checks merely to make CI pass. If a check is noisy or incorrect, explain the evidence and make a narrow, documented adjustment.
- Treat dependency, container, and infrastructure scan findings as actionable; do not claim an image is secure merely because a scan completed.

## Repository exploration checklist

At the start of a task, inspect only what is relevant, but use these files/directories as likely entry points:

- `.github/workflows/`
- `frontend/`
- `backend/`
- `ai-service/`
- `observability/`
- `k8s/`
- `gitops/`
- `terraform/` (including backend and cluster add-on configurations)
- `docs/INFRASTRUCTURE.md`
- Terraform directories and module folders
- `docker-compose.yml` or compose files (if present)
- `README.md`
- `go.mod`, `package.json`, and lockfiles

The names above are based on project history, not a guarantee that every path exists. Use `pwd`, `ls`, and repository search to establish the current layout before editing.

## Response and handoff format

For substantial tasks, report:

1. **What changed** — files and behavior.
2. **Why** — the issue addressed or design choice.
3. **Verification** — commands/tests actually run and their results.
4. **Remaining risks** — anything not verified, any required manual action, and any potential cost or operational impact.

Keep the report concise. Do not say something was tested, deployed, synced, or fixed unless the corresponding evidence was observed.
