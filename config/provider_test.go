package config

import (
	"slices"
	"testing"
)

func TestSurveyDoesNotLateInitializeResponseSamplingDailyLimits(t *testing.T) {
	ignored := GetProvider().Resources["posthog_survey"].LateInitializer.IgnoredFields
	if !slices.Contains(ignored, "response_sampling_daily_limits_json") {
		t.Errorf("IgnoredFields = %v", ignored)
	}
}
