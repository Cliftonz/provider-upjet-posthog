#!/usr/bin/env bats
# SPDX-FileCopyrightText: 2026 The provider-upjet-posthog authors
#
# SPDX-License-Identifier: MPL-2.0

load helpers
bats_require_minimum_version 1.5.0

setup() {
  setup_stubs
  export GITHUB_SERVER_URL=https://github.com
  export GITHUB_REPOSITORY=Cliftonz/provider-upjet-posthog
  export GITHUB_WORKFLOW_REF=Cliftonz/provider-upjet-posthog/.github/workflows/caller.yml@refs/heads/other
  export ACTIONS_ID_TOKEN_REQUEST_TOKEN=request-token
  export ACTIONS_ID_TOKEN_REQUEST_URL='https://token.example/?api-version=2.0'
  payload=$(printf '{"job_workflow_ref":"Cliftonz/provider-upjet-posthog/.github/workflows/publish-provider-package.yml@refs/heads/main","x":"??>"}' | base64 -w0 | tr '+/' '-_' | tr -d =)
  stub curl "echo '{\"value\":\"header.$payload.signature\"}'"
  export GITHUB_REF=refs/tags/v1.0.1
  export GITHUB_SHA=abc123
  export GITHUB_EVENT_NAME=push
  export GITHUB_REPOSITORY_ID=111
  export GITHUB_REPOSITORY_OWNER_ID=222
  export RUNNER_ENVIRONMENT=github-hosted
  export GITHUB_RUN_ID=333
  export GITHUB_RUN_ATTEMPT=2
  stub docker "echo '{\"digest\":\"sha256:index\",\"manifests\":[{\"digest\":\"sha256:amd\",\"platform\":{\"os\":\"linux\",\"architecture\":\"amd64\"}},{\"digest\":\"sha256:arm\",\"platform\":{\"os\":\"linux\",\"architecture\":\"arm64\"}},{\"digest\":\"sha256:att\",\"platform\":{\"os\":\"unknown\",\"architecture\":\"unknown\"}}]}'"
}

@test "skips digests that already carry provenance" {
  stub cosign
  run "$ROOT/hack/provenance-xpkg.sh" registry.example/org/repo:v1.0.1
  [ "$status" -eq 0 ]
  [ "$(grep -c '^cosign verify-attestation ' "$CALLS")" -eq 3 ]
  ! grep -q '^cosign attest ' "$CALLS"
}

@test "fails without attesting when the platform manifests cannot be read" {
  stub docker "echo '{\"digest\":\"sha256:index\",\"manifests\":null}'"
  stub cosign "[ \"\$1\" = attest ]"
  run "$ROOT/hack/provenance-xpkg.sh" registry.example/org/repo:v1.0.1
  [ "$status" -ne 0 ]
  ! grep -q '^cosign attest ' "$CALLS"
}

@test "refuses an index without linux platform manifests" {
  stub docker "echo '{\"digest\":\"sha256:index\",\"manifests\":[{\"digest\":\"sha256:att\",\"platform\":{\"os\":\"unknown\",\"architecture\":\"unknown\"}}]}'"
  stub cosign "[ \"\$1\" = attest ]"
  run --separate-stderr "$ROOT/hack/provenance-xpkg.sh" registry.example/org/repo:v1.0.1
  [ "$status" -eq 1 ]
  [ "$stderr" = "registry.example/org/repo:v1.0.1: no linux platform manifests" ]
  ! grep -q '^cosign attest ' "$CALLS"
}

@test "attests the index and each linux platform manifest with the workflow provenance" {
  stub cosign "[ \"\$1\" = attest ] && cp \"\$6\" '$BATS_TEST_TMPDIR/predicate.json'; [ \"\$1\" = attest ]"
  run "$ROOT/hack/provenance-xpkg.sh" registry.example/org/repo:v1.0.1
  [ "$status" -eq 0 ]
  grep -qxF "docker buildx imagetools inspect registry.example/org/repo:v1.0.1 --format {{json .Manifest}}" "$CALLS"
  for d in index amd arm; do
    grep -qxF "cosign verify-attestation --type slsaprovenance1 --certificate-identity-regexp ^https://github\.com/Cliftonz/provider-upjet-posthog/\.github/workflows/publish-provider-package\.yml@ --certificate-oidc-issuer https://token.actions.githubusercontent.com registry.example/org/repo@sha256:$d" "$CALLS"
    grep -qx "cosign attest --yes --type slsaprovenance1 --predicate [^ ]* registry.example/org/repo@sha256:$d" "$CALLS"
  done
  ! grep -q 'sha256:att' "$CALLS"
  [ "$(jq -r .buildDefinition.buildType "$BATS_TEST_TMPDIR/predicate.json")" = https://actions.github.io/buildtypes/workflow/v1 ]
  grep -qxF "curl -fsS -H Authorization: bearer request-token https://token.example/?api-version=2.0&audience=sigstore" "$CALLS"
  [ "$(jq -r .runDetails.builder.id "$BATS_TEST_TMPDIR/predicate.json")" = https://github.com/Cliftonz/provider-upjet-posthog/.github/workflows/publish-provider-package.yml@refs/heads/main ]
  [ "$(jq -r .buildDefinition.externalParameters.workflow.ref "$BATS_TEST_TMPDIR/predicate.json")" = refs/tags/v1.0.1 ]
  [ "$(jq -r .buildDefinition.externalParameters.workflow.path "$BATS_TEST_TMPDIR/predicate.json")" = .github/workflows/publish-provider-package.yml ]
  [ "$(jq -r .runDetails.metadata.invocationId "$BATS_TEST_TMPDIR/predicate.json")" = https://github.com/Cliftonz/provider-upjet-posthog/actions/runs/333/attempts/2 ]
}
