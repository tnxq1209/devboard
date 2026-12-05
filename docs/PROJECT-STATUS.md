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

- [x] Reconcile frontend Compose host/container port mapping (Nginx listens on 80; Compose now targets container port 80).
- [ ] Decide whether the Python AI service should be included in local Compose, or document a separate local run procedure.
- [x] Document the actual bootstrap script path: `scripts/devboard-k8s-bootstrap.sh`.
- [x] Ensure bootstrap deletion removes the observability ApplicationSet before generated Applications.
- [ ] Verify the verifier RBAC Application is registered by the bootstrap process.
- [ ] Review CI scan enforcement settings and decide which findings should block image publication.
- [ ] Confirm DAST target protocol/URL handling and whether ZAP findings should fail the workflow.
- [ ] Confirm Kubernetes probes, resource requests/limits and security contexts for every workload.
- [ ] Document PostgreSQL backup/restore and persistent-volume retention if implemented; otherwise state that they are not yet implemented.
- [ ] Add screenshots of the live application, Argo CD sync/health, Grafana dashboards and tracing only after removing sensitive information.
- [ ] Confirm all GitHub Actions secrets/variables and self-hosted runner labels are documented without exposing values.
- [ ] Run all documented local commands from a clean checkout.
- [x] Document the current AWS Classic Load Balancer fallback and live Gateway/Service relationship.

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

## Final repository review (2026-12-05)

Static review of the uploaded repository snapshot found and corrected:
- Frontend Compose port mapping: host port now maps to Nginx container port `80` rather than `4173`.
- Bootstrap script examples and documentation now use the actual filename `devboard-k8s-bootstrap.sh`.
- Bootstrap deletion now removes the `observability-list` ApplicationSet before deleting its generated Applications, preventing the ApplicationSet from recreating them during cleanup.
- The directly applied cert-manager ClusterIssuer is deleted before the cert-manager Application/CRD is removed.
- Architecture, infrastructure, GitOps and operations documentation now describe the live CLB fallback rather than implying an NLB.

Static checks performed on this snapshot: all 67 Kubernetes/Helm/GitOps YAML files parsed successfully, and `bash -n` passed for the bootstrap script. These checks do not replace live AWS, Kubernetes, Helm rendering, Terraform plan, application tests or Argo CD health checks.

Known operational caution: the bootstrap `delete` action removes namespaces and workloads. PostgreSQL PVC/EBS data may be deleted; take and verify a backup first.
