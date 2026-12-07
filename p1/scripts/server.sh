#!/usr/bin/env bash
# Provision the K3s server (controller) node.
# Usage: server.sh <node-ip>
set -euo pipefail

NODE_IP="${1:?usage: server.sh <node-ip>}"
SHARED=/vagrant/confs

# K3s registers the node under the lowercased hostname (cfrancieS -> cfrancies).
NODE_NAME="$(hostname | tr '[:upper:]' '[:lower:]')"

log() { echo "[server] $*"; }

# Interface carrying the private-network IP (eth1, enp0s8... depending on the box).
IFACE="$(ip -o -4 addr show | awk -v ip="$NODE_IP" '$4 ~ "^"ip"/" {print $2; exit}')"
if [ -z "$IFACE" ]; then
  log "no interface holds $NODE_IP" >&2
  exit 1
fi
log "private network: $NODE_IP on $IFACE"

if ! command -v curl >/dev/null 2>&1; then
  apt-get update -qq && apt-get install -y -qq curl
fi

# Never hand a stale token from a previous run to the worker.
mkdir -p "$SHARED"
rm -f "$SHARED/node-token" "$SHARED/kubeconfig"

log "installing K3s in server mode"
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

# Share the join token and an admin kubeconfig (reachable from the other VM).
cp /var/lib/rancher/k3s/server/node-token "$SHARED/node-token"
sed "s/127.0.0.1/$NODE_IP/" /etc/rancher/k3s/k3s.yaml > "$SHARED/kubeconfig"

cat > /etc/profile.d/k3s.sh <<'EOF'
export KUBECONFIG=/etc/rancher/k3s/k3s.yaml
alias k=kubectl
EOF

log "done"
kubectl get nodes -o wide
