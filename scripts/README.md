# Operational Scripts

Scripts in this directory automate repeatable cluster operations.

## `devboard-k8s-bootstrap.sh`

The bootstrap script prepares Kubernetes prerequisites and registers Argo CD Applications. It checks cluster connectivity, creates required namespaces, installs/awaits prerequisite CRDs, configures External Secrets resources, waits for synchronization and registers the relevant GitOps Applications.

The repository snapshot supplied for this documentation contains the apply-only version. The working version discussed later adds `apply` and `delete` actions and cascading cleanup. Before committing or running that updated version, verify its current contents and ensure it handles:
- The verifier RBAC Application.
- The observability ApplicationSet and generated Applications.
- Cascading deletion finalizers.
- Dependency-aware deletion order.
- Interactive confirmation for destructive operations.
- No deletion of Terraform-managed AWS infrastructure.

Run from the repository root and confirm the current Kubernetes context before using either action:

```bash
./scripts/devboard-k8s-bootstrap.sh apply
./scripts/devboard-k8s-bootstrap.sh delete
```

Never run `delete` without understanding the resources and persistent data it will remove.

## `terraform/eks-dashboards.sh`

This helper updates kubeconfig for the configured EKS cluster, reads dashboard credentials from Kubernetes Secrets, starts local port-forwards for Argo CD and Grafana, and stops those processes on exit.

It prints dashboard credentials to the terminal. Use it only in a trusted local terminal and avoid screen-sharing or logging its output.

## Environment overrides

The dashboard script supports environment overrides for AWS region, cluster name, namespaces, Services and local/service ports. Inspect the script before relying on defaults in a different environment.
