> Draft, not filed.

Duplicate check on 2026-12-17: open and closed issues and PRs searched for "write-only", "write_only", "WriteOnly" and "ephemeral" found no match. The closest is #756 (CEL rules for RequiredWith, ExactlyOneOf and ConflictsWith). Code search of upjet main at cfb9bfc finds no write-only handling, and `ValidateResourceConfig` only in a test mock. References are checked against upjet v2.5.1 and main at cfb9bfc, terraform-json v0.27.2, terraform-plugin-framework v1.19.0, terraform-plugin-sdk v2.40.0 and terraform-provider-posthog v1.1.13.

**Title:** Represent Terraform write-only attributes in generated resources

### What problem are you facing?

We maintain a Crossplane provider for PostHog, [Cliftonz/provider-upjet-posthog](https://github.com/Cliftonz/provider-upjet-posthog). It is generated with upjet from the [PostHog Terraform provider](https://github.com/PostHog/terraform-provider-posthog) and runs that provider in-process (no-fork, terraform-plugin-framework).

Terraform 1.11 added write-only attributes. A framework provider marks one with `WriteOnly: true`. The JSON schema carries it as `write_only` (`SchemaAttribute.WriteOnly` in terraform-json v0.27.2, `schemas.go` line 245). Terraform reads the value from config only and never stores it in plan or state.

PostHog provider v1.1.13 adds one on `posthog_workflow` (`pkg/resource/workflow.go`, lines 180 to 199):

- `sensitive_inputs_wo` is `Optional`, `Sensitive` and `WriteOnly`, with `stringvalidator.AlsoRequires(path.MatchRoot("sensitive_inputs_wo_version"))`.
- `sensitive_inputs_wo_version` is an `Optional` Int64 with the matching `AlsoRequires`.

Upjet does not read `write_only`:

- `tfJSONAttributeToV2Schema` in `pkg/types/conversion/tfjson/tfjson.go` (lines 83 to 96) copies `Optional`, `Required`, `Computed`, `Deprecated` and `Sensitive`. It drops `WriteOnly`, and `tfJSONNestedAttributeTypeToV2Schema` (line 98 on) does the same.
- The SDK v2 `schema.Schema` it converts to has a `WriteOnly` field (terraform-plugin-sdk v2.40.0, `helper/schema/schema.go` line 425). A write-only attribute therefore generates as an ordinary sensitive field with a `SecretRef`.
- The framework client in `pkg/controller/external_tfpluginfw.go` calls `PlanResourceChange`, `ApplyResourceChange` and `ReadResource`. It never calls `ValidateResourceConfig`.
- The framework's "WriteOnly Attribute Not Allowed" check (`internal/fwserver/attribute_validation.go`, lines 155 to 161, gated on `ClientCapabilities.WriteOnlyAttributesAllowed`) runs only in `ValidateResourceConfig`. So do attribute validators such as `AlsoRequires`.

We ran this in our e2e tests, runs [50530607033](https://github.com/Cliftonz/provider-upjet-posthog/actions/runs/50530607033) and [50544403274](https://github.com/Cliftonz/provider-upjet-posthog/actions/runs/50544403274). A `Workflow` managed resource set `sensitiveInputsWoSecretRef` to a key of a Kubernetes Secret and `sensitiveInputsWoVersion` to 1. The resource was created. PostHog stored the secret input masked: the step input read back from the PostHog API as `{"secret": true}`, which a test hook asserted in run 50544403274. The resource reached Ready and Synced with no lasting diff on the write-only field. Upjet's `Test` condition, which it sets only when Observe finds no diff (`external_tfpluginfw.go` line 828), was asserted after create, after the update and after import. Bumping `sensitiveInputsWoVersion` from 1 to 2 applied as an in-place update in both runs.

The code shows why this works:

- The framework client takes the prior state from `ReadResource` (`external_tfpluginfw.go` line 694).
- The framework nulls write-only attributes in the read state (`server_readresource.go` line 243) and in the planned state (`server_planresourcechange.go` line 180). The diff compares null with null.
- The `Config` sent on create and update carries the Secret value.
- PostHog's `ApplyConfig` (`workflow.go` line 368) merges the secrets only on create or when the version changes. A change to the secret alone is not applied.

The value reaches the provider. The gap is in what the CRD can express:

- Nothing says the field is write-only, or that a change to the Secret is applied only when the version field changes.
- Nothing ties the secret to its version field, because `AlsoRequires` never runs.

In the meantime we ship the field as upjet generates it, a sensitive field with a Secret reference plus a version field, and document the bump-the-version contract in our examples notes.

### How could Upjet help solve your problem?

We do not know which of these fits upjet best, or whether this is already planned:

1. Read `write_only` from the schema and carry it into the generated types.
2. Advertise `WriteOnlyAttributesAllowed` and call `ValidateResourceConfig` from the framework client, so attribute validators and the framework's own checks run.
3. Generate a CEL rule or field documentation that ties a write-only field to its companion version field, possibly alongside #756.
4. Document the current behavior for provider authors.

We are happy to test a change against the PostHog provider.
