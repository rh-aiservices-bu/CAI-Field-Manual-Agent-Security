# Kuadrant wasm-shim: unsupported OkHttpResponse fields fail the request instead of being ignored

**Project:** Kuadrant/wasm-shim 0.14.x (RHCL 1.4.3)
**Status:** not yet filed

## Summary
When an AuthPolicy's `response.success` carries anything the legacy actionSet translation does not support (`response_headers_to_add`, `headers_to_remove`, `query_parameters_to_set/remove`), the shim logs `Unsupported field in OkHttpResponse` and fails the request closed. `headers` is supported and lands on the upstream request.

## Expected
Either support for the fields, a validation error at policy time, or ignoring them with a warning.

## Workaround
Use only `response.success.headers`.
