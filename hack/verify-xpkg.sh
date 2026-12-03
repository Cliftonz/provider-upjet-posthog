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
digests=$(jq -r '.digest, (.manifests[] | select(.platform.os == "linux") | .digest)' <<< "$manifest")
for digest in $digests; do
  cosign verify "${identity[@]}" "$repo@$digest" > /dev/null
  cosign verify-attestation --type spdxjson "${identity[@]}" "$repo@$digest" > /dev/null
  cosign verify-attestation --type slsaprovenance1 "${identity[@]}" "$repo@$digest" > /dev/null
done
