# Example notes

## e2e

- hack/e2e.sh runs uptest once per example file and skips files that carry upjet.upbound.io/manual-intervention. uptest v2.2.0 renders a broken update step when one run holds more than one root resource, so every file is self-contained: its dependencies carry the file's example-id, which keeps them from being roots.
- uptest.upbound.io/timeout is set on the root of the access examples except role-observe.yaml (300 seconds) and of project.yaml, proxyrecord.yaml and experiment.yaml (600 seconds); every other example uses the uptest default. On posthog-e2e every access apply step finished within 35 seconds.
- Placeholders use uptest's ${data.KEY} syntax; hack/e2e.sh writes the data source.
- Hooks under testhooks/ read POSTHOG_HOST, POSTHOG_API_KEY, POSTHOG_PROJECT_ID and POSTHOG_ORGANIZATION_ID from the environment hack/e2e.sh exports.
- The root of every example except role-observe.yaml and insight-observe.yaml runs `<group>/v1alpha1/testhooks/<file>-api.sh` against the PostHog API: as post-assert hook it asserts the object exists; as pre-delete hook with argument `updated` it asserts the update-parameter value, since pre-delete is the only hook uptest runs after the update step; as post-delete hook with argument `deleted` it waits for the MR to go and then for the object to be gone, which is a 404 or `deleted: true` (PostHog soft-deletes flags, insights, experiments and more) and takes a few seconds for a Project, whose deletion is asynchronous.
- testhooks/posthog.sh holds the shared phases; a hook names its MR, an `object` function that prints the API object or null, and optional CREATED, UPDATED and DELETED jq filters. The create phase saves the MR's status.atProvider to `$TMPDIR/posthog-e2e-<hook>.json`, from which later phases read IDs.
- uptest runs delete hooks as lines of one `sh -c` script without `set -e`, so the delete hook annotations append `|| exit 1`; a failing delete hook stops the step before the remaining deletes.
- Settings, DefaultAccess and Layout are singletons: their hooks assert values after create and update and have no post-delete hook. Organization Member sets retainOnDestroy, so its post-delete hook asserts the member is still in the organization.
- A root's example-id must equal `<group>/v1alpha1/<kind>`: uptest treats only such a resource as the root and runs the update step only for a root. A second example of a kind in its own file (featureflag-optional.yaml, cohort-static.yaml, insight-sql.yaml, insightvariable-list.yaml) therefore reuses the kind's example-id.
- Optional fields are covered by adding them to the existing example and to its hook's CREATED filter; a separate file holds a field that excludes or changes the kind's main shape (static cohort, SQL insight, List variable) and the FeatureFlag fields upstream added in v1.0.27.

## access

- Role and RoleMembership omit organizationId; the provider-level organization_id from the harness applies.
- AccessControl omits projectId; the provider-level project_id applies. The project default rule is accesscontrol.yaml; the role-scoped rule and its Role are accesscontrol-role.yaml, since uptest handles one root per run.
- Project default rule uses resource survey/viewer; role-scoped rule uses feature_flag/editor via roleRef to a Role in the same file.
- RoleMembership brings its own Role; it has no in-place updatable field, so uptest skips its update step.
- role-observe.yaml takes ${data.OBSERVED_ROLE_ID}, the UUID of a role hack/e2e.sh creates through the API; it has its own example-id and asserts Ready and Synced only, since upjet sets Test only when the spec matches the observed state.

## analytics

- Alert: subscribedUsers is required, and an empty list is dropped on update, which then fails CEL validation; the example subscribes user 1, the first user of a fresh PostHog (the harness admin).
- Alert and Subscription: the example Insight is bundled in the same file with a unique name so each kind file is self-contained.
- Subscription: email target uptest@example.com and a fixed future startDate; insight subject only.
- Observe example: forProvider is empty; ${data.OBSERVED_INSIGHT_ID} is the numeric ID of an insight hack/e2e.sh creates through the API; it asserts Ready and Synced only.
- Cohort uses the ClusterProviderConfig `default`, whose Secret lives in crossplane-system, so e2e covers a secretRef in a namespace other than the managed resource's.
- Alert and Subscription set no projectId; project comes from ProviderConfig.
- Endpoint: the update step changes description, since queryJson is a JSON string uptest's update assertion cannot grep; changing name replaces the endpoint in PostHog, so change it by deleting and recreating the Endpoint.

