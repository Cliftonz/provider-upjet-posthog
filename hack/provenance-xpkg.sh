#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 The provider-upjet-posthog authors
#
# SPDX-License-Identifier: MPL-2.0

# usage: provenance-xpkg.sh REGISTRY/ORG/REPO:TAG
set -euo pipefail

ref=$1
repo=${ref%:*}
workflow=${GITHUB_WORKFLOW_REF#"$GITHUB_REPOSITORY"/}
predicate=$(mktemp)
jq -n \
  --arg server "$GITHUB_SERVER_URL" \
  --arg repository "$GITHUB_REPOSITORY" \
  --arg workflow_ref "$GITHUB_WORKFLOW_REF" \
  --arg workflow_path "${workflow%%@*}" \
  --arg workflow_git_ref "${workflow#*@}" \
  --arg ref "$GITHUB_REF" \
  --arg sha "$GITHUB_SHA" \
  --arg event_name "$GITHUB_EVENT_NAME" \
  --arg repository_id "$GITHUB_REPOSITORY_ID" \
  --arg repository_owner_id "$GITHUB_REPOSITORY_OWNER_ID" \
  --arg runner_environment "$RUNNER_ENVIRONMENT" \
  --arg run_id "$GITHUB_RUN_ID" \
  --arg run_attempt "$GITHUB_RUN_ATTEMPT" \
  '{
    buildDefinition: {
      buildType: "https://actions.github.io/buildtypes/workflow/v1",
      externalParameters: {
        workflow: {ref: $workflow_git_ref, repository: "\($server)/\($repository)", path: $workflow_path}
      },
      internalParameters: {
        github: {event_name: $event_name, repository_id: $repository_id, repository_owner_id: $repository_owner_id, runner_environment: $runner_environment}
      },
      resolvedDependencies: [{uri: "git+\($server)/\($repository)@\($ref)", digest: {gitCommit: $sha}}]
    },
    runDetails: {
      builder: {id: "\($server)/\($workflow_ref)"},
      metadata: {invocationId: "\($server)/\($repository)/actions/runs/\($run_id)/attempts/\($run_attempt)"}
    }
  }' > "$predicate"

manifest=$(docker buildx imagetools inspect "$ref" --format '{{json .Manifest}}')
for digest in $(jq -r '.digest, (.manifests[] | select(.platform.os == "linux") | .digest)' <<< "$manifest"); do
  if cosign verify-attestation --type slsaprovenance1 \
    --certificate-identity-regexp '^https://github.com/Cliftonz/provider-upjet-posthog/.github/workflows/publish-provider-package.yml@' \
    --certificate-oidc-issuer https://token.actions.githubusercontent.com "$repo@$digest" > /dev/null; then
    continue
  fi
  cosign attest --yes --type slsaprovenance1 --predicate "$predicate" "$repo@$digest"
done
