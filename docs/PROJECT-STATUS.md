# Project Status and Verification Checklist

This file is a practical checklist for keeping the DevBoard portfolio repository credible and ready for technical review.

## Documentation status

- [x] Root project overview refreshed.
- [x] Architecture and request-flow overview.
- [x] Terraform/state architecture documentation.
- [x] CI/CD and image supply-chain documentation.
- [x] Kubernetes and GitOps documentation.
- [x] Security and observability documentation.
- [x] Operations/troubleshooting notes.
- [x] Directory-level README files.

## Repository items to verify or improve

- [ ] Reconcile frontend Compose host/container port mapping (Nginx listens on 80 in the current frontend Dockerfile; Compose currently targets 4173).
- [ ] Decide whether the Python AI service should be included in local Compose, or document a separate local run procedure.
- [ ] Ensure the latest apply/delete bootstrap script is committed to `scripts/apply-devboard-k8s.sh`.
- [ ] Verify that bootstrap deletion handles the observability ApplicationSet and generated Applications safely.
- [ ] Verify the verifier RBAC Application is registered by the bootstrap process.
- [ ] Review CI scan enforcement settings and decide which findings should block image publication.
- [ ] Confirm DAST target protocol/URL handling and whether ZAP findings should fail the workflow.
- [ ] Confirm Kubernetes probes, resource requests/limits and security contexts for every workload.
- [ ] Document PostgreSQL backup/restore and persistent-volume retention if implemented; otherwise state that they are not yet implemented.
- [ ] Add screenshots of the live application, Argo CD sync/health, Grafana dashboards and tracing only after removing sensitive information.
- [ ] Confirm all GitHub Actions secrets/variables and self-hosted runner labels are documented without exposing values.
- [ ] Run all documented local commands from a clean checkout.

## Portfolio evidence to capture

- [ ] Architecture diagram reflecting the actual current cluster.
- [ ] GitHub Actions successful CI run.
- [ ] Docker Hub image digest and SBOM artifacts (no credentials).
- [ ] Argo CD Application Synced/Healthy view.
- [ ] Kubernetes workload status and HPA details.
- [ ] Prometheus/Grafana metrics dashboard.
- [ ] Loki log query result.
- [ ] Tempo trace showing service spans.
- [ ] Terraform plan with no unintended changes (redact account-specific details).

## Accuracy rule

Do not describe an item as implemented merely because a manifest or workflow file exists. Confirm it is installed, active and functioning in the target environment before using it as a résumé achievement.
