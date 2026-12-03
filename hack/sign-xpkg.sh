#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 The provider-upjet-posthog authors
#
# SPDX-License-Identifier: MPL-2.0

# usage: sign-xpkg.sh REGISTRY/ORG/REPO:TAG
set -euo pipefail

ref=$1
repo=${ref%:*}
issuer=https://token.actions.githubusercontent.com
identity='^https://github\.com/Cliftonz/provider-upjet-posthog/\.github/workflows/publish-provider-package\.yml@'

manifest=$(docker buildx imagetools inspect "$ref" --format '{{json .Manifest}}')
index=$(jq -r .digest <<< "$manifest")
platforms=$(jq -r '.manifests[] | select(.platform.os == "linux") | .digest' <<< "$manifest")
if [ -z "$platforms" ]; then
  echo "$ref: no linux platform manifests" >&2
  exit 1
fi

for digest in $index $platforms; do
  if ! cosign verify --certificate-identity-regexp "$identity" --certificate-oidc-issuer "$issuer" "$repo@$digest"; then
    cosign sign --yes --recursive "$repo@$index"
    exit 0
  fi
done
echo "$repo@$index signed"
