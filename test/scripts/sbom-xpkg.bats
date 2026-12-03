#!/usr/bin/env bats
# SPDX-FileCopyrightText: 2026 The provider-upjet-posthog authors
#
# SPDX-License-Identifier: MPL-2.0

load helpers

repo=registry.example/org/repo
verify="cosign verify-attestation --type spdxjson --certificate-identity-regexp ^https://github\.com/Cliftonz/provider-upjet-posthog/\.github/workflows/publish-provider-package\.yml@ --certificate-oidc-issuer https://token.actions.githubusercontent.com"

setup() {
  setup_stubs
  stub docker "cat <<'EOF'
{
  \"digest\": \"sha256:iii\",
  \"manifests\": [
    {\"digest\": \"sha256:aaa\", \"platform\": {\"architecture\": \"amd64\", \"os\": \"linux\"}},
    {\"digest\": \"sha256:bbb\", \"platform\": {\"architecture\": \"arm64\", \"os\": \"linux\"}},
    {\"digest\": \"sha256:eee\", \"annotations\": {\"io.crossplane.xpkg\": \"xpkg-extensions\"}},
    {\"digest\": \"sha256:uuu\", \"platform\": {\"architecture\": \"unknown\", \"os\": \"unknown\"}}
  ]
}
EOF"
  syft_body='d=${2##*:}
printf '"'"'{"spdxVersion":"SPDX-2.3","SPDXID":"SPDXRef-DOCUMENT","name":"%s","documentNamespace":"https://example/%s","creationInfo":{"created":"2026-01-01T00:00:00Z","creators":["Tool: syft"]},"packages":[{"SPDXID":"SPDXRef-%s","name":"pkg-%s"}],"files":[{"SPDXID":"SPDXRef-File-%s","fileName":"/%s"}],"relationships":[{"spdxElementId":"SPDXRef-DOCUMENT","relationshipType":"DESCRIBES","relatedSpdxElement":"SPDXRef-%s"}]}'"'"' "$d" "$d" "$d" "$d" "$d" "$d" "$d" > "${4#spdx-json=}"'
  stub syft "$syft_body"
}

stub_cosign_missing() {
  stub cosign "[[ \"\$1 \${*: -1}\" =~ ^verify-attestation\ ($1)$ ]] && exit 1
[ \"\$1\" != attest ] || cp \"\$6\" '$BATS_TEST_TMPDIR'/predicate-\${7##*:}"
}

@test "skips every attestation already present" {
  stub cosign
  run "$ROOT/hack/sbom-xpkg.sh" "$repo:v1.0.1"
  [ "$status" -eq 0 ]
  grep -qxF "$verify $repo@sha256:aaa" "$CALLS"
  grep -qxF "$verify $repo@sha256:bbb" "$CALLS"
  grep -qxF "$verify $repo@sha256:iii" "$CALLS"
  ! grep -q '^syft \|^cosign attest ' "$CALLS"
}

@test "attests missing platform SBOMs and a merged index SBOM" {
  stub_cosign_missing ".*"
  run "$ROOT/hack/sbom-xpkg.sh" "$repo:v1.0.1"
  [ "$status" -eq 0 ]
  for d in aaa bbb; do
    grep -q "^syft scan registry:$repo@sha256:$d -o spdx-json=[^ ]*$" "$CALLS"
    grep -q "^cosign attest --yes --type spdxjson --predicate [^ ]* $repo@sha256:$d$" "$CALLS"
  done
  grep -q "^cosign attest --yes --type spdxjson --predicate [^ ]* $repo@sha256:iii$" "$CALLS"
  [ "$(jq -c '[.packages[].name]' "$BATS_TEST_TMPDIR/predicate-iii")" = '["pkg-aaa","pkg-bbb"]' ]
  [ "$(jq -c '[.files[].fileName]' "$BATS_TEST_TMPDIR/predicate-iii")" = '["/aaa","/bbb"]' ]
  [ "$(jq '.relationships | length' "$BATS_TEST_TMPDIR/predicate-iii")" -eq 2 ]
  [ "$(jq -r '.name' "$BATS_TEST_TMPDIR/predicate-iii")" = "$repo:v1.0.1" ]
  [ "$(jq -r '.documentNamespace' "$BATS_TEST_TMPDIR/predicate-iii")" = "https://$repo:v1.0.1@sha256:iii" ]
  [ "$(jq -r '.creationInfo.created' "$BATS_TEST_TMPDIR/predicate-iii")" = 2026-01-01T00:00:00Z ]
}

@test "regenerates platform SBOMs for the index when only the index attestation is missing" {
  stub_cosign_missing "$repo@sha256:iii"
  run "$ROOT/hack/sbom-xpkg.sh" "$repo:v1.0.1"
  [ "$status" -eq 0 ]
  grep -q "^syft scan registry:$repo@sha256:aaa " "$CALLS"
  grep -q "^syft scan registry:$repo@sha256:bbb " "$CALLS"
  [ "$(grep -c '^cosign attest ' "$CALLS")" -eq 1 ]
  [ "$(jq -c '[.packages[].name]' "$BATS_TEST_TMPDIR/predicate-iii")" = '["pkg-aaa","pkg-bbb"]' ]
}

@test "ignores non-linux manifest entries" {
  stub_cosign_missing ".*"
  run "$ROOT/hack/sbom-xpkg.sh" "$repo:v1.0.1"
  [ "$status" -eq 0 ]
  ! grep -q 'sha256:eee\|sha256:uuu' "$CALLS"
}

@test "fails without attesting when the platform list cannot be read" {
  stub docker "echo '{\"digest\":\"sha256:iii\",\"manifests\":null}'"
  stub_cosign_missing ".*"
  run "$ROOT/hack/sbom-xpkg.sh" "$repo:v1.0.1"
  [ "$status" -ne 0 ]
  ! grep -q '^cosign attest ' "$CALLS"
}

@test "refuses an index with no linux platforms" {
  stub docker "echo '{\"digest\":\"sha256:iii\",\"manifests\":[{\"digest\":\"sha256:uuu\",\"platform\":{\"architecture\":\"unknown\",\"os\":\"unknown\"}}]}'"
  stub cosign
  run "$ROOT/hack/sbom-xpkg.sh" "$repo:v1.0.1"
  [ "$status" -eq 1 ]
  [ "$output" = "$repo:v1.0.1: no linux platform manifests" ]
  ! grep -q '^cosign \|^syft ' "$CALLS"
}

@test "prefixes each platform's SPDX IDs with its architecture in the merged SBOM" {
  stub syft 'd=${2##*:}
cat > "${4#spdx-json=}" <<JSON
{"spdxVersion":"SPDX-2.3","SPDXID":"SPDXRef-DOCUMENT","name":"$d","documentNamespace":"https://example/$d","creationInfo":{"created":"2026-01-01T00:00:00Z","creators":["Tool: syft"]},
 "documentDescribes":["SPDXRef-Package-x"],
 "packages":[{"SPDXID":"SPDXRef-Package-x","name":"pkg-$d"}],
 "files":[{"SPDXID":"SPDXRef-File-y","fileName":"/$d"}],
 "relationships":[{"spdxElementId":"SPDXRef-DOCUMENT","relationshipType":"DESCRIBES","relatedSpdxElement":"SPDXRef-Package-x"},{"spdxElementId":"SPDXRef-Package-x","relationshipType":"CONTAINS","relatedSpdxElement":"SPDXRef-File-y"}]}
JSON'
  stub_cosign_missing ".*"
  run "$ROOT/hack/sbom-xpkg.sh" "$repo:v1.0.1"
  [ "$status" -eq 0 ]
  p=$BATS_TEST_TMPDIR/predicate-iii
  [ "$(jq -r .SPDXID "$p")" = SPDXRef-DOCUMENT ]
  [ "$(jq -c '[.packages[] | [.SPDXID, .name]]' "$p")" = '[["SPDXRef-amd64-Package-x","pkg-aaa"],["SPDXRef-arm64-Package-x","pkg-bbb"]]' ]
  [ "$(jq -c '[.files[] | [.SPDXID, .fileName]]' "$p")" = '[["SPDXRef-amd64-File-y","/aaa"],["SPDXRef-arm64-File-y","/bbb"]]' ]
  [ "$(jq -c '[.relationships[] | [.spdxElementId, .relatedSpdxElement]]' "$p")" = '[["SPDXRef-DOCUMENT","SPDXRef-amd64-Package-x"],["SPDXRef-amd64-Package-x","SPDXRef-amd64-File-y"],["SPDXRef-DOCUMENT","SPDXRef-arm64-Package-x"],["SPDXRef-arm64-Package-x","SPDXRef-arm64-File-y"]]' ]
  [ "$(jq -c .documentDescribes "$p")" = '["SPDXRef-amd64-Package-x","SPDXRef-arm64-Package-x"]' ]
  [ "$(jq '[.packages[].SPDXID, .files[].SPDXID] | length == (unique | length)' "$p")" = true ]
}

@test "merges a platform SBOM that has no files" {
  stub syft "$syft_body"'
f=${4#spdx-json=}
[ "$d" != bbb ] || { jq "del(.files)" "$f" > "$f.tmp" && mv "$f.tmp" "$f"; }'
  stub_cosign_missing ".*"
  run "$ROOT/hack/sbom-xpkg.sh" "$repo:v1.0.1"
  [ "$status" -eq 0 ]
  [ "$(jq -c '[.files[].fileName]' "$BATS_TEST_TMPDIR/predicate-iii")" = '["/aaa"]' ]
  [ "$(jq -c '[.packages[].name]' "$BATS_TEST_TMPDIR/predicate-iii")" = '["pkg-aaa","pkg-bbb"]' ]
}
