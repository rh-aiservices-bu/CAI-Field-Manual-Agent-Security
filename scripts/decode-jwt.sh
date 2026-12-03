#!/usr/bin/env bash
# decode-jwt.sh - print a JWT's header and payload as JSON, no verification.
#   scripts/decode-jwt.sh "$TOKEN"      or      echo "$TOKEN" | scripts/decode-jwt.sh
set -euo pipefail
TOK="${1:-$(cat)}"
python3 - "$TOK" <<'PY'
import sys, json, base64, datetime
tok = sys.argv[1].strip()
def part(s):
    s += "=" * (-len(s) % 4); return json.loads(base64.urlsafe_b64decode(s))
h, p = tok.split(".")[0:2]
hd, pl = part(h), part(p)
print("header:", json.dumps(hd))
for k in ("exp", "iat", "nbf"):
    if k in pl: pl[k] = "%d (%s)" % (pl[k], datetime.datetime.fromtimestamp(pl[k], datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"))
print(json.dumps(pl, indent=2, sort_keys=True))
PY
