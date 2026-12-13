#!/usr/bin/env bats
# SPDX-FileCopyrightText: 2026 The provider-upjet-posthog authors
#
# SPDX-License-Identifier: MPL-2.0

load helpers

@test "examples and README do not use the @current organization alias" {
  run grep -rn '@current' "$ROOT/examples/namespaced" "$ROOT/README.md"
  echo "$output"
  [ "$status" -eq 1 ]
}
