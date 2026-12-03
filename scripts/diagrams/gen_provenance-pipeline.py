"""Diagram - from the gateway's decision to a span inside the agent's trace
(content/agent-security/provenance/verified-actor.md)."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from exdraw import Doc, C
d = Doc()
d.text(40, 10, "The verified actor: written once where the token was checked, carried to MLflow", 24)
d.box(40, 120, 270, 120, "Authorino (AuthPolicy)", "gw", 17, sub="allows the tools/call and adds\nx-agent-actor:\n{subject: operator, agent: spiffe://...}")
d.arrow(310, 180, 400, 180, "x-agent-actor\nheader", C["gw"][0], lx=318, ly=142, size=12)
d.box(400, 120, 270, 120, "Envoy (the gateway)", "gw", 17, sub="AGENT-ACTOR access-log line\n+ one OTLP span tagged\nprovenance.actor/tool/server")
d.box(400, 320, 270, 80, "Pod stdout", "k8s", 16, sub="the durable record\n(x-request-id = per-call key)")
d.arrow(535, 240, 535, 320, "log line", C["k8s"][0], lx=545, ly=270, size=12)
d.box(740, 120, 270, 120, "Collector", "ml", 17, sub="keeps only tools/call spans\nthat carry an actor; promotes\nthe tags to resource attributes")
d.arrow(670, 180, 740, 180, "OTLP span", C["ml"][0], lx=672, ly=150, size=12)
d.box(740, 320, 270, 100, "Stitcher (same pod)", "ml", 17, sub="finds the agent's trace by time,\nfiles the span under its tool span")
d.arrow(875, 240, 875, 320, None, C["ml"][0])
d.box(1100, 120, 300, 300, "MLflow", "ml", 18, sub="one trace per turn:\n\nllm.<model>\n  tool.mcp_gateway_telemetry_get_pump_status\n    gateway verified: get_pump_status\n      provenance.actor = operator + sandbox\n\ntag provenance.actor on the trace")
d.arrow(1010, 370, 1100, 330, "span", C["ml"][0], lx=1040, ly=368, size=12)
d.box(40, 320, 270, 80, "Agent (hermes_otel)", "agent", 16, sub="its own spans, via the relay")
d.arrow(310, 360, 1100, 200, "the agent's trace (tracing chapter)", C["agent"][0], dashed=True, lx=560, ly=250, size=12)
d.save(sys.argv[1])
