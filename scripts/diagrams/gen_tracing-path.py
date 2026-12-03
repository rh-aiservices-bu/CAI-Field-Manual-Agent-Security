"""Diagram - the agent's traces leave the box through a relay
(content/agent-security/sandbox/trace-the-agent.md)."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from exdraw import Doc, C

d = Doc()
d.text(40, 10, "Why the agent's spans take a detour: the box trusts public certificate authorities only", 24)

d.frame(40, 90, 420, 250, "Sandbox pod", "os", 17)
d.box(70, 150, 170, 100, "Agent", "agent", 18, sub="tracing plugin\nemits OTLP spans")
d.box(270, 150, 160, 100, "Supervisor", "os", 16, sub="egress proxy\nre-originates TLS")
d.arrow(240, 200, 270, 200, None, C["agent"][0])
d.text(60, 275, "policy rule mlflow_tracing: mlflow-relay:8788, plain HTTP", 13, C["os"][0])

d.box(600, 140, 220, 120, "mlflow-relay", "ml", 18, sub="nginx in the namespace\nHTTP in, HTTPS out,\nverifies the service CA")
d.arrow(430, 200, 600, 200, "http://mlflow-relay:8788\n/v1/traces", C["os"][0], lx=440, ly=160, size=12)

d.box(940, 140, 240, 120, "MLflow", "ml", 18, sub="RHOAI, port 8443\ncertificate from the\nOpenShift service CA")
d.arrow(820, 200, 940, 200, "https, token for the\nagent-tracing\nServiceAccount", C["ml"][0], lx=826, ly=232, size=12)

d.box(600, 380, 580, 90, "The direct route fails", "bad", 15,
      sub="proxy allows mlflow:8443 (policy), then NET:FAIL:\nits trust store has 147 public roots and no service CA")
d.arrow(430, 240, 600, 400, None, C["bad"][0], dashed=True)

d.box(940, 290, 240, 70, "One trace per turn", "note", 14, sub="llm and tool.* spans under one root")
d.save(sys.argv[1])
