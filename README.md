<p align="center"><img src="extensions/icons/icon.svg" alt="provider-posthog icon" width="200"></p>

# Provider PostHog

`provider-posthog` is a Crossplane v2 provider, generated with
[upjet](https://github.com/crossplane/upjet), that manages PostHog
configuration as namespaced managed resources. It embeds the PostHog
Terraform provider and covers all 26 of its resources.

## Install

```yaml
apiVersion: pkg.crossplane.io/v1
kind: Provider
metadata:
  name: provider-posthog
spec:
  package: xpkg.upbound.io/cliftonz/provider-upjet-posthog:v1.0.28
```

The same package is also published to GitHub Packages as
`ghcr.io/cliftonz/provider-upjet-posthog`.

### Scale to zero until activated

Scale to zero needs Crossplane 2.5.0 or later; on older Crossplane the
provider installs and runs normally. It declares the `SafeStart` capability,
so Crossplane keeps its Deployment at 0 replicas until one of its
ManagedResourceDefinitions is active. The Crossplane Helm chart activates everything by default; to keep the
provider scaled to zero, install Crossplane with
`provider.defaultActivations: []`, or delete the policy it created with
`kubectl delete managedresourceactivationpolicy default`. Either works only
before the provider is first activated, because activation is one way.
Until a policy activates a PostHog kind, the ProviderRevision's
`RuntimeActive` condition is `False` with reason `AwaitingActivation`. To
start the provider, apply:

```yaml
apiVersion: apiextensions.crossplane.io/v1alpha1
kind: ManagedResourceActivationPolicy
metadata:
  name: provider-posthog
spec:
  activate:
    - "*.posthog.m.clifton.quest"
```

## Verify

Both registries carry keyless cosign signatures on the index and each
platform image, an SPDX SBOM attestation per platform and merged on the
index, and a SLSA provenance attestation on the index and each platform
image.

```sh
IMG=xpkg.upbound.io/cliftonz/provider-upjet-posthog:v1.0.28
ID='^https://github\.com/Cliftonz/provider-upjet-posthog/\.github/workflows/publish-provider-package\.yml@'
ISSUER=https://token.actions.githubusercontent.com

cosign verify --certificate-identity-regexp "$ID" --certificate-oidc-issuer "$ISSUER" "$IMG"
cosign verify-attestation --type spdxjson --certificate-identity-regexp "$ID" --certificate-oidc-issuer "$ISSUER" "$IMG"
cosign verify-attestation --type slsaprovenance1 --certificate-identity-regexp "$ID" --certificate-oidc-issuer "$ISSUER" "$IMG"
```

To have Crossplane refuse images lacking the signature, SBOM or provenance,
start it with `--enable-signature-verification` and apply:

```yaml
apiVersion: pkg.crossplane.io/v1beta1
kind: ImageConfig
metadata:
  name: provider-posthog-signature
spec:
  matchImages:
    - prefix: xpkg.upbound.io/cliftonz/provider-upjet-posthog
    - prefix: ghcr.io/cliftonz/provider-upjet-posthog
  verification:
    provider: Cosign
    cosign:
      authorities:
        - name: github-actions
          keyless:
            identities:
              - issuer: https://token.actions.githubusercontent.com
                subjectRegExp: ^https://github\.com/Cliftonz/provider-upjet-posthog/\.github/workflows/publish-provider-package\.yml@
          attestations:
            - name: sbom
              predicateType: https://spdx.dev/Document
            - name: provenance
              predicateType: https://slsa.dev/provenance/v1
```

Upbound Marketplace fills its vulnerability and SBOM tabs only for Official
packages, so verify this one with cosign directly.

## Configure

```yaml
apiVersion: v1
kind: Secret
metadata:
  name: posthog-creds
  namespace: team-a
stringData:
  credentials: |
    {"api_key": "phx_...", "host": "https://us.posthog.com",
     "organization_id": "00000000-0000-0000-0000-000000000000", "project_id": "12345"}
---
apiVersion: posthog.m.clifton.quest/v1beta1
kind: ProviderConfig
metadata:
  name: default
  namespace: team-a
spec:
  credentials:
    source: Secret
    secretRef:
      name: posthog-creds
      namespace: team-a
      key: credentials
```

A `ProviderConfig` always reads the Secret from its own namespace;
`secretRef.namespace` is required by the CRD. A `ClusterProviderConfig`
reads it from `secretRef.namespace`.

## More

- [SPEC.md](SPEC.md): design, API groups and kinds, credentials, release process
- [examples/namespaced](examples/namespaced): example manifests
- [test/harness](test/harness): local PostHog for end-to-end tests
- [docs/testing.md](docs/testing.md): every check, the command that runs it, and where it runs automatically

## Upstream

The provider embeds `github.com/PostHog/terraform-provider-posthog` directly,
importing its public `pkg/provider` package.

## License

[MPL-2.0](LICENSE)
