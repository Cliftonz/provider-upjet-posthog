> Filed: not yet. Target: crossplane/upjet, Feature Request template (label `enhancement`).
>
> Duplicate check on 2026-12-17: open and closed issues and PRs searched for "write-only", "write_only", "WriteOnly", and "ephemeral"; no match. Closest: #756 (CEL rules for RequiredWith, ExactlyOneOf, ConflictsWith). Code search of upjet main at cfb9bfc finds no write-only handling and `ValidateResourceConfig` only in a test mock. References checked against upjet v2.5.1 and main at cfb9bfc, terraform-json v0.27.2, terraform-plugin-framework v1.19.0, terraform-plugin-sdk v2.40.0, and terraform-provider-posthog v1.1.13. CONTRIBUTING.md has no AI disclosure policy.

**Title:** Represent Terraform write-only attributes in generated resources

### What problem are you facing?

We maintain a Crossplane provider for PostHog, [Cliftonz/provider-upjet-posthog](https://github.com/Cliftonz/provider-upjet-posthog), generated with upjet from the [PostHog Terraform provider](https://github.com/PostHog/terraform-provider-posthog) and running it in-process (no-fork, terraform-plugin-framework).

Terraform 1.11 added write-only attributes. A framework provider marks one with `WriteOnly: true`, and the JSON schema carries it as `write_only` (`SchemaAttribute.WriteOnly` in terraform-json v0.27.2, `schemas.go` line 245). The value is read from config only and is never stored in plan or state.

PostHog provider v1.1.13 adds one on `posthog_workflow` (`pkg/resource/workflow.go`, lines 180 to 199):

- `sensitive_inputs_wo` is `Optional`, `Sensitive` and `WriteOnly`, with `stringvalidator.AlsoRequires(path.MatchRoot("sensitive_inputs_wo_version"))`.
- `sensitive_inputs_wo_version` is an `Optional` Int64 with the matching `AlsoRequires`.
- The value is sent when the workflow is created and when `sensitive_inputs_wo_version` changes. A change to the secret alone is not applied.

As far as we can tell from the code, upjet does not read `write_only` anywhere:

- `tfJSONAttributeToV2Schema` in `pkg/types/conversion/tfjson/tfjson.go` (lines 83 to 96) copies `Optional`, `Required`, `Computed`, `Deprecated` and `Sensitive` and drops `WriteOnly`; `tfJSONNestedAttributeTypeToV2Schema` (line 98 on) does the same. The SDK v2 `schema.Schema` it converts to has a `WriteOnly` field (terraform-plugin-sdk v2.40.0, `helper/schema/schema.go` line 425). So a write-only attribute generates as an ordinary sensitive field with a `SecretRef`.
- The framework client in `pkg/controller/external_tfpluginfw.go` calls `PlanResourceChange`, `ApplyResourceChange` and `ReadResource`, but never `ValidateResourceConfig`. The framework's "WriteOnly Attribute Not Allowed" check (`internal/fwserver/attribute_validation.go`, lines 155 to 161, gated on `ClientCapabilities.WriteOnlyAttributesAllowed`) runs only there, and so do attribute validators such as `AlsoRequires`.

The framework nulls write-only values in the planned and new state (`NullifyWriteOnlyAttributes` in `server_planresourcechange.go`, `server_createresource.go`, `server_updateresource.go` and `server_readresource.go`). From reading the code, we expect the value to reach the provider through `Config` and not to cause a lasting diff. We have not run it yet. The gap is in what the CRD can express:

- Nothing says the field is write-only, or that a change to the Secret is applied only when the version field changes.
- Nothing ties the secret to its version field, because `AlsoRequires` never runs.

### How could Upjet help solve your problem?

We do not know which of these fits upjet best, or whether this is already planned:

1. Read `write_only` from the schema and carry it into the generated types.
2. Advertise `WriteOnlyAttributesAllowed` and call `ValidateResourceConfig` from the framework client, so attribute validators and the framework's own checks run.
3. Generate a CEL rule or field documentation that ties a write-only field to its companion version field, possibly alongside #756.
4. Document the current behavior for provider authors.

We are happy to test a change against the PostHog provider.
