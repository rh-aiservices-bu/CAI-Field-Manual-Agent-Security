# OpenShell: a provider of the legacy `openai` type injects no credential into the sandbox

**Component:** OpenShell gateway and CLI 0.0.116.
**Status:** not yet filed.

## Summary

`openshell provider create --type openai --credential OPENAI_API_KEY=...` succeeds and the provider attaches to a sandbox without error, but inside the sandbox `OPENAI_API_KEY` is absent (not even a placeholder). A provider created from a profile that declares the endpoint host works. `provider update` cannot change a provider's type, so a provider created the legacy way must be deleted and recreated.

## Steps to reproduce

1. `openshell provider create --name m --type openai --credential OPENAI_API_KEY=x`
2. `openshell sandbox create --name t --from <image> --provider m --no-tty --detach`
3. `openshell sandbox exec --name t -- sh -c 'echo "${OPENAI_API_KEY:-empty}"'` -> `empty`

## Expected

Either the legacy type delivers the credential, or `provider create --type openai` is refused with a message pointing at profiles.

## Workaround

A profile naming the model host (`profiles/model-endpoint-profile.yaml.tmpl` in the manual), imported with `provider profile import`, and a provider of that type.

## Evidence

Measured on 0.0.116 with two throwaway sandboxes on the workshop clusters; the manual's `scripts/seed-model-provider.sh` detects and recreates a legacy-type provider. CAI Field Manual for Agent Security, chapter "The OpenShell Gateway", Issue 2.
