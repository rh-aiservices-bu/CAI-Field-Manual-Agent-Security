"""Diagram - anatomy of a JWT-SVID (reference/jwt-svid-anatomy)."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from exdraw import Doc, C

d = Doc()
d.text(40, 10, "Anatomy of a JWT-SVID", 26)
d.box(40, 70, 1100, 60, "eyJhbGciOiJSUzI1NiIsImtpZCI6Ii4uLiJ9 . eyJzdWIiOiJzcGlmZmU6Ly8uLi4ifQ . c2lnbmF0dXJl",
      "plain", 15)
d.box(40, 170, 300, 220, "HEADER\n\nalg: RS256\nkid: NQu5anYh...\ntyp: JWT", "gw", 17)
d.box(380, 170, 460, 220, "PAYLOAD\n\nsub: spiffe://agentops.lab/ns/agentsec-agentops/\n     sa/agentsec-openshell-sandbox\naud: [the realm issuer URL]\nexp: iat + 5m\niss: https://spire-oidc.<apps domain>", "spire", 15)
d.box(880, 170, 260, 220, "SIGNATURE\n\nSPIRE Server\nJWT key\n(public half in the JWKS)", "kc", 16)
notes = [(40, "kid -> pick the key\nin the JWKS"),
         (380, "sub = WHO (picked by SPIRE)\naud = FOR WHOM (picked by the caller)\nexp = 5 minutes, then useless"),
         (880, "verify with\n/.well-known -> jwks_uri")]
for x, t in notes:
    d.box(x, 430, 300 if x != 380 else 460, 100, t, "note", 15)
d.box(40, 570, 1100, 90, "NOT inside: roles, scopes, username, azp, jti. A JWT-SVID says WHICH SOFTWARE this is,\nnot what it may do. Permissions come from Keycloak and Authorino.", "bad", 16)
d.save(sys.argv[1])
