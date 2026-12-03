#!/usr/bin/env bats
# SPDX-FileCopyrightText: 2026 The provider-upjet-posthog authors
#
# SPDX-License-Identifier: MPL-2.0

load helpers

setup() {
  setup_stubs
  export TMPDIR=$BATS_TEST_TMPDIR
  stub git 'case "$*" in
  ls-remote*) printf "x\trefs/tags/v%s\n" 1.0.0 1.1.0 1.1.1 1.1.2-rc.1 ;;
  *" tag -l") printf "%s\n" v1.0.0 v1.0.10 v1.0.9 v1.0.11-rc.1 latest ;;
  "clone "*) mkdir -p "$4" ;;
esac'
  stub tracking '[ "$1" = pending ] && echo "$PENDING"'
  stub go "cp '$BATS_TEST_TMPDIR/bin/tracking' \"\$3\""
}

@test "defaults to the next pending version after our latest release" {
  PENDING=1.1.0 run "$ROOT/hack/simulate-tracking.sh"
  [[ $output == *"tracking v1.1.0 with v1.0.10 as our latest release"* ]]
}

@test "falls back to the newest upstream release and its predecessor when nothing is pending" {
  PENDING='' run "$ROOT/hack/simulate-tracking.sh"
  [[ $output == *"tracking v1.1.1 with v1.1.0 as our latest release"* ]]
}

@test "keeps a given SIM_LATEST when nothing is pending" {
  SIM_LATEST=1.0.0 PENDING='' run "$ROOT/hack/simulate-tracking.sh"
  [[ $output == *"tracking v1.1.1 with v1.0.0 as our latest release"* ]]
}

@test "uses our latest release when only SIM_VERSION is set" {
  SIM_VERSION=1.1.1 PENDING=1.1.0 run "$ROOT/hack/simulate-tracking.sh"
  [[ $output == *"tracking v1.1.1 with v1.0.10 as our latest release"* ]]
}
