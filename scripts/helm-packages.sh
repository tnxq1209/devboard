#!/usr/bin/env bash
set -Eeuo pipefail

usage() {
  cat <<'USAGE'
Usage: helm-packages.sh {install|uninstall|update}

Applies all Helm releases configured in terraform/addons. Set CLUSTER_NAME and
AWS_REGION to override the Terraform defaults (devboard-eks and us-east-1).
Requires helm, aws, and kubectl access to the target EKS cluster.
USAGE
}

if [[ $# -ne 1 ]]; then
  usage >&2
  exit 2
fi

ACTION=$1
case "$ACTION" in
  install|uninstall|update) ;;
  *) usage >&2; exit 2 ;;
esac

CLUSTER_NAME=${CLUSTER_NAME:-devboard-eks}
AWS_REGION=${AWS_REGION:-us-east-1}
SCRIPT_DIR=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
ADDONS_DIR=$(cd -- "$SCRIPT_DIR/.." && pwd)
REPO_DIR=$(cd -- "$ADDONS_DIR/../.." && pwd)

command -v helm >/dev/null || { echo 'helm is required' >&2; exit 1; }
if [[ $ACTION != uninstall ]]; then
  command -v aws >/dev/null || { echo 'aws CLI is required' >&2; exit 1; }
  command -v kubectl >/dev/null || { echo 'kubectl is required' >&2; exit 1; }
  aws eks update-kubeconfig --name "$CLUSTER_NAME" --region "$AWS_REGION"
fi

install_release() {
  local release=$1 namespace=$2 chart=$3 version=$4 values_file=${5:-}
  local -a args=(--namespace "$namespace" --version "$version")
  if [[ -n $values_file ]]; then args+=(--values "$values_file"); fi

  if [[ $ACTION == install ]]; then
    helm install "$release" "$chart" "${args[@]}" --create-namespace
  else
    helm upgrade --install "$release" "$chart" "${args[@]}" --create-namespace
  fi
}

remove_release() {
  local release=$1 namespace=$2
  helm uninstall "$release" --namespace "$namespace" --ignore-not-found
}

if [[ $ACTION == uninstall ]]; then
  # Reverse installation order. Namespaces are intentionally retained.
  remove_release alloy monitoring
  remove_release loki monitoring
  remove_release argocd argocd
  remove_release envoy-gateway envoy-gateway-system
  remove_release kube-prometheus-stack monitoring
  remove_release cluster-autoscaler kube-system
  remove_release aws-load-balancer-controller kube-system
  exit 0
fi

TEMP_DIR=$(mktemp -d)
trap 'rm -rf "$TEMP_DIR"' EXIT

helm repo add eks https://aws.github.io/eks-charts --force-update
helm repo add autoscaler https://kubernetes.github.io/autoscaler --force-update
helm repo add grafana-community https://grafana-community.github.io/helm-charts --force-update
helm repo add grafana https://grafana.github.io/helm-charts --force-update
helm repo update

VPC_ID=$(aws eks describe-cluster --name "$CLUSTER_NAME" --region "$AWS_REGION" \
  --query 'cluster.resourcesVpcConfig.vpcId' --output text)
AUTOSCALER_ROLE_ARN=$(aws iam get-role --role-name "${CLUSTER_NAME}-cluster-autoscaler" \
  --query 'Role.Arn' --output text)

cat >"$TEMP_DIR/aws-load-balancer-controller.yaml" <<EOF
clusterName: "$CLUSTER_NAME"
region: "$AWS_REGION"
vpcId: "$VPC_ID"
enableServiceMutatorWebhook: false
EOF

cat >"$TEMP_DIR/cluster-autoscaler.yaml" <<EOF
autoDiscovery:
  clusterName: "$CLUSTER_NAME"
rbac:
  serviceAccount:
    create: true
    name: cluster-autoscaler
    annotations:
      eks.amazonaws.com/role-arn: "$AUTOSCALER_ROLE_ARN"
EOF

cat >"$TEMP_DIR/kube-prometheus-stack.yaml" <<'EOF'
grafana:
  persistence:
    enabled: true
    type: pvc
    size: 3Gi
    storageClassName: gp3
  service:
    type: ClusterIP
prometheus:
  prometheusSpec:
    retention: 7d
    storageSpec:
      volumeClaimTemplate:
        spec:
          storageClassName: gp3
          accessModes: [ReadWriteOnce]
          resources:
            requests:
              storage: 5Gi
alertmanager:
  alertmanagerSpec:
    storage:
      volumeClaimTemplate:
        spec:
          storageClassName: gp3
          accessModes: [ReadWriteOnce]
          resources:
            requests:
              storage: 2Gi
EOF

cat >"$TEMP_DIR/envoy-gateway.yaml" <<'EOF'
deployment:
  envoyGateway:
    resources:
      requests:
        cpu: 100m
        memory: 128Mi
      limits:
        cpu: 200m
        memory: 256Mi
EOF

cat >"$TEMP_DIR/argocd.yaml" <<'EOF'
application:
  instanceLabelKey: argocd.argoproj.io/instance
server:
  extraArgs:
    - --insecure
  service:
    type: ClusterIP
EOF

install_release aws-load-balancer-controller kube-system \
  eks/aws-load-balancer-controller 3.7.0 \
  "$TEMP_DIR/aws-load-balancer-controller.yaml"
install_release cluster-autoscaler kube-system \
  autoscaler/cluster-autoscaler 9.35.0 \
  "$TEMP_DIR/cluster-autoscaler.yaml"
install_release kube-prometheus-stack monitoring \
  oci://ghcr.io/prometheus-community/charts/kube-prometheus-stack 92.14.0 \
  "$TEMP_DIR/kube-prometheus-stack.yaml"
install_release envoy-gateway envoy-gateway-system \
  oci://docker.io/envoyproxy/gateway-helm v1.9.2 \
  "$TEMP_DIR/envoy-gateway.yaml"
install_release argocd argocd \
  oci://ghcr.io/argoproj/argo-helm/argo-cd 10.3.0 \
  "$TEMP_DIR/argocd.yaml"
install_release loki monitoring \
  grafana-community/loki 21.2.3 \
  "$REPO_DIR/observability/logging/loki-values.yaml"
install_release alloy monitoring \
  grafana/alloy 1.16.0 \
  "$REPO_DIR/observability/logging/alloy-values.yaml"
