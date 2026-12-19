#!/usr/bin/env bats
# SPDX-FileCopyrightText: 2026 The provider-upjet-posthog authors
#
# SPDX-License-Identifier: MPL-2.0

load helpers

setup() {
  real_go=$(command -v go)
  setup_stubs
  stub go "case \"\$1 \$2\" in
  'mod tidy') ;;
  'mod download') echo '{\"GoMod\": \"$BATS_TEST_TMPDIR/upstream.mod\"}' ;;
  *) exec '$real_go' \"\$@\" ;;
esac"
  export GOTOOLCHAIN=local
  cd "$BATS_TEST_TMPDIR"
  printf 'module example.com/provider\n\ngo 1.27.0\n' > go.mod
  printf 'export TERRAFORM_PROVIDER_VERSION ?= 1.0.1\nexport TERRAFORM_PROVIDER_REF ?= v1.0.1\n' > Makefile
  printf '  package: xpkg.upbound.io/cliftonz/provider-upjet-posthog:v1.0.1\nIMG=xpkg.upbound.io/cliftonz/provider-upjet-posthog:v1.0.1\n' > README.md
  mkdir examples
  printf '  package: ghcr.io/cliftonz/provider-upjet-posthog:v1.0.1\n' > examples/install.yaml
}

@test "sets the go.mod and Makefile pins and keeps our go directive when upstream's is not higher and runs go mod tidy" {
  printf 'module github.com/posthog/terraform-provider\n\ngo 1.26.5\n' > upstream.mod
  run "$ROOT/hack/bump.sh" 1.0.2
  [ "$status" -eq 0 ]
  [ "$(go mod edit -json | jq -r .Go)" = 1.27.0 ]
  [ "$(go mod edit -json | jq -r '.Require[0] | "\(.Path)@\(.Version)"')" = github.com/posthog/terraform-provider@v1.0.2 ]
  [ "$(go mod edit -json | jq -r .Replace)" = null ]
  [ "$(cat Makefile)" = "$(printf 'export TERRAFORM_PROVIDER_VERSION ?= 1.0.2\nexport TERRAFORM_PROVIDER_REF ?= v1.0.2')" ]
  grep -qxF "go mod tidy" "$CALLS"
}

@test "rewrites the image pins in README.md and examples/install.yaml" {
  printf 'module github.com/posthog/terraform-provider\n\ngo 1.26.5\n' > upstream.mod
  run "$ROOT/hack/bump.sh" 1.0.2
  [ "$status" -eq 0 ]
  [ "$(cat README.md)" = "$(printf '  package: xpkg.upbound.io/cliftonz/provider-upjet-posthog:v1.0.2\nIMG=xpkg.upbound.io/cliftonz/provider-upjet-posthog:v1.0.2')" ]
  [ "$(cat examples/install.yaml)" = '  package: ghcr.io/cliftonz/provider-upjet-posthog:v1.0.2' ]
}

@test "replaces an image pin together with its prerelease suffix" {
  printf 'module github.com/posthog/terraform-provider\n\ngo 1.26.5\n' > upstream.mod
  printf '  package: xpkg.upbound.io/cliftonz/provider-upjet-posthog:v1.0.1-rc1\n' > README.md
  printf '  package: ghcr.io/cliftonz/provider-upjet-posthog:v1.0.1-beta.2\n' > examples/install.yaml
  run "$ROOT/hack/bump.sh" 1.0.2
  [ "$status" -eq 0 ]
  [ "$(cat README.md)" = '  package: xpkg.upbound.io/cliftonz/provider-upjet-posthog:v1.0.2' ]
  [ "$(cat examples/install.yaml)" = '  package: ghcr.io/cliftonz/provider-upjet-posthog:v1.0.2' ]
}

@test "raises our go directive to upstream's when it is higher" {
  printf 'module github.com/posthog/terraform-provider\n\ngo 1.27.3\n' > upstream.mod
  run "$ROOT/hack/bump.sh" 1.0.2
  [ "$status" -eq 0 ]
  [ "$(go mod edit -json | jq -r .Go)" = 1.27.3 ]
}
