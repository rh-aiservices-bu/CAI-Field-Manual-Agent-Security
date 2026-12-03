# The realm

`realm-import.yaml.tmpl` is rendered and applied by `scripts/realm-apply.sh <tools.tsv>`.
The tools file (one `server<TAB>tool` per line; the example's is
`examples/hermes/tools.tsv`) drives the per-server clients, roles, the operator's
grants and the scope mappings. Passwords come from `KC_REALM_ADMIN_PASSWORD` and
`OPERATOR_PASSWORD` in the environment and are never written to disk.

Scripts: `scripts/kc-token.sh` (password grant), `scripts/decode-jwt.sh`.
