#!/bin/bash

set -eo pipefail

CLUSTER="cfrancie-iot"
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
APP_FILE="$SCRIPT_DIR/../confs/argocd-app.yaml"

if ! k3d cluster get "$CLUSTER" >/dev/null 2>&1; then
  k3d cluster create "$CLUSTER" -p "8888:8888@loadbalancer" --wait
fi
kubectl config use-context "k3d-$CLUSTER"

kubectl create namespace argocd --dry-run=client -o yaml | kubectl apply -f -
kubectl create namespace dev --dry-run=client -o yaml | kubectl apply -f -

kubectl apply --server-side -n argocd -f https://raw.githubusercontent.com/argoproj/argo-cd/stable/manifests/install.yaml
kubectl wait --for=condition=Established crd/applications.argoproj.io --timeout=120s
kubectl -n argocd rollout status deployment/argocd-server --timeout=600s
kubectl -n argocd rollout status deployment/argocd-repo-server --timeout=600s
kubectl -n argocd rollout status statefulset/argocd-application-controller --timeout=600s

kubectl apply -f "$APP_FILE"

for i in $(seq 1 100); do
  if kubectl -n dev get deployment wil-playground >/dev/null 2>&1; then
    break
  fi
  sleep 3
done
if ! kubectl -n dev get deployment wil-playground >/dev/null 2>&1; then
  echo "Argo CD n'a pas déployé l'application après 5 minutes. Statut :" >&2
  kubectl -n argocd get application wil-playground -o jsonpath='{range .status.conditions[*]}{.type}: {.message}{"\n"}{end}' >&2
  exit 1
fi
kubectl -n dev rollout status deployment/wil-playground --timeout=300s

PASSWORD=$(kubectl -n argocd get secret argocd-initial-admin-secret -o jsonpath='{.data.password}' | base64 -d)
echo "Installation terminée"
echo "Application : curl http://localhost:8888/"
echo "Argo CD : lance kubectl port-forward svc/argocd-server -n argocd 8080:443"
echo "Interface : https://localhost:8080 (login: admin)"
echo "Mot de passe initial : $PASSWORD"
