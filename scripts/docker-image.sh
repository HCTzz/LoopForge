#!/usr/bin/env bash

# hehaifeng 2026-12-04: 从 Dockerfile 读取源码构建最终镜像名，作为本地构建的唯一名称来源。
dockerfile_image() {
  local root="${1:-.}" image
  image="$(sed -n 's/^ARG LOOPFORGE_IMAGE=//p' "$root/Dockerfile" | head -n 1)"
  [[ -n "$image" && "$image" != *[[:space:]]* ]] || return 1
  printf '%s' "$image"
}
