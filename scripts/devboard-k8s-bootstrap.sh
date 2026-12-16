#!/usr/bin/env bash
#
# DevBoard Kubernetes bootstrap
# Usage:
#   ./scripts/apply-devboard-k8s.sh apply
#   ./scripts/apply-devboard-k8s.sh delete
#
# Prerequisites:
# - kubectl configured for the target EKS cluster
# - Argo CD installed (for both actions)
# - Envoy Gateway controller installed before Gateway API resources are synced
# - ESO IAM/IRSA and AWS Secrets Manager entries configured (for apply)
#
# IMPORTANT:
# devboard-raw owns the k8s/ directory. This script creates prerequisites and
# registers Argo CD Applications; Argo CD applies k8s/ resources. It deliberately
# does not kubectl-apply those same application manifests a second time.

set -Eeuo pipefail

ROOT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
KUBECTL="${KUBECTL:-kubectl}"
WAIT_TIMEOUT="${WAIT_TIMEOUT:-300s}"
APP_WAIT_TIMEOUT="${APP_WAIT_TIMEOUT:-900s}"
CRD_WAIT_INTERVAL="${CRD_WAIT_INTERVAL:-5}"
ACTION="${1:-}"

log() { printf '\n[DevBoard] %s\n' "$*"; }
die() { printf '\n[ERROR] %s\n' "$*" >&2; exit 1; }
apply_file() { "$KUBECTL" apply -f "$1"; }
delete_file() { "$KUBECTL" delete -f "$1" --ignore-not-found=true --wait=true; }

# Argo CD Applications reconcile asynchronously. A CRD may not exist yet when
# the Application is first created, so poll for both existence and Established.
wait_for_crds() {
  local timeout_seconds="${APP_WAIT_TIMEOUT%s}"
  local deadline=$(( $(date +%s) + timeout_seconds ))
  local crd condition all_established remaining

  log "Waiting up to ${APP_WAIT_TIMEOUT} for CRDs: $*"
  while true; do
    all_established=true

    for crd in "$@"; do
      if ! "$KUBECTL" get crd "$crd" >/dev/null 2>&1; then
        all_established=false
        continue
      fi

      condition="$("$KUBECTL" get crd "$crd" \
        -o jsonpath='{.status.conditions[?(@.type=="Established")].status}' 2>/dev/null || true)"
      if [[ "$condition" != "True" ]]; then
        all_established=false
      fi
    done

    if [[ "$all_established" == true ]]; then
      log "All requested CRDs are Established"
      return 0
    fi

    remaining=$(( deadline - $(date +%s) ))
    if (( remaining <= 0 )); then
      "$KUBECTL" get crd "$@" 2>/dev/null || true
      die "Timed out after ${APP_WAIT_TIMEOUT} waiting for CRDs: $*"
    fi

    sleep "$CRD_WAIT_INTERVAL"
  done
}

usage() {
  cat <<'EOF'
Usage:
  ./scripts/apply-devboard-k8s.sh apply
  ./scripts/apply-devboard-k8s.sh delete

Actions:
  apply   Create prerequisites and register Argo CD Applications.
  delete  Delete Argo CD-managed resources and bootstrap resources.
EOF
}

[[ "$ACTION" == "apply" || "$ACTION" == "delete" ]] || {
  usage
  die "Provide exactly one supported action: apply or delete."
}

command -v "$KUBECTL" >/dev/null 2>&1 || die "kubectl not found."
[[ -d "$ROOT_DIR/gitops" && -d "$ROOT_DIR/k8s" ]] || die "Expected gitops/ and k8s/ beside this script."

log "Checking cluster connectivity"
"$KUBECTL" cluster-info >/dev/null

# Delete an Argo CD Application and cascade deletion to the resources it owns.
# The resources finalizer asks the Argo CD application controller to remove
# managed resources before the Application itself is removed.
delete_argocd_app() {
  local app="$1"

  if "$KUBECTL" get application "$app" -n argocd >/dev/null 2>&1; then
    log "Cascading deletion of Argo CD Application: $app"
    "$KUBECTL" patch application "$app" -n argocd \
      --type=merge \
      -p '{"metadata":{"finalizers":["resources-finalizer.argocd.argoproj.io"]}}'
    "$KUBECTL" delete application "$app" -n argocd --wait=true
  else
    log "Argo CD Application '$app' not found; skipping"
  fi
}

