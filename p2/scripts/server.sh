#!/bin/bash

set -eo pipefail

NODE_IP="$1"
CONFS="/vagrant/confs"

IFACE=$(ip -o -4 addr show | awk -v ip="$NODE_IP" '$4 ~ "^" ip "/" {print $2; exit}')
if [ -z "$IFACE" ]; then
  echo "Interface réseau introuvable pour $NODE_IP" >&2
  exit 1
fi

apt-get update -qq
apt-get install -y -qq curl

curl -sfL https://get.k3s.io | INSTALL_K3S_EXEC="server --node-ip $NODE_IP --advertise-address $NODE_IP --tls-san $NODE_IP --flannel-iface $IFACE --write-kubeconfig-mode 644" sh -
export KUBECONFIG=/etc/rancher/k3s/k3s.yaml

until kubectl get nodes >/dev/null 2>&1; do
  sleep 2
done

# K3s installe Traefik via un job Helm quelques secondes après le démarrage.
until kubectl -n kube-system get deployment traefik >/dev/null 2>&1; do
  sleep 3
done
kubectl -n kube-system rollout status deployment/traefik --timeout=300s

kubectl apply -f "$CONFS/"
kubectl rollout status deployment/app1 --timeout=300s
kubectl rollout status deployment/app2 --timeout=300s
kubectl rollout status deployment/app3 --timeout=300s

echo "Applications et Ingress prêts :"
kubectl get pods,svc,ingress
