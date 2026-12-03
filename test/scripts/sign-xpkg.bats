#!/usr/bin/env bats
# SPDX-FileCopyrightText: 2026 The provider-upjet-posthog authors
#
# SPDX-License-Identifier: MPL-2.0

load helpers

identity='--certificate-identity-regexp ^https://github\.com/Cliftonz/provider-upjet-posthog/\.github/workflows/publish-provider-package\.yml@ --certificate-oidc-issuer https://token.actions.githubusercontent.com'

setup() {
  setup_stubs
  stub docker "echo '{\"digest\":\"sha256:abc\"}'"
}

@test "skips signing when our signature exists" {
  stub cosign
  run "$ROOT/hack/sign-xpkg.sh" registry.example/org/repo:v1.0.1
  [ "$status" -eq 0 ]
  [ "$output" = "registry.example/org/repo@sha256:abc signed" ]
  grep -qxF "cosign verify $identity registry.example/org/repo@sha256:abc" "$CALLS"
  ! grep -q '^cosign sign' "$CALLS"
}

@test "signs the index digest recursively when our signature is missing" {
  stub cosign '[ "$1" != verify ]'
  run "$ROOT/hack/sign-xpkg.sh" registry.example/org/repo:v1.0.1
  [ "$status" -eq 0 ]
  grep -qxF "docker buildx imagetools inspect registry.example/org/repo:v1.0.1 --format {{json .Manifest}}" "$CALLS"
  grep -qxF "cosign sign --yes --recursive registry.example/org/repo@sha256:abc" "$CALLS"
}
