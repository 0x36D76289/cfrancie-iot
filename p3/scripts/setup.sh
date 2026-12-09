#!/usr/bin/env bash
# Create the K3d cluster, install Argo CD and register the app that Argo CD
# deploys into the "dev" namespace from the public GitHub repository.
# Usage: ./setup.sh            (as a user in the docker group)
#        REPO_URL=https://github.com/<user>/<repo>.git ./setup.sh
set -euo pipefail

CLUSTER="cfrancie-iot"
DEFAULT_REPO_URL="https://github.com/0x36D76289/cfrancie-iot.git" # as in confs/argocd-app.yaml
REPO_URL="${REPO_URL:-$DEFAULT_REPO_URL}"
CONFS="$(cd "$(dirname "$0")/../confs" && pwd)"
ARGOCD_MANIFEST="https://raw.githubusercontent.com/argoproj/argo-cd/stable/manifests/install.yaml"

log() { echo "[setup] $*"; }

# --- cluster ----------------------------------------------------------------
if k3d cluster get "$CLUSTER" >/dev/null 2>&1; then
  log "cluster $CLUSTER already exists"
else
  log "creating k3d cluster $CLUSTER (host port 8888 -> app)"
  k3d cluster create "$CLUSTER" -p "8888:8888@loadbalancer" --wait
fi
kubectl config use-context "k3d-$CLUSTER" >/dev/null
kubectl get nodes

# --- namespaces -------------------------------------------------------------
for ns in argocd dev; do
  kubectl create namespace "$ns" --dry-run=client -o yaml | kubectl apply -f -
done

# --- Argo CD ----------------------------------------------------------------
log "installing Argo CD"
# Server-side apply: the Argo CD CRDs are too large for client-side apply.
kubectl apply -n argocd --server-side --force-conflicts -f "$ARGOCD_MANIFEST"
kubectl wait --for=condition=Established crd/applications.argoproj.io --timeout=120s
log "waiting for Argo CD to be ready (a few minutes on first pull)"
kubectl -n argocd rollout status deployment/argocd-server --timeout=600s
kubectl -n argocd rollout status deployment/argocd-repo-server --timeout=600s
kubectl -n argocd rollout status statefulset/argocd-application-controller --timeout=600s

# --- Application ------------------------------------------------------------
log "registering the app: $REPO_URL (path p3/confs/dev) -> namespace dev"
sed "s|$DEFAULT_REPO_URL|$REPO_URL|" "$CONFS/argocd-app.yaml" | kubectl apply -f -

log "waiting for Argo CD to sync the dev namespace"
for _ in $(seq 1 100); do
  kubectl -n dev get deployment wil-playground >/dev/null 2>&1 && break
  sleep 3
done
if ! kubectl -n dev get deployment wil-playground >/dev/null 2>&1; then
  log "Argo CD did not deploy the app after 5 minutes. Application status:" >&2
  kubectl -n argocd get application wil-playground \
    -o jsonpath='{range .status.conditions[*]}{.type}: {.message}{"\n"}{end}' >&2
  exit 1
fi
kubectl -n dev rollout status deployment/wil-playground --timeout=300s

PASSWORD="$(kubectl -n argocd get secret argocd-initial-admin-secret -o jsonpath='{.data.password}' | base64 -d)"
cat <<EOF

[setup] done
  App:        curl http://localhost:8888/
  Argo CD UI: kubectl port-forward svc/argocd-server -n argocd 8080:443
              then open https://localhost:8080  (user: admin, password: $PASSWORD)
EOF
