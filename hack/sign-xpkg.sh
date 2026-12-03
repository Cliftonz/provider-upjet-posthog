#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 The provider-upjet-posthog authors
#
# SPDX-License-Identifier: MPL-2.0

# usage: sign-xpkg.sh REGISTRY/ORG/REPO:TAG
set -euo pipefail

ref=$1
issuer=https://token.actions.githubusercontent.com
identity='^https://github\.com/Cliftonz/provider-upjet-posthog/\.github/workflows/publish-provider-package\.yml@'
digest=$(docker buildx imagetools inspect "$ref" --format '{{json .Manifest}}' | jq -r .digest)
pinned=${ref%:*}@${digest}

if cosign verify --certificate-identity-regexp "$identity" --certificate-oidc-issuer "$issuer" "$pinned"; then
  echo "$pinned signed"
  exit 0
fi
cosign sign --yes --recursive "$pinned"
