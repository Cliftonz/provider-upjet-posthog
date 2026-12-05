#!/usr/bin/env bats
# SPDX-FileCopyrightText: 2026 The provider-upjet-posthog authors
#
# SPDX-License-Identifier: MPL-2.0

load helpers

setup() {
  cd "$ROOT"
  unset VERSION MAKEFLAGS MAKELEVEL
}

@test "e2e-release requires VERSION" {
  run make -n e2e-release
  [ "$status" -ne 0 ]
  [[ $output == *"VERSION is required, e.g. VERSION=v1.0.27"* ]]
}

@test "install-check requires VERSION" {
  run make -n install-check
  [ "$status" -ne 0 ]
  [[ $output == *"VERSION is required, e.g. VERSION=v1.0.27"* ]]
}

@test "CROSSPLANE_VERSION is the package's minimum Crossplane" {
  mkdir "$BATS_TEST_TMPDIR/package"
  cp Makefile "$BATS_TEST_TMPDIR/"
  printf 'spec:\n  crossplane:\n    version: ">=v9.8.7"\n' > "$BATS_TEST_TMPDIR/package/crossplane.yaml"
  cd "$BATS_TEST_TMPDIR"
  run make -s --eval 'crossplane-version: ; @echo $(CROSSPLANE_VERSION)' crossplane-version
  [ "$status" -eq 0 ]
  [ "$output" = 9.8.7 ]
}