## cdp

- Examples omit projectId and rely on the ProviderConfig-level project.
- HogFunction is a webhook destination (template-webhook, inputs url, method, body and headers, $pageview filter); the harness bootstrap syncs the Node.js CDP templates, so the Node.js service need not run. The Teams example it replaced set the same fields, so it is not kept.
- No HogFunction id reference field exists in the generated CRDs, so no HogFunction refs are used.
- Secret-backed fields (jobInputsJson, accessKey, accessSecret, webhookUrl) use a Secret document placed in the same file as the consumer, in namespace default.
- HogFunction: after upgrading to v1.1.11, a function adopted or observed under an earlier version may show one more update that drops bytecode_contract and bytecode_error from its *_json fields; applying it leaves the function unchanged.

## dashboard

- Layout: its Dashboard and Insight are bundled in layout.yaml. The Insight attaches itself through dashboardIdsRefs, as the upstream posthog_dashboard_layout example does; without it the Insight keeps detaching itself from the dashboard the layout put it on.
- Layout has no in-place updatable field uptest can assert (tiles is a list), so uptest skips its update step.

## errortracking

- AssignmentRule brings its own Role through assigneeRoleIdRef; reason: one uptest run per file.
- AssignmentRule and GroupingRule update only through filtersJson, a JSON string that uptest's update assertion cannot grep (the embedded quotes and the $-prefixed PostHog property names break its shell command), so uptest skips their update step; their hooks assert the created filters.
- SuppressionRule uses a specific filter and the update lowers samplingRate from 1 to 0.5; reason: a match-all suppression drops every exception in the project.
- IssueTagRule is excluded from e2e via upjet.upbound.io/manual-intervention: the harness PostHog image lacks the error tracking tag rules API, and PostHog gates it behind a cloud flag that fails closed on self-hosted.

## experiment

- Experiment references its flag with featureFlagKeyRef, which resolves the key from the FeatureFlag status; with a literal key PostHog created the flag first and the FeatureFlag then failed on a duplicate key.
- allowUnknownEvents is true because the harness ingests no events and PostHog otherwise rejects metrics on unseen events.
- Experiment status is a single object (state: running).
- The Experiment example's FeatureFlag omits Delete from managementPolicies: PostHog soft-deletes the flag when the experiment is deleted, and a second delete fails on the renamed key (see Known gaps).

## featureflag

- EarlyAccessFeature links to a boolean, non-multivariate flag at rolloutPercentage 0 via featureFlagIdRef; both live in featureflag/v1alpha1/earlyaccessfeature.yaml.
- Lock flag variants are off 100 / notice 0 / locked 0; the staff/admin group forces notice, the catch-all group serves the default distribution.
- Payload values are JSON strings (escaped) inside the filters JSON, keyed by variant, as PostHog stores them.
- featureflag-lock.yaml runs testhooks/lock-toggle.sh after Ready: it patches active to false and asserts through the API that the flag is inactive and keeps the three variants, the payloads and the per-condition variant override.
- featureflag-optional.yaml sets the fields upstream added in v1.0.27 (archived, bucketingIdentifier, evaluationContexts, evaluationRuntime, isRemoteConfiguration) plus ensureExperienceContinuity: archived needs active false, device_id bucketing needs ensureExperienceContinuity false, and a remote configuration flag carries its payload under the key "true". Self-hosted PostHog accepts evaluation contexts without enabling anything. The update changes evaluationRuntime from server to client.

## logs

