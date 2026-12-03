#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 The provider-upjet-posthog authors
#
# SPDX-License-Identifier: MPL-2.0

# usage: verify-xpkg.sh REGISTRY/ORG/REPO:TAG
set -euo pipefail

ref=$1
repo=${ref%:*}
identity=(
  --certificate-identity-regexp '^https://github\.com/Cliftonz/provider-upjet-posthog/\.github/workflows/publish-provider-package\.yml@'
  --certificate-oidc-issuer https://token.actions.githubusercontent.com
)

manifest=$(docker buildx imagetools inspect "$ref" --format '{{json .Manifest}}')
platforms=$(jq -r '.manifests[] | select(.platform.os == "linux") | .digest' <<< "$manifest")
if [ -z "$platforms" ]; then
  echo "$ref: no linux platform manifests" >&2
  exit 1
fi
for digest in $(jq -r .digest <<< "$manifest") $platforms; do
  cosign verify "${identity[@]}" "$repo@$digest" > /dev/null
  cosign verify-attestation --type spdxjson "${identity[@]}" "$repo@$digest" > /dev/null
  cosign verify-attestation --type slsaprovenance1 "${identity[@]}" "$repo@$digest" > /dev/null
done
