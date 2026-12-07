#!/usr/bin/env bash
# Install everything Part 3 needs on a Debian/Ubuntu machine:
# Docker Engine, kubectl, k3d and the argocd CLI. Safe to run more than once.
# Usage: sudo ./install.sh
set -euo pipefail

if [ "$(id -u)" -ne 0 ]; then
  echo "run me with sudo: sudo $0" >&2
  exit 1
fi

TARGET_USER="${SUDO_USER:-$(logname 2>/dev/null || echo root)}"
ARCH="$(dpkg --print-architecture)" # amd64 / arm64

log() { echo "[install] $*"; }

log "base packages"
apt-get update -qq
apt-get install -y -qq ca-certificates curl gnupg git

# --- Docker Engine (official repository) -----------------------------------
if ! command -v docker >/dev/null 2>&1; then
  log "Docker Engine"
  . /etc/os-release
  install -m 0755 -d /etc/apt/keyrings
  curl -fsSL "https://download.docker.com/linux/$ID/gpg" -o /etc/apt/keyrings/docker.asc
  chmod a+r /etc/apt/keyrings/docker.asc
  echo "deb [arch=$ARCH signed-by=/etc/apt/keyrings/docker.asc] https://download.docker.com/linux/$ID $VERSION_CODENAME stable" \
    > /etc/apt/sources.list.d/docker.list
  apt-get update -qq
  apt-get install -y -qq docker-ce docker-ce-cli containerd.io docker-buildx-plugin
  systemctl enable --now docker
else
  log "Docker already installed: $(docker --version)"
fi
if [ "$TARGET_USER" != "root" ] && ! id -nG "$TARGET_USER" | grep -qw docker; then
  usermod -aG docker "$TARGET_USER"
  log "added $TARGET_USER to the docker group (log out/in, or run: newgrp docker)"
fi

# --- kubectl (latest stable) ------------------------------------------------
if ! command -v kubectl >/dev/null 2>&1; then
  log "kubectl"
  KUBECTL_VERSION="$(curl -fsSL https://dl.k8s.io/release/stable.txt)"
  curl -fsSLo /tmp/kubectl "https://dl.k8s.io/release/$KUBECTL_VERSION/bin/linux/$ARCH/kubectl"
  install -m 0755 /tmp/kubectl /usr/local/bin/kubectl
  rm -f /tmp/kubectl
else
  log "kubectl already installed"
fi

# --- k3d --------------------------------------------------------------------
if ! command -v k3d >/dev/null 2>&1; then
  log "k3d"
  curl -fsSL https://raw.githubusercontent.com/k3d-io/k3d/main/install.sh | bash
else
  log "k3d already installed: $(k3d version | head -n1)"
fi

# --- argocd CLI (optional, handy during the defense) ------------------------
if ! command -v argocd >/dev/null 2>&1; then
  log "argocd CLI"
  curl -fsSLo /tmp/argocd "https://github.com/argoproj/argo-cd/releases/latest/download/argocd-linux-$ARCH"
  install -m 0755 /tmp/argocd /usr/local/bin/argocd
  rm -f /tmp/argocd
else
  log "argocd CLI already installed"
fi

log "done"
docker --version
kubectl version --client
k3d version
argocd version --client --short 2>/dev/null || true
