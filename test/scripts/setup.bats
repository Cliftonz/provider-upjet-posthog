#!/usr/bin/env bats
# SPDX-FileCopyrightText: 2026 The provider-upjet-posthog authors
#
# SPDX-License-Identifier: MPL-2.0

load helpers

bats_require_minimum_version 1.5.0

setup() {
  setup_stubs
  stub kubectl '
case "$*" in
  "apply -f -") sed -n "s/^kind: /apply /p" >> "'"$CALLS"'" ;;
esac'
}

@test "polls for the provider config CRDs and waits for them to be Established before applying the ProviderConfig" {
  KUBECTL=kubectl UPTEST_CLOUD_CREDENTIALS=creds run "$ROOT/cluster/test/setup.sh"
  [ "$status" -eq 0 ]
  [ "$(grep -E '^(kubectl get crd|kubectl wait --for condition=Established|apply ProviderConfig)' "$CALLS")" = 'kubectl get crd providerconfigs.posthog.m.clifton.quest clusterproviderconfigs.posthog.m.clifton.quest
kubectl wait --for condition=Established crd/providerconfigs.posthog.m.clifton.quest crd/clusterproviderconfigs.posthog.m.clifton.quest --timeout 5m
apply ProviderConfig' ]
}

@test "retries the provider config CRD poll until the CRDs exist, then waits for them to be Established before applying the ProviderConfig" {
  stub kubectl '
case "$*" in
  "get crd "*) [ -f "'"$BATS_TEST_TMPDIR"'/crds" ] || { touch "'"$BATS_TEST_TMPDIR"'/crds"; exit 1; } ;;
  "apply -f -") sed -n "s/^kind: /apply /p" >> "'"$CALLS"'" ;;
esac'
  KUBECTL=kubectl UPTEST_CLOUD_CREDENTIALS=creds run "$ROOT/cluster/test/setup.sh"
  [ "$status" -eq 0 ]
  [ "$(grep -E '^(kubectl get crd|kubectl wait --for condition=Established|apply ProviderConfig)' "$CALLS")" = 'kubectl get crd providerconfigs.posthog.m.clifton.quest clusterproviderconfigs.posthog.m.clifton.quest
kubectl get crd providerconfigs.posthog.m.clifton.quest clusterproviderconfigs.posthog.m.clifton.quest
kubectl wait --for condition=Established crd/providerconfigs.posthog.m.clifton.quest crd/clusterproviderconfigs.posthog.m.clifton.quest --timeout 5m
apply ProviderConfig' ]
}