do_apply() {
  log "1/7 - Creating application namespaces"
  apply_file "$ROOT_DIR/k8s/namespace.yml"
  apply_file "$ROOT_DIR/gitops/cert-manager/namespace.yaml"
  apply_file "$ROOT_DIR/gitops/ollama/ollama-namespace.yaml"
  apply_file "$ROOT_DIR/gitops/external-dns/external-dns-namespace.yaml"

  log "2/7 - Applying verifier RBAC"
  apply_file "$ROOT_DIR/gitops/verifier_rbac/"

  log "3/7 - Installing cert-manager resources"
  apply_file "$ROOT_DIR/gitops/cert-manager/cert-manager.yaml"
  wait_for_crds \
    certificates.cert-manager.io \
    clusterissuers.cert-manager.io
  apply_file "$ROOT_DIR/gitops/cert-manager/clusterissuer.yaml"

  log "4/7 - Installing External Secrets Operator through Argo CD"
  apply_file "$ROOT_DIR/gitops/argocd/external-secrets.yaml"
  wait_for_crds \
    clustersecretstores.external-secrets.io \
    externalsecrets.external-secrets.io

  log "Applying ClusterSecretStore and waiting for readiness"
  apply_file "$ROOT_DIR/k8s/external-secrets/cluster-secret-store.yaml"
  "$KUBECTL" wait \
    --for=jsonpath='{.status.conditions[?(@.type=="Ready")].status}'=True \
    clustersecretstore/aws-secrets-manager --timeout="$WAIT_TIMEOUT"

  log "Applying ExternalSecrets"
  apply_file "$ROOT_DIR/k8s/external-secrets/postgres-external-secret.yaml"
  apply_file "$ROOT_DIR/k8s/external-secrets/cloudflare-external-secret.yaml"

  log "Waiting for application and Cloudflare credentials to synchronize"
  "$KUBECTL" wait \
    --for=jsonpath='{.status.conditions[?(@.type=="Ready")].status}'=True \
    externalsecret/postgres-credentials -n devboard --timeout="$WAIT_TIMEOUT"
  "$KUBECTL" wait \
    --for=jsonpath='{.status.conditions[?(@.type=="Ready")].status}'=True \
    externalsecret/cloudflare-api-token -n external-dns --timeout="$WAIT_TIMEOUT"
  "$KUBECTL" wait \
    --for=jsonpath='{.status.conditions[?(@.type=="Ready")].status}'=True \
    externalsecret/cloudflare-api-token -n cert-manager --timeout="$WAIT_TIMEOUT"

  log "5/7 - Registering observability and Ollama Applications"
  apply_file "$ROOT_DIR/gitops/argocd/observability.yaml"
  apply_file "$ROOT_DIR/gitops/argocd/ollama.yaml"

  log "6/7 - Applying Ollama workload manifests"
  apply_file "$ROOT_DIR/gitops/ollama/ollama-pvc.yaml"
  apply_file "$ROOT_DIR/gitops/ollama/ollama-service.yaml"
  apply_file "$ROOT_DIR/gitops/ollama/ollama-deployment.yaml"

  log "7/7 - Registering ExternalDNS and DevBoard Applications"
  apply_file "$ROOT_DIR/gitops/argocd/external-dns.yaml"
  apply_file "$ROOT_DIR/gitops/argocd/devboard-raw.yaml"

  log "Bootstrap complete"
  cat <<'EOF'

Argo CD now reconciles the registered Applications.
The devboard-raw Application owns k8s/, so its resources are intentionally
not applied directly by this script.

Check Argo CD Application health/sync status before exposing traffic.
EOF
}

do_delete() {
  log "WARNING: this removes DevBoard Kubernetes resources from the current context."
  log "The EKS cluster, VPC, and other Terraform-managed AWS infrastructure are NOT deleted."

  if [[ -t 0 ]]; then
    read -r -p "Type 'delete' to continue: " confirmation
    [[ "$confirmation" == "delete" ]] || die "Deletion cancelled."
  else
    die "Deletion requires an interactive terminal for confirmation."
  fi

  log "1/5 - Deleting Argo CD Applications (with cascading resource deletion)"
  # Delete the application that owns k8s/ first, before removing its dependencies.
  delete_argocd_app "devboard-raw"
  delete_argocd_app "external-dns"
  delete_argocd_app "observability-logging"
  delete_argocd_app "observability-metrics"
  delete_argocd_app "observability-tracing"
  delete_argocd_app "ollama"
  delete_argocd_app "external-secrets"
  delete_argocd_app "cert-manager"

  log "2/5 - Removing directly applied External Secrets resources"
  delete_file "$ROOT_DIR/k8s/external-secrets/postgres-external-secret.yaml"
  delete_file "$ROOT_DIR/k8s/external-secrets/cloudflare-external-secret.yaml"
  delete_file "$ROOT_DIR/k8s/external-secrets/cluster-secret-store.yaml"

  log "3/5 - Removing directly applied Ollama resources"
  delete_file "$ROOT_DIR/gitops/ollama/ollama-deployment.yaml"
  delete_file "$ROOT_DIR/gitops/ollama/ollama-service.yaml"
  delete_file "$ROOT_DIR/gitops/ollama/ollama-pvc.yaml"

  log "4/5 - Removing verifier RBAC"
  delete_file "$ROOT_DIR/gitops/verifier_rbac/"

  log "5/5 - Removing bootstrap namespaces"
  # Namespace deletion removes remaining namespaced resources in these namespaces.
  delete_file "$ROOT_DIR/gitops/ollama/ollama-namespace.yaml"
  delete_file "$ROOT_DIR/gitops/cert-manager/namespace.yaml"
  delete_file "$ROOT_DIR/k8s/namespace.yml"

  log "Deletion requests completed"
  cat <<'EOF'

DevBoard Kubernetes resources have been requested for deletion.
Namespace and Argo CD cascading deletion may take time to finish.

The EKS cluster, VPC, IAM infrastructure, and Terraform state are untouched.
EOF
}

case "$ACTION" in
  apply)  do_apply ;;
  delete) do_delete ;;
esac
