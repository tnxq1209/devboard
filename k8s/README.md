# Kubernetes Manifests

This directory contains the DevBoard application resources synchronized by the `devboard-raw` Argo CD Application.

## Resources

- Frontend Deployment, Service and HPA.
- Go backend Deployment and Service.
- Python AI service Deployment and Service.
- PostgreSQL StatefulSet and Service.
- ConfigMap and database initialization configuration.
- GatewayClass, Gateway, HTTPRoute and redirect/proxy configuration.
- cert-manager Certificate.
- External Secrets resources in `external-secrets/`.

## Image updates

The CI manifest-update workflow updates the application deployment image references after building, signing and verifying images. The deployment references use registry digests where configured by the workflow.

Do not manually replace a digest with `latest` as a routine deployment mechanism. Commit intended changes to Git and allow Argo CD to reconcile them.

## Operational checks

```bash
kubectl get deployments,statefulsets,services,pods -n devboard
kubectl get gatewayclass,gateway,httproute -A
kubectl get certificates -A
kubectl get externalsecrets -A
```

Inspect labels/selectors, ports, probes, resource requests/limits, volume claims and security contexts before changing a workload.

See [Kubernetes and GitOps](../docs/KUBERNETES-GITOPS.md).
