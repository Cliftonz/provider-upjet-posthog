#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 The provider-upjet-posthog authors
#
# SPDX-License-Identifier: MPL-2.0

. "$(dirname "$0")/../../../testhooks/posthog.sh"
MR=assignmentrule.errortracking.posthog.m.clifton.quest/example-assignmentrule
object() {
  get "projects/$POSTHOG_PROJECT_ID/error_tracking/assignment_rules/$(at id)/"
}
CREATED='.assignee.type == "role" and .filters.values[0].value[0] == "src/billing/"'
UPDATED='.filters.values[0].value[0] == "src/billing-v2/"'
assert_api "$@"
