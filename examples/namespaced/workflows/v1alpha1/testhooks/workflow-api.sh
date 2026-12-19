#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 The provider-upjet-posthog authors
#
# SPDX-License-Identifier: MPL-2.0

. "$(dirname "$0")/../../../testhooks/posthog.sh"
MR=workflow.workflows.posthog.m.clifton.quest/example-workflow
object() {
  get "projects/$POSTHOG_PROJECT_ID/hog_flows/$(at id)/"
}
CREATED='.name == "Example checkout nudge" and ([.actions[] | select(.id == "nudge") | .config.inputs.signing_secret.secret] == [true])'
UPDATED='.name == "Example checkout nudge" and ([.actions[] | select(.id == "nudge") | .config.inputs.signing_secret.secret] == [true])'
assert_api "$@"
