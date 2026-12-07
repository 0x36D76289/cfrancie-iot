#!/usr/bin/env bash
# Provision a K3s server and deploy the three apps + Ingress from /vagrant/confs.
# Usage: server.sh <node-ip>
set -euo pipefail

NODE_IP="${1:?usage: server.sh <node-ip>}"
CONFS=/vagrant/confs
export KUBECONFIG=/etc/rancher/k3s/k3s.yaml

# K3s registers the node under the lowercased hostname (cfrancieS -> cfrancies).
NODE_NAME="$(hostname | tr '[:upper:]' '[:lower:]')"

log() { echo "[server] $*"; }

IFACE="$(ip -o -4 addr show | awk -v ip="$NODE_IP" '$4 ~ "^"ip"/" {print $2; exit}')"
if [ -z "$IFACE" ]; then
  log "no interface holds $NODE_IP" >&2
  exit 1
fi
log "private network: $NODE_IP on $IFACE"

if ! command -v curl >/dev/null 2>&1; then
  apt-get update -qq && apt-get install -y -qq curl
fi

log "installing K3s in server mode (Traefik ingress enabled)"
curl -sfL https://get.k3s.io | INSTALL_K3S_EXEC="server \
  --node-ip $NODE_IP \
  --advertise-address $NODE_IP \
  --tls-san $NODE_IP \
  --flannel-iface $IFACE \
  --write-kubeconfig-mode 644" sh -

log "waiting for node $NODE_NAME to be Ready"
until kubectl get node "$NODE_NAME" 2>/dev/null | grep -qw Ready; do
  sleep 2
done

# Traefik is installed by a Helm job shortly after the server starts.
log "waiting for Traefik"
until kubectl -n kube-system get deployment traefik >/dev/null 2>&1; do
  sleep 3
done
kubectl -n kube-system rollout status deployment/traefik --timeout=300s

log "deploying app1, app2, app3 and the Ingress"
kubectl apply -f "$CONFS"
for app in app1 app2 app3; do
  kubectl rollout status "deployment/$app" --timeout=300s
done

cat > /etc/profile.d/k3s.sh <<'EOF'
export KUBECONFIG=/etc/rancher/k3s/k3s.yaml
alias k=kubectl
EOF

log "done"
kubectl get all,ingress
