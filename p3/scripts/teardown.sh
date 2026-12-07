#!/usr/bin/env bash
# Delete the Part 3 cluster (Docker, kubectl and k3d stay installed).
set -euo pipefail

CLUSTER="cfrancie-iot"
k3d cluster delete "$CLUSTER"
