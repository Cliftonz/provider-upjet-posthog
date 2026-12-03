> Draft, not filed. Target: PostHog/terraform-provider-posthog. Duplicate check on 2026-11-09: open and closed issues and PRs searched for "soft-deleted", "deleted flag", "invalid_key", and "feature flag delete"; no match (closest: PR #31, drift detection for flags removed outside Terraform, which covers restore, not delete). Rechecked on 2026-12-03 for "deleted"; no match. Still present in v1.0.28 and v1.1.5 (`pkg/httpclient/feature_flags.go`, `DeleteFeatureFlag` sends the key it reads back) and on main at dad670b. The repo has no CONTRIBUTING.md, issue templates, or SECURITY.md.

**Title:** posthog_feature_flag: deleting an experiment-linked flag that is already soft-deleted fails with 400 invalid_key

We maintain a Crossplane provider for PostHog, [Cliftonz/provider-upjet-posthog](https://github.com/Cliftonz/provider-upjet-posthog), generated with upjet from this provider and running it in-process, so its resources behave exactly as they do here.

PostHog soft-deletes a flag by setting `deleted: true`. When the flag is linked to an experiment, it also renames the key to `<key>:deleted:<id>` to free the original key ([`products/feature_flags/backend/api/feature_flag.py`](https://github.com/PostHog/posthog/blob/11eeef675958fac50cad2b7e331500eb828a0fa8/products/feature_flags/backend/api/feature_flag.py#L2729-L2732) at 11eeef6). `DeleteFeatureFlag` reads the flag and PATCHes `deleted: true` with the key it read. When an experiment-linked flag is already soft-deleted, that key is the renamed one, `validate_key` rejects the colons with 400 `invalid_key`, and the delete can never succeed. A flag with no experiment keeps its key, so deleting it twice works.

Reproduction with the terraform CLI:

1. Create a `posthog_feature_flag` and a `posthog_experiment` that uses it, and apply.
2. Soft-delete the flag in the PostHog UI, which is allowed while the experiment is not running.
3. Run `terraform destroy`.

Expected: the delete succeeds, since the flag is already deleted.

Actual: Read keeps the soft-deleted flag in state, and the PATCH fails with 400 `{"type":"validation_error","code":"invalid_key","detail":"Only letters, numbers, hyphens (-) & underscores (_) are allowed.","attr":"key"}`. We have not run this path with the CLI; we hit it in-process.

In our provider the second delete comes from a race. In [Release Check run 47166268383](https://github.com/Cliftonz/provider-upjet-posthog/actions/runs/47166268383) a flag linked to an experiment was soft-deleted at 18:22:56, its key became `example-pricing-page-test:deleted:3`, and the finalizer update then failed with a conflict. The controller lost its record of the successful delete, Read returned the soft-deleted flag with 200, the delete ran again, and every retry got the 400 above until the e2e delete step timed out after 20 minutes. The same example passed our full e2e run on 2026-11-08, when the race did not occur.

Proposed fix: return success when the flag read for deletion is already soft-deleted.

```diff
--- a/pkg/httpclient/feature_flags.go
+++ b/pkg/httpclient/feature_flags.go
@@ func (c *PosthogClient) DeleteFeatureFlag(ctx context.Context, projectID, id string) (HTTPStatusCode, error) {
-	existing, _, err := c.GetFeatureFlag(ctx, projectID, id)
+	existing, status, err := c.GetFeatureFlag(ctx, projectID, id)
 	if err != nil {
 		return 0, fmt.Errorf("failed to get feature flag for deletion: %w", err)
 	}
+	if existing.Deleted != nil && *existing.Deleted {
+		return status, nil
+	}
```

Alternative: PATCH only `{"deleted": true}`, so the key is not validated. This also drops the GET. On an already soft-deleted, experiment-linked flag PostHog would rename the key a second time, to `<key>:deleted:<id>:deleted:<id>`, so we prefer the first fix.

```diff
--- a/pkg/httpclient/feature_flags.go
+++ b/pkg/httpclient/feature_flags.go
@@ func (c *PosthogClient) DeleteFeatureFlag(ctx context.Context, projectID, id string) (HTTPStatusCode, error) {
-	existing, _, err := c.GetFeatureFlag(ctx, projectID, id)
-	if err != nil {
-		return 0, fmt.Errorf("failed to get feature flag for deletion: %w", err)
-	}
-
-	deleted := true
-	input := FeatureFlagRequest{
-		Key:     existing.Key,
-		Deleted: &deleted,
-	}
-	_, statusCode, err := c.UpdateFeatureFlag(ctx, projectID, id, input)
+	path := fmt.Sprintf("/api/projects/%s/feature_flags/%s/", projectID, id)
+	_, statusCode, err := doPatch[FeatureFlag](c, ctx, path, map[string]bool{"deleted": true})
 	return statusCode, err
```

We have a unit test that serves a soft-deleted flag, answers any PATCH with 400 `invalid_key`, and asserts the delete succeeds, and can include it in a PR.