- AlertDestination brings its own logs Alert through alertIdRef and uses type webhook with webhookUrl from its Secret; PostHog builds it from template-webhook, which the harness bootstrap syncs. The destination has no in-place update, so uptest skips its update step.

## organization

- Org Members set retainOnDestroy true and omit organizationId, so they inherit the ProviderConfig organization; reason: the harness bootstraps a single org and deletion must not remove the test user, and upstream v1.0.31 removed the current-organization alias.
- uptest fills ${data.POSTHOG_TEST_USER_UUID} from the data source hack/e2e.sh writes.
- organization/member.yaml updates level to admin; the org Member inside project/member.yaml carries the project example-id and is not updated, so the two never disagree on the shared membership.
- ProxyRecord has no in-place updatable field, so uptest skips its update step.
- State holding the current-organization alias in organizationId from a release before v1.0.31 is updated in place on the first reconcile; a resource outside the ProviderConfig organization fails instead of being recreated, so set its organizationId explicitly.
- WorkloadTrustPolicy is Observe-only and its example is excluded from e2e via upjet.upbound.io/manual-intervention: upstream supports the resource import-only because PostHog lets only an organization admin or owner change a policy in the app, and the harness PostHog image (2026-10-23) predates the workload trust policies API. A Delete is refused by upstream, so remove the Delete policy, or the finalizer, to let the managed resource go. Reading one needs a personal API key with scope workload_trust_policy:read owned by an organization admin or owner. A missing policy surfaces as upstream's error that workload trust policies can't be created with Terraform, which means the external name does not resolve.

## project

- DefaultAccess, Settings and project Member each bring their own Project through projectIdRef; reason: one uptest run per file.
- project/member.yaml grants access via organizationMemberRef to an in-file organization Member (role omitted); reason: Role needs the enterprise RBAC objects and the org member covers the required accessLevel path.
- Project timezone Europe/London; reason: exercise the optional field with a non-default value.
- Settings and DefaultAccess are singletons per Project; reason: e2e asserts their values through the API, not their removal.
- Project deletion is asynchronous in PostHog and calls personhog, so the harness runs personhog-replica and personhog-router.

## survey

- Survey example omits linkedFlagIdRef to stay minimal.
- Upstream v1.1.7 and v1.1.8 fix four survey shapes whose apply returned a different state than the configuration (an unset appearanceJson; a removed conditionsJson, translationsJson or formContentJson; targetingFlagFiltersJson; response sampling without daily limits); a Survey that stayed unready or kept updating under v1.1.6 or earlier reconciles cleanly after upgrading.
- PostHog computes responseSamplingDailyLimitsJson from the other response sampling fields, so the provider does not late-initialize it into the spec; leave it unset. A Survey reconciled under v1.1.7 or earlier may already hold a late-initialized value; remove it from spec.forProvider after upgrading; find affected Surveys with `kubectl get surveys.survey.posthog.m.clifton.quest -A -o jsonpath='{range .items[?(@.spec.forProvider.responseSamplingDailyLimitsJson)]}{.metadata.namespace}/{.metadata.name}{"\n"}{end}'`.

## warehouse

- ExternalDataSource syncs public.users and public.orders from the harness source-db (TLS Postgres, user reader) with prefix e2e_; its job inputs come from a Secret. schemas is listed alphabetically, the order PostHog returns it in; in any other order the provider sees a diff on schemas, which requires replacement, and the MR never becomes Synced. jobInputsJson is its only updatable field and is sensitive, so status.atProvider never shows it and uptest's update step cannot assert it: the post-assert hook instead switches jobInputsJsonSecretRef to the Secret key jobInputsUpdated, whose host is the shorter source-db.posthog.svc, and waits until PostHog reports that host; the pre-delete hook asserts it again after import.
- Table is excluded from e2e via upjet.upbound.io/manual-intervention: PostHog rejects URL patterns that are not https or that resolve to private addresses, so no object store inside kind qualifies, and the harness could provide one only by hijacking a public IP or running PostHog in DEBUG mode. The example uses placeholder S3 values.

