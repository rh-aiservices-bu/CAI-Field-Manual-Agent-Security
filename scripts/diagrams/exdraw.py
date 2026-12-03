"""Shared Excalidraw drawing helper for the manual's generated diagrams.

Every gen_*.py in this directory builds a Doc, places boxes/frames/arrows/text,
and saves a .excalidraw file; render.sh then converts them to SVG under
assets/images/. Edit the generator, never the SVG. Deterministic (seeded) so a
regeneration with no code change produces an identical file.

Palette: one colour per plane, used consistently across the whole manual.
"""
import json
import random
from pathlib import Path

C = {
    "spire": ("#1971c2", "#d0ebff"),   # blue   - SPIRE / workload identity
    "k8s":   ("#495057", "#f1f3f5"),   # grey   - OpenShift / Kubernetes plumbing
    "kc":    ("#9c36b5", "#f3d9fa"),   # purple - Keycloak / user identity
    "os":    ("#2f9e44", "#d3f9d8"),   # green  - OpenShell (gateway, supervisor, sandbox)
    "gw":    ("#e8590c", "#ffe8cc"),   # orange - MCP Gateway / Authorino
    "ml":    ("#0b7285", "#c5f6fa"),   # teal   - MLflow / tracing
    "agent": ("#5f3dc4", "#e5dbff"),   # violet - the agent itself
    "bad":   ("#c92a2a", "#ffe3e3"),   # red    - blocked / dangerous / today
    "note":  ("#5c5f66", "#fff9db"),   # yellow sticky
    "plain": ("#1e1e1e", "transparent"),
}


class Doc:
    def __init__(self):
        self.els = []
        self.rng = random.Random(42)

    def _base(self, kind, x, y, w, h, stroke, bg, **kw):
        e = {
            "id": f"{kind[:2]}{len(self.els)}", "type": kind, "x": x, "y": y,
            "width": w, "height": h, "angle": 0, "strokeColor": stroke,
            "backgroundColor": bg, "fillStyle": "solid", "strokeWidth": 2,
            "strokeStyle": "solid", "roughness": 1, "opacity": 100,
            "groupIds": [], "frameId": None, "roundness": None,
            "seed": self.rng.randint(1, 2**31), "version": 1,
            "versionNonce": self.rng.randint(1, 2**31), "isDeleted": False,
            "boundElements": [], "updated": 1, "link": None, "locked": False,
        }
        e.update(kw)
        self.els.append(e)
        return e

    def text(self, x, y, s, size=16, color="#1e1e1e", align="left", w=None):
        lines = s.split("\n")
        width = w or max(len(l) for l in lines) * size * 0.55
        h = len(lines) * size * 1.25
        return self._base("text", x, y, width, h, color, "transparent",
                          text=s, originalText=s, fontSize=size, fontFamily=1,
                          textAlign=align, verticalAlign="top", containerId=None,
                          lineHeight=1.25, baseline=size)

    def box(self, x, y, w, h, label, kind="plain", size=16, shape="rectangle",
            dashed=False, sub=None):
        stroke, bg = C[kind]
        r = self._base(shape, x, y, w, h, stroke, bg,
                       roundness={"type": 3} if shape == "rectangle" else {"type": 2},
                       strokeStyle="dashed" if dashed else "solid")
        lines = label.split("\n")
        th = len(lines) * size * 1.25
        sub_h = len(sub.split("\n")) * 13 * 1.25 + 4 if sub else 0
        ty = y + (h - th - sub_h) / 2
        self.text(x + 6, ty, label, size, stroke if kind != "note" else "#1e1e1e", "center", w - 12)
        if sub:
            self.text(x + 6, ty + th + 4, sub, 13, "#5c5f66", "center", w - 12)
        return r

    def frame(self, x, y, w, h, title, kind="k8s", size=18):
        stroke, bg = C[kind]
        self._base("rectangle", x, y, w, h, stroke, "transparent",
                   strokeStyle="dashed", roundness={"type": 3}, strokeWidth=1)
        self.text(x + 12, y + 8, title, size, stroke)

    def arrow(self, x1, y1, x2, y2, label=None, color="#1e1e1e", dashed=False,
              both=False, lx=None, ly=None, size=14):
        self._base("arrow", x1, y1, abs(x2 - x1), abs(y2 - y1), color, "transparent",
                   points=[[0, 0], [x2 - x1, y2 - y1]], lastCommittedPoint=None,
                   startBinding=None, endBinding=None,
                   startArrowhead="arrow" if both else None, endArrowhead="arrow",
                   strokeStyle="dashed" if dashed else "solid", roundness={"type": 2})
        if label:
            self.text(lx if lx is not None else (x1 + x2) / 2 + 6,
                      ly if ly is not None else (y1 + y2) / 2 - 10, label, size, color)

    def save(self, path):
        data = {"type": "excalidraw", "version": 2, "source": "https://excalidraw.com",
                "elements": self.els, "appState": {"viewBackgroundColor": "#ffffff", "gridSize": None},
                "files": {}}
        Path(path).parent.mkdir(parents=True, exist_ok=True)
        Path(path).write_text(json.dumps(data, indent=1))
