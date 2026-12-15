#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 The provider-upjet-posthog authors
#
# SPDX-License-Identifier: MPL-2.0

. "$(dirname "$0")/../../../testhooks/posthog.sh"
MR=severityrule.errortracking.posthog.m.clifton.quest/example-severityrule
object() {
  get "projects/$POSTHOG_PROJECT_ID/error_tracking/severity_rules/$(at id)/"
}
CREATED='.severity == "high"'
UPDATED='.severity == "critical"'
assert_api "$@"
