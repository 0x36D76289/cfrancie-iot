#!/usr/bin/env bash
# Provision the K3s agent (worker) node and join it to the server.
# Usage: worker.sh <node-ip> <server-ip>
set -euo pipefail

NODE_IP="${1:?usage: worker.sh <node-ip> <server-ip>}"
SERVER_IP="${2:?usage: worker.sh <node-ip> <server-ip>}"
SHARED=/vagrant/confs
TOKEN_FILE="$SHARED/node-token"

# K3s registers the node under the lowercased hostname (cfrancieS -> cfrancies).
NODE_NAME="$(hostname | tr '[:upper:]' '[:lower:]')"

log() { echo "[worker] $*"; }

IFACE="$(ip -o -4 addr show | awk -v ip="$NODE_IP" '$4 ~ "^"ip"/" {print $2; exit}')"
if [ -z "$IFACE" ]; then
  log "no interface holds $NODE_IP" >&2
  exit 1
fi
log "private network: $NODE_IP on $IFACE"

if ! command -v curl >/dev/null 2>&1; then
  apt-get update -qq && apt-get install -y -qq curl
fi

log "waiting for the server join token in $TOKEN_FILE"
for _ in $(seq 1 150); do
  [ -s "$TOKEN_FILE" ] && break
  sleep 2
done
if [ ! -s "$TOKEN_FILE" ]; then
  log "no token after 5 minutes: is the server up?" >&2
  exit 1
fi

log "installing K3s in agent mode"
curl -sfL https://get.k3s.io | \
  K3S_URL="https://$SERVER_IP:6443" \
  K3S_TOKEN="$(cat "$TOKEN_FILE")" \
  INSTALL_K3S_EXEC="agent --node-ip $NODE_IP --flannel-iface $IFACE" sh -

# kubectl is shipped by K3s; point it at the server's API.
install -d -m 755 /etc/rancher/k3s
install -m 644 "$SHARED/kubeconfig" /etc/rancher/k3s/k3s.yaml

cat > /etc/profile.d/k3s.sh <<'EOF'
export KUBECONFIG=/etc/rancher/k3s/k3s.yaml
alias k=kubectl
EOF

log "waiting for node $NODE_NAME to be Ready"
export KUBECONFIG=/etc/rancher/k3s/k3s.yaml
until kubectl get node "$NODE_NAME" 2>/dev/null | grep -qw Ready; do
  sleep 2
done

log "done"
kubectl get nodes -o wide
