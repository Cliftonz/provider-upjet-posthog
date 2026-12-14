#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 The provider-upjet-posthog authors
#
# SPDX-License-Identifier: MPL-2.0

. "$(dirname "$0")/../../../testhooks/posthog.sh"
MR=groupingrule.errortracking.posthog.m.clifton.quest/example-groupingrule
object() {
  get "projects/$POSTHOG_PROJECT_ID/error_tracking/grouping_rules/$(at id)/"
}
CREATED='.filters.values[1].value[0] == "src/catalog/"'
UPDATED='.filters.values[1].value[0] == "src/catalog-v2/"'
assert_api "$@"
