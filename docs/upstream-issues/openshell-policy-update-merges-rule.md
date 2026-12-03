# OpenShell: `policy update --add-endpoint` with an existing `--rule-name` merges into the rule

**Component:** OpenShell CLI and gateway 0.0.116.
**Status:** not yet filed. Possibly intended; the gap is in the documentation.

## Summary

Running `openshell policy update <sandbox> --rule-name R --add-endpoint H:P:... --binary A` after an earlier run that used `--binary B` leaves rule `R` with binaries `A` and `B`. The command reads as "set this rule" but behaves as "add to this rule". There is no `--remove-binary`; the only way to drop an entry is `--remove-rule R` and re-add.

## Steps to reproduce

```
openshell policy update s --rule-name r --add-endpoint example.com:443:full:rest:enforce --binary /usr/bin/a --wait
openshell policy update s --rule-name r --add-endpoint example.com:443:full:rest:enforce --binary /usr/bin/b --wait
openshell policy get s --full -o json | jq '.policy.network_policies.r.binaries'
```

-> both `/usr/bin/a` and `/usr/bin/b`.

## Expected

Documentation stating that re-using a rule name merges, and ideally a `--replace-rule` or `--remove-binary` option.

## Workaround

`--remove-rule <name> --wait`, then add again.

## Evidence

Reproduced on ttb76, 2026-12-02 (`docs/validation/ttb76/04-sandbox-the-agent.md`). CAI Field Manual for Agent Security, chapter "Sandbox the Agent", Issue 1.
