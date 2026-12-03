# OpenShell: cached exchanged tokens keep a revoked role working until the cache or subject credential changes

**Project:** NVIDIA/OpenShell 0.0.116
**Status:** not yet filed

## Summary
The supervisor caches a token_grant result for `cache_ttl_seconds` (minimum 1, no "no cache"). A role revoked at the IdP therefore keeps working for the rest of the TTL, because the gateway downstream reads roles from the token it is handed. `provider update` on the subject credential drops the cache (revision is part of the key), which is the only immediate invalidation available.

## Expected
An explicit cache invalidation (`provider invalidate` or a `cache_ttl_seconds: 0`) that does not require re-writing the credential.

## Workaround
A watcher that polls the IdP for role changes and runs `provider update` on change.
