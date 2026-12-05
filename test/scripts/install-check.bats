#!/usr/bin/env bats
# SPDX-FileCopyrightText: 2026 The provider-upjet-posthog authors
#
# SPDX-License-Identifier: MPL-2.0

load helpers

bats_require_minimum_version 1.5.0

setup() {
  setup_stubs
  cd "$BATS_TEST_TMPDIR"
  mkdir -p hack package test/harness/.out cluster/test
  cp "$ROOT/hack/install-check.sh" hack/
  cp "$ROOT/package/crossplane.yaml" package/
  cp "$ROOT/test/harness/images.env" test/harness/
  printf 'POSTHOG_API_KEY=key\nPOSTHOG_HOST=http://localhost\nPOSTHOG_PROJECT_ID=1\nPOSTHOG_ORGANIZATION_ID=org\n' > test/harness/.out/posthog-e2e.env
  printf '#!/usr/bin/env bash\necho "setup.sh" >> "%s"\n' "$CALLS" > cluster/test/setup.sh
  chmod +x cluster/test/setup.sh
  stub kind
  stub make
  stub docker
  stub curl
  stub jq
  stub kubectl '
case "$*" in
  "apply -f -") tee -a "'"$BATS_TEST_TMPDIR"'/applied" | sed -n "s/^kind: /apply /p" >> "'"$CALLS"'" ;;
  *currentRevision*) echo provider-posthog-0123456789ab ;;
  *RuntimeActive*reason*) echo "${RUNTIME_REASON-AwaitingActivation}" ;;
  *spec.replicas*) echo "${RUNTIME_REPLICAS-0}" ;;
esac'
}

steps() {
  grep -E '^(make |apply |setup.sh|kubectl delete managedresourceactivationpolicy|kubectl wait providerrevision)' "$CALLS"
}

@test "installs each package on Crossplane 2.5.0 scaled to zero until a policy activates every PostHog kind" {
  run hack/install-check.sh v1.2.3
  [ "$status" -eq 0 ]
  expected_per_ref='make controlplane.up KIND_CLUSTER_NAME=posthog-e2e-install CROSSPLANE_VERSION=2.5.0
kubectl delete managedresourceactivationpolicy default
apply Provider
kubectl wait providerrevision/provider-posthog-0123456789ab --for=condition=RuntimeActive=False --timeout=5m
apply ManagedResourceActivationPolicy
kubectl wait providerrevision/provider-posthog-0123456789ab --for=condition=RuntimeActive --timeout=5m
setup.sh
apply FeatureFlag'
  [ "$(steps)" = "$(printf '%s\n%s' "$expected_per_ref" "$expected_per_ref")" ]
  grep -qxF 'apiVersion: apiextensions.crossplane.io/v1alpha1' applied
  grep -qxF '    - "*.posthog.m.clifton.quest"' applied
}

@test "fails before activating when the revision is not awaiting activation" {
  RUNTIME_REASON=HealthyRuntime run --separate-stderr hack/install-check.sh v1.2.3
  [ "$status" -ne 0 ]
  [ "$(steps | tail -1)" = "kubectl wait providerrevision/provider-posthog-0123456789ab --for=condition=RuntimeActive=False --timeout=5m" ]
  [ "$stderr" = "install-check: providerrevision/provider-posthog-0123456789ab RuntimeActive reason is HealthyRuntime, want AwaitingActivation" ]
}

@test "fails before activating when the runtime is not scaled to zero" {
  RUNTIME_REPLICAS=1 run --separate-stderr hack/install-check.sh v1.2.3
  [ "$status" -ne 0 ]
  [ "$(steps | tail -1)" = "kubectl wait providerrevision/provider-posthog-0123456789ab --for=condition=RuntimeActive=False --timeout=5m" ]
  [ "$stderr" = "install-check: deployment/provider-posthog-0123456789ab has 1 replicas, want 0" ]
}

@test "fails before creating a cluster when package/crossplane.yaml has no minimum Crossplane version" {
  sed -i '/version: ">=v/d' package/crossplane.yaml
  run --separate-stderr hack/install-check.sh v1.2.3
  [ "$status" -ne 0 ]
  [ "$stderr" = "install-check: no spec.crossplane.version in package/crossplane.yaml" ]
  ! grep -q '^kind create' "$CALLS"
}
