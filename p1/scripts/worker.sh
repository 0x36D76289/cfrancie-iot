#!/bin/bash

set -eo pipefail

NODE_IP="$1"
SERVER_IP="$2"
SHARED="/vagrant/confs"
TOKEN_FILE="$SHARED/node-token"

IFACE=$(ip -o -4 addr show | awk -v ip="$NODE_IP" '$4 ~ "^" ip "/" {print $2; exit}')
if [ -z "$IFACE" ]; then
  echo "Interface réseau introuvable pour $NODE_IP" >&2
  exit 1
fi

apt-get update -qq
apt-get install -y -qq curl

for i in $(seq 1 150); do
  if [ -s "$TOKEN_FILE" ]; then
    break
  fi
  sleep 2
done
if [ ! -s "$TOKEN_FILE" ]; then
  echo "Pas de token après 5 minutes : le serveur est-il démarré ?" >&2
  exit 1
fi

curl -sfL https://get.k3s.io | K3S_URL="https://$SERVER_IP:6443" K3S_TOKEN="$(cat "$TOKEN_FILE")" INSTALL_K3S_EXEC="agent --node-ip $NODE_IP --flannel-iface $IFACE" sh -

# kubectl est fourni par K3s : on lui donne le kubeconfig du serveur.
install -d -m 755 /etc/rancher/k3s
install -m 644 "$SHARED/kubeconfig" /etc/rancher/k3s/k3s.yaml
echo "export KUBECONFIG=/etc/rancher/k3s/k3s.yaml" > /etc/profile.d/k3s.sh

echo "K3s agent connecté à $SERVER_IP :"
KUBECONFIG=/etc/rancher/k3s/k3s.yaml kubectl get nodes -o wide
