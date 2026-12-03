#!/usr/bin/env bats
# SPDX-FileCopyrightText: 2026 The provider-upjet-posthog authors
#
# SPDX-License-Identifier: MPL-2.0

load helpers

identity='--certificate-identity-regexp ^https://github\.com/Cliftonz/provider-upjet-posthog/\.github/workflows/publish-provider-package\.yml@ --certificate-oidc-issuer https://token.actions.githubusercontent.com'

setup() {
  setup_stubs
  stub docker "echo '{\"digest\":\"sha256:index\",\"manifests\":[{\"digest\":\"sha256:amd64\",\"platform\":{\"os\":\"linux\",\"architecture\":\"amd64\"}},{\"digest\":\"sha256:arm64\",\"platform\":{\"os\":\"linux\",\"architecture\":\"arm64\"}},{\"digest\":\"sha256:attest\",\"platform\":{\"os\":\"unknown\",\"architecture\":\"unknown\"}}]}'"
}

@test "verifies the signature, SBOM and provenance of the index and each linux platform" {
  stub cosign
  run "$ROOT/hack/verify-xpkg.sh" registry.example/org/repo:v1.0.1
  [ "$status" -eq 0 ]
  grep -qxF "docker buildx imagetools inspect registry.example/org/repo:v1.0.1 --format {{json .Manifest}}" "$CALLS"
  for digest in sha256:index sha256:amd64 sha256:arm64; do
    grep -qxF "cosign verify $identity registry.example/org/repo@$digest" "$CALLS"
    grep -qxF "cosign verify-attestation --type spdxjson $identity registry.example/org/repo@$digest" "$CALLS"
    grep -qxF "cosign verify-attestation --type slsaprovenance1 $identity registry.example/org/repo@$digest" "$CALLS"
  done
}

@test "ignores non-linux manifest entries" {
  stub cosign
  run "$ROOT/hack/verify-xpkg.sh" registry.example/org/repo:v1.0.1
  [ "$status" -eq 0 ]
  ! grep -q 'sha256:attest' "$CALLS"
  [ "$(grep -c '^cosign ' "$CALLS")" -eq 9 ]
}

@test "fails when a verification fails" {
  stub cosign '[[ "$*" == *slsaprovenance1*sha256:amd64 ]] && exit 1; true'
  run "$ROOT/hack/verify-xpkg.sh" registry.example/org/repo:v1.0.1
  [ "$status" -eq 1 ]
}

@test "fails without verifying when there are no linux platform manifests" {
  stub docker "echo '{\"digest\":\"sha256:index\",\"manifests\":[{\"digest\":\"sha256:attest\",\"platform\":{\"os\":\"unknown\",\"architecture\":\"unknown\"}}]}'"
  stub cosign
  run "$ROOT/hack/verify-xpkg.sh" registry.example/org/repo:v1.0.1
  [ "$status" -eq 1 ]
  [ "$output" = "registry.example/org/repo:v1.0.1: no linux platform manifests" ]
  ! grep -q '^cosign ' "$CALLS"
}
