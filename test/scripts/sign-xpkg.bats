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

@test "skips signing when the index and every linux platform carry our signature" {
  stub cosign
  run "$ROOT/hack/sign-xpkg.sh" registry.example/org/repo:v1.0.1
  [ "$status" -eq 0 ]
  [ "$output" = "registry.example/org/repo@sha256:index signed" ]
  grep -qxF "docker buildx imagetools inspect registry.example/org/repo:v1.0.1 --format {{json .Manifest}}" "$CALLS"
  for digest in sha256:index sha256:amd64 sha256:arm64; do
    grep -qxF "cosign verify $identity registry.example/org/repo@$digest" "$CALLS"
  done
  ! grep -q 'sha256:attest\|^cosign sign' "$CALLS"
}

@test "signs the index digest recursively when our signature is missing" {
  stub cosign '[ "$1" != verify ]'
  run "$ROOT/hack/sign-xpkg.sh" registry.example/org/repo:v1.0.1
  [ "$status" -eq 0 ]
  grep -qxF "cosign sign --yes --recursive registry.example/org/repo@sha256:index" "$CALLS"
}

@test "fails without verifying or signing when the index has no linux platforms" {
  bats_require_minimum_version 1.5.0
  stub docker "echo '{\"digest\":\"sha256:index\",\"manifests\":[{\"digest\":\"sha256:attest\",\"platform\":{\"os\":\"unknown\",\"architecture\":\"unknown\"}}]}'"
  stub cosign
  run --separate-stderr "$ROOT/hack/sign-xpkg.sh" registry.example/org/repo:v1.0.1
  [ "$status" -eq 1 ]
  [ "$stderr" = "registry.example/org/repo:v1.0.1: no linux platform manifests" ]
  ! grep -q '^cosign ' "$CALLS"
}

@test "signs the index digest recursively when only a platform signature is missing" {
  stub cosign '[[ "$1 ${*: -1}" != "verify registry.example/org/repo@sha256:arm64" ]]'
  run "$ROOT/hack/sign-xpkg.sh" registry.example/org/repo:v1.0.1
  [ "$status" -eq 0 ]
  grep -qxF "cosign sign --yes --recursive registry.example/org/repo@sha256:index" "$CALLS"
}
