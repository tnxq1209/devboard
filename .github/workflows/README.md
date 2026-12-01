# GitHub Actions Workflows

## Workflow inventory

| File | Purpose |
|---|---|
| `devsecops-ci.yml` | Top-level CI orchestration |
| `secret-scanning.yml` | Gitleaks repository secret scan |
| `code-quality.yml` | Frontend, Go and Python lint/quality checks |
| `code-test.yml` | Frontend, Go and Python tests |
| `dependency-scan.yml` | npm audit, govulncheck and pip-audit |
| `sonar-scan.yml` | SonarQube analysis |
| `build-push.yml` | Matrix Docker builds, Hadolint, Trivy, SBOM, push and Cosign signing |
| `update-manifest.yml` | Cosign verification and Kubernetes image digest updates |
| `post-deployment-verify.yml` | EKS/Argo CD and verifier RBAC checks |
| `terraform.yml` | Terraform fmt/validate, TFLint, Checkov and Trivy config scan |
| `dast.yml` | Manually dispatched OWASP ZAP baseline scan |

## Main CI flow

`devsecops-ci.yml` calls reusable workflows with `workflow_call`. The quality, test, dependency and Sonar jobs follow secret scanning. Image building follows the required checks. The manifest-update workflow follows image publication. Post-deployment verification follows the manifest update.

## Required configuration

Review GitHub repository Actions secrets/variables for the Docker Hub token/username and SonarQube token/organization/project key. The post-deployment job also requires a self-hosted runner with the configured labels and AWS OIDC/EKS access.

## Security note

Some scans are informational/non-blocking in the checked-in configuration. Review `soft_fail`, `continue-on-error` and scanner failure settings before treating a workflow as a required security gate.
