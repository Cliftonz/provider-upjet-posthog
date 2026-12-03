#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 The provider-upjet-posthog authors
#
# SPDX-License-Identifier: MPL-2.0

# usage: sbom-xpkg.sh REGISTRY/ORG/REPO:TAG
set -euo pipefail

ref=$1
repo=${ref%:*}
issuer=https://token.actions.githubusercontent.com
identity='^https://github\.com/Cliftonz/provider-upjet-posthog/\.github/workflows/publish-provider-package\.yml@'
tmp=$(mktemp -d)

attested() {
  cosign verify-attestation --type spdxjson --certificate-identity-regexp "$identity" --certificate-oidc-issuer "$issuer" "$1" > /dev/null
}

sbom() {
  syft scan "registry:$repo@$1" -o "spdx-json=$tmp/$1.json"
}

attest() {
  cosign attest --yes --type spdxjson --predicate "$1" "$2"
}

manifest=$(docker buildx imagetools inspect "$ref" --format '{{json .Manifest}}')
index=$(jq -r .digest <<< "$manifest")
list=$(jq -r '.manifests[] | select(.platform.os == "linux") | "\(.digest) \(.platform.architecture)"' <<< "$manifest")
if [ -z "$list" ]; then
  echo "$ref: no linux platform manifests" >&2
  exit 1
fi
mapfile -t platforms <<< "$list"

for p in "${platforms[@]}"; do
  d=${p% *}
  attested "$repo@$d" && continue
  sbom "$d"
  attest "$tmp/$d.json" "$repo@$d"
done

attested "$repo@$index" && exit 0
sboms=()
for p in "${platforms[@]}"; do
  d=${p% *}
  arch=${p#* }
  [ -f "$tmp/$d.json" ] || sbom "$d"
  jq --arg arch "$arch" '
    def id: if . == "SPDXRef-DOCUMENT" then . else sub("^SPDXRef-"; "SPDXRef-\($arch)-") end;
    .packages = [.packages // [] | .[] | .SPDXID |= id]
    | .files = [.files // [] | .[] | .SPDXID |= id]
    | .relationships = [.relationships // [] | .[] | .spdxElementId |= id | .relatedSpdxElement |= id]
    | .documentDescribes = [.documentDescribes // [] | .[] | id]
  ' "$tmp/$d.json" > "$tmp/$arch.json"
  sboms+=("$tmp/$arch.json")
done
jq -s --arg name "$ref" --arg ns "https://$ref@$index" '
  .[0] + {
    name: $name,
    documentNamespace: $ns,
    documentDescribes: [.[].documentDescribes[]],
    packages: [.[].packages[]],
    files: [.[].files[]],
    relationships: [.[].relationships[]]
  }' "${sboms[@]}" > "$tmp/index.json"
attest "$tmp/index.json" "$repo@$index"
