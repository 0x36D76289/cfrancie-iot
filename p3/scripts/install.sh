#!/bin/bash
set -eo pipefail

if [ "$EUID" -ne 0 ]; then
  echo "Lance ce script avec sudo : sudo ./scripts/install.sh" >&2
  exit 1
fi

apt-get update -qq
apt-get install -y docker.io curl git
systemctl enable --now docker

ARCH=$(dpkg --print-architecture)
VERSION=$(curl -fsSL https://dl.k8s.io/release/stable.txt)
curl -fsSLo /usr/local/bin/kubectl "https://dl.k8s.io/release/$VERSION/bin/linux/$ARCH/kubectl"
chmod +x /usr/local/bin/kubectl

curl -fsSL https://raw.githubusercontent.com/k3d-io/k3d/main/install.sh | bash

if [ -n "$SUDO_USER" ]; then
  usermod -aG docker "$SUDO_USER"
fi

echo "Installation terminée. Ouvre une nouvelle session ou exécute : newgrp docker"
