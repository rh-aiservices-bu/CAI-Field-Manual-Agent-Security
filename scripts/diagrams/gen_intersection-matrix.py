"""Diagram - the four cases the gate decides once it asks two questions
(content/agent-security/agent-identity/enforce-intersection.md)."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from exdraw import Doc, C
d = Doc()
d.text(40, 10, "Two questions, four cases: only one passes", 24)
d.text(330, 70, "caller IS the agent\n(azp = sandbox SPIFFE ID)", 15, C["spire"][0], "center", 320)
d.text(680, 70, "caller is NOT the agent\n(any other azp, or none)", 15, C["bad"][0], "center", 320)
d.text(40, 150, "operator HOLDS\nthe tool role", 15, C["kc"][0], "left", 260)
d.text(40, 300, "operator LACKS\nthe tool role", 15, C["kc"][0], "left", 260)
d.box(330, 130, 320, 120, "200", "os", 26, sub="case 1: the agent, acting for an operator\nwho may use the tool")
d.box(680, 130, 320, 120, "403", "bad", 26, sub="case 2: the operator's own token,\nall 18 roles - still refused")
d.box(330, 280, 320, 120, "403", "bad", 26, sub="case 3: the agent, after the role\nwas revoked (role watch re-stamps)")
d.box(680, 280, 320, 120, "403", "bad", 26, sub="nobody and nothing")
d.box(1040, 130, 300, 270, "Where each answer comes from\n\nrole: resource_access in the token,\ncomputed by Keycloak as the operator's\nroles intersected with the agent's\ndelegable set\n\nagent: azp in the token, set by the\nclient that signed the final exchange", "note", 13)
d.save(sys.argv[1])
