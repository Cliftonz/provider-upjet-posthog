#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 The provider-upjet-posthog authors
#
# SPDX-License-Identifier: MPL-2.0

. "$(dirname "$0")/../../../testhooks/posthog.sh"
MR=suppressionrule.errortracking.posthog.m.clifton.quest/example-suppressionrule
object() {
  get "projects/$POSTHOG_PROJECT_ID/error_tracking/suppression_rules/$(at id)/"
}
CREATED='.sampling_rate == 1'
UPDATED='.sampling_rate == 0.5'
assert_api "$@"
