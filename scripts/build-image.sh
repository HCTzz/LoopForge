#!/usr/bin/env bash
# Build the platform image with the full image reference defined in Dockerfile.
set -euo pipefail
cd "$(dirname "$0")/.."

source scripts/docker-access.sh
source scripts/docker-image.sh

image="$(dockerfile_image)" \
  || docker_access_fail 'Dockerfile must define one valid ARG LOOPFORGE_IMAGE=<registry>/<path>:<tag>.'
select_docker_access || docker_access_fail 'Docker is not running, or this user cannot access it.'

# hehaifeng 2026-12-04: 显式传入从 Dockerfile 读取的镜像名，保证镜像标签与 OCI 标签一致。
docker_access build \
  --build-arg "LOOPFORGE_IMAGE=$image" \
  -t "$image" \
  "$@" \
  .

printf 'Built image: %s\n' "$image"
