#!/bin/bash

set -eo pipefail

NODE_IP="$1"
SHARED="/vagrant/confs"

IFACE=$(ip -o -4 addr show | awk -v ip="$NODE_IP" '$4 ~ "^" ip "/" {print $2; exit}')
if [ -z "$IFACE" ]; then
  echo "Interface réseau introuvable pour $NODE_IP" >&2
  exit 1
fi

apt-get update -qq
apt-get install -y -qq curl
mkdir -p "$SHARED"
rm -f "$SHARED/node-token" "$SHARED/kubeconfig"

curl -sfL https://get.k3s.io | INSTALL_K3S_EXEC="server --node-ip $NODE_IP --advertise-address $NODE_IP --tls-san $NODE_IP --flannel-iface $IFACE --write-kubeconfig-mode 644" sh -

until kubectl get nodes >/dev/null 2>&1; do
  sleep 2
done

# Kubeconfig pointant vers l'IP du serveur : le worker s'en sert pour kubectl.
sed "s/127.0.0.1/$NODE_IP/" /etc/rancher/k3s/k3s.yaml > "$SHARED/kubeconfig"
cp /var/lib/rancher/k3s/server/node-token "$SHARED/node-token"

echo "K3s server prêt :"
kubectl get nodes -o wide