## workflows

- Workflow reuses upstream's four-step checkout-nudge example; the webhook step's secret input comes from a Secret through sensitiveInputsWoSecretRef, and the update step bumps sensitiveInputsWoVersion. That is the contract: upstream sends sensitive_inputs_wo only on create and when the version changes, so change the version whenever the Secret changes, including when an input is added. Removing an input does not clear it in PostHog, and PostHog never returns secrets, so a secret changed in PostHog is not detected. Rotating the Secret alone does nothing, even though the provider re-reads it on every reconcile.
- Terraform's write-only semantics do not reach the CRD: upjet generates sensitive_inputs_wo as an ordinary sensitive field with a secret reference, so the value is stored in the Secret the reference names, not in state; see docs/upstream/upjet-write-only-issue.md.
- Upstream's attribute validators do not run under upjet: set sensitiveInputsWoSecretRef and sensitiveInputsWoVersion together (a reference without a version is sent once on create and never again; a version without a reference is accepted silently), and write tags lowercase without surrounding whitespace, since PostHog stores them normalised and any other spelling diffs forever.

## Optional fields not covered

- projectId and organizationId on every kind: the provider-level values from the harness ProviderConfig apply.
- deleted (Action, Cohort, Dashboard, FeatureFlag, Insight): the soft-delete flag; the delete step covers removal, and creating an object already deleted tests nothing.
- FeatureFlag createUsageDashboard: deprecated; PostHog rejects true for new flags. ignoreFilterFields: decides which filter keys the provider tracks for drift and is never sent to PostHog, so the API has nothing to assert.
- analytics Alert evaluation, column and labelColumn: SQL alert fields that need a HogQL insight; not added in this pass.
- Insight and Survey createInFolder: create-only and never read back, so no assertion is possible. Insight derivedName: PostHog sets it when name is empty.
- Subscription aiPrompt, aiPromptConfig, summaryEnabled and summaryPromptGuide: need PostHog AI, which the harness does not configure. integrationId: Slack targets only. dashboardId and dashboardExportInsights: a dashboard subscription needs its own example with a dashboard and insights; not added in this pass.
- HogFunction hog, inputsSchemaJson and mappingsJson: replace the template's code and input schema; the webhook example keeps the template's. Not added in this pass.
- Experiment holdoutId: needs a holdout, which no kind manages.
- logs AlertDestination slackChannelId, slackChannelName and slackWorkspaceId: need a Slack integration.
- project Member role: see project above.
- project Settings eventsRetentionMonths: only organization admins may set it and a shorter period permanently deletes older events at PostHog's next monthly cleanup, so the example leaves it out.
- Survey archived, formContentJson, translationsJson, linkedFlagId, linkedInsightId and targetingFlagId: upstream documents no shape for formContentJson and translationsJson; the others were not added in this pass.
- Workflow description, tags, exitCondition, variablesJson, conversionJson, triggerMaskingJson and emailSendingRateLimitJson: not added in this pass.
- AccessControl organizationMember and resourceId: member-scoped and object-scoped rules; not added in this pass.

## Known gaps

Since v1.0.28 (2026-11-07) the provider builds on upstream with no fork, so three defects the fork fixed are back until upstream fixes them; the provider carries no workaround.

- ExternalDataSource schemas: upstream keeps schemas an ordered list that requires replacement, and PostHog returns it sorted by name, so a spec in any other order shows a diff that requires replacement and the MR never becomes Synced.
- Project delete: a repeat delete while PostHog is still purging the project gets 400 "This project is already being deleted." and the reconcile logs an error until the purge finishes.
- FeatureFlag delete: a repeat delete of a soft-deleted flag sends its renamed key `<key>:deleted:<id>` and PostHog answers 400 invalid_key, leaving the MR on its finalizer.
