#!/usr/bin/env bats
# SPDX-FileCopyrightText: 2026 The provider-upjet-posthog authors
#
# SPDX-License-Identifier: MPL-2.0

load helpers

@test "examples, README and client tests do not use the @current organization alias" {
  run grep -r '@current' "$ROOT/examples/namespaced" "$ROOT/README.md" "$ROOT/internal/clients"
  [ "$status" -eq 1 ]
}
