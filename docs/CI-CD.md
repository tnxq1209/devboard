# CI/CD and Software Supply Chain

## 1. Overview

DevBoard uses GitHub Actions for continuous integration and image publication, then Argo CD for continuous delivery through GitOps.

```mermaid
flowchart TD
  PUSH[Push to master] --> SEC[Secret scanning]
  SEC --> Q[Code quality]
  SEC --> T[Automated tests]
  SEC --> D[Dependency scanning]
  SEC --> S[SonarQube]
  Q --> BUILD[Matrix image build]
  T --> BUILD
  D --> BUILD
  S --> BUILD
  BUILD --> L[Hadolint and Trivy image scan]
  L --> SBOM[Generate SBOM]
  SBOM --> SIGN[Cosign sign image digest]
  SIGN --> PUSHIMG[Push image to Docker Hub]
  PUSHIMG --> VERIFY[Verify signatures]
  VERIFY --> MANIFEST[Update image digests in Git]
  MANIFEST --> ARGO[Argo CD sync]
  ARGO --> POST[Post-deployment verification]
```

The actual workflow job dependencies are defined in `.github/workflows/devsecops-ci.yml`; the diagram summarizes their intended order.

## 2. Orchestration workflow

`devsecops-ci.yml` is the top-level reusable-workflow orchestrator. It is configured for pushes to `master` when selected application or workflow paths change.

The workflow:
- Runs secret scanning first.
- Runs code quality, dependency scanning, tests and SonarQube after secret scanning.
- Builds and publishes images after the quality/test/dependency/Sonar jobs succeed.
- Updates Kubernetes manifests after image publication.
- Runs post-deployment verification after the manifest update.

The workflow uses concurrency control to avoid overlapping master CI runs.

## 3. Quality and tests

| Workflow | Checks |
|---|---|
| `code-quality.yml` | Frontend lint, Go formatting/vet/lint, Python Ruff |
| `code-test.yml` | Frontend tests, `go test ./...`, Python pytest |
| `sonar-scan.yml` | SonarQube/SonarCloud analysis using configured project variables and token |
| `dependency-scan.yml` | npm audit, govulncheck, pip-audit (as defined in workflow) |
| `secret-scanning.yml` | Gitleaks scan of repository history |

Each reusable workflow is invoked by the top-level workflow using `workflow_call`.

## 4. Image build and scan

`build-push.yml` uses a matrix for:

- `frontend`
- `backend`
- `ai-service`

For each service it:
1. Checks out the repository.
2. Lints the Dockerfile with Hadolint.
3. Sets up Docker Buildx.
4. Builds an image tagged with the source commit SHA.
5. Scans the image with Trivy for HIGH and CRITICAL OS/library vulnerabilities.
6. Uploads scan output as a workflow artifact.
7. Generates a CycloneDX SBOM and uploads it.
8. Logs into Docker Hub and pushes the image.
9. Captures the image digest.
10. Signs the digest using Cosign keyless signing through GitHub Actions OIDC.
11. Uploads the digest as a workflow artifact for the manifest-update job.

The image is pushed using a SHA tag. The digest is the immutable image identity used by the subsequent manifest workflow.

## 5. Manifest update and signature verification

`update-manifest.yml` downloads the three image-digest artifacts and verifies each signature with Cosign.

The workflow checks:
- The digest has the expected `sha256:` format.
- The signing certificate identity matches the expected GitHub Actions workflow identity.
- The OIDC issuer is GitHub Actions.

It then updates the image references in the GitOps deployment manifests to digest references (`image@sha256:...`), checks that the source commit is still the latest `master` commit, and commits/pushes the manifest changes.

This creates a traceable relationship between a source commit, built image digest and deployment manifest revision.

## 6. Deployment and verification

Argo CD watches the Git repository and reconciles the Kubernetes manifests. The post-deployment workflow runs on a self-hosted runner labelled for EKS application verification.

It obtains AWS credentials through GitHub OIDC, updates kubeconfig, checks the verifier's Kubernetes permissions, waits for the `devboard-raw` Application to become Synced and Healthy at the expected Git revision, and performs post-deployment checks as implemented in the workflow.

GitHub Actions does not directly apply the application manifests as the normal CD mechanism. Argo CD performs reconciliation.

## 7. Additional workflows

- `terraform.yml`: Terraform formatting, validation, TFLint, Checkov and Trivy configuration scan.
- `dast.yml`: manually dispatched OWASP ZAP baseline scan against a supplied target.
- `post-deployment-verify.yml`: reusable post-deployment verification workflow.

The DAST workflow currently sets `fail_action: false`. The Terraform workflow has non-blocking settings for some scans. Do not describe these as strict security gates unless the workflow configuration is changed.

## 8. Required GitHub configuration

Review repository Settings → Secrets and variables → Actions. The workflows reference configuration such as:

- `DOCKERHUB_USERNAME`
- `DOCKERHUB_TOKEN`
- `SONAR_TOKEN`
- `SONAR_ORGANIZATION` (variable)
- `SONAR_PROJECT_KEY` (variable)

The post-deployment and Terraform automation also rely on an AWS IAM role configured for GitHub OIDC and the expected runner labels.

Do not put credentials in workflow YAML. Use GitHub secrets for sensitive tokens and variables for non-sensitive configuration. Prefer OIDC role assumption over long-lived AWS access keys.

## 9. CI/CD troubleshooting

| Symptom | Likely area to inspect |
|---|---|
| Workflow not triggered | `on.push.paths`, branch name, changed file paths |
| Reusable workflow cannot read secret | `secrets: inherit`, caller permissions and repository settings |
| Image build fails | Dockerfile, build context, package lockfiles, BuildKit logs |
| Trivy blocks image job | HIGH/CRITICAL image findings and `ignore-unfixed` behavior |
| Cosign verification fails | Uploaded digest, certificate identity, OIDC issuer, image repository |
| Manifest update finds no match | Deployment image reference path and expected image name |
| Argo CD does not deploy | Application source/path/target revision, sync status and repo credentials |
| Post-deployment job cannot connect | Self-hosted runner labels, AWS OIDC role, EKS access entry, network path |
