# GitOps and Argo CD

This directory contains Argo CD Application/ApplicationSet definitions and platform resources managed through GitOps.

## Argo CD definitions

`argocd/` contains:
- `devboard-raw.yaml` — application manifests from `k8s/`.
- `app-verifier-rbac.yaml` — verifier RBAC Application.
- `external-secrets.yaml` — External Secrets Operator Application.
- `external-dns.yaml` — ExternalDNS Application.
- `observability.yaml` — observability ApplicationSet.
- `ollama.yaml` — Ollama Application.

## Other resources

- `cert-manager/` contains cert-manager namespace, installation/Application and issuer configuration.
- `ollama/` contains Ollama namespace, PVC, Service and Deployment.
- `verifier_rbac/` contains Kubernetes Role and RoleBinding manifests.

## Ownership rule

When Argo CD manages a resource, update its Git source and let Argo CD reconcile it. Avoid applying the same resource separately with `kubectl apply` during normal operations.

ApplicationSet deletion requires particular care: inspect its generated Applications and cascade/finalizer behavior before deleting it. See [Kubernetes and GitOps](../docs/KUBERNETES-GITOPS.md).
