#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 The provider-upjet-posthog authors
#
# SPDX-License-Identifier: MPL-2.0

# usage: provenance-xpkg.sh REGISTRY/ORG/REPO:TAG
set -euo pipefail

ref=$1
repo=${ref%:*}
job_workflow_ref=$(curl -fsS -H "Authorization: bearer $ACTIONS_ID_TOKEN_REQUEST_TOKEN" "$ACTIONS_ID_TOKEN_REQUEST_URL&audience=sigstore" \
  | jq -r '.value | split(".")[1] | gsub("-"; "+") | gsub("_"; "/") | . + "=" * ((4 - length % 4) % 4) | @base64d | fromjson | .job_workflow_ref')
workflow=${job_workflow_ref#*/*/}
predicate=$(mktemp)
jq -n \
  --arg server "$GITHUB_SERVER_URL" \
  --arg repository "$GITHUB_REPOSITORY" \
  --arg job_workflow_ref "$job_workflow_ref" \
  --arg workflow_path "${workflow%%@*}" \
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
        workflow: {ref: $ref, repository: "\($server)/\($repository)", path: $workflow_path}
      },
      internalParameters: {
        github: {event_name: $event_name, repository_id: $repository_id, repository_owner_id: $repository_owner_id, runner_environment: $runner_environment}
      },
      resolvedDependencies: [{uri: "git+\($server)/\($repository)@\($ref)", digest: {gitCommit: $sha}}]
    },
    runDetails: {
      builder: {id: "\($server)/\($job_workflow_ref)"},
      metadata: {invocationId: "\($server)/\($repository)/actions/runs/\($run_id)/attempts/\($run_attempt)"}
    }
  }' > "$predicate"

manifest=$(docker buildx imagetools inspect "$ref" --format '{{json .Manifest}}')
platforms=$(jq -r '.manifests[] | select(.platform.os == "linux") | .digest' <<< "$manifest")
if [ -z "$platforms" ]; then
  echo "$ref: no linux platform manifests" >&2
  exit 1
fi
index=$(jq -r .digest <<< "$manifest")
for digest in $index $platforms; do
  cosign verify-attestation --type slsaprovenance1 \
    --certificate-identity-regexp '^https://github\.com/Cliftonz/provider-upjet-posthog/\.github/workflows/publish-provider-package\.yml@' \
    --certificate-oidc-issuer https://token.actions.githubusercontent.com "$repo@$digest" > /dev/null && continue
  cosign attest --yes --type slsaprovenance1 --predicate "$predicate" "$repo@$digest"
done
