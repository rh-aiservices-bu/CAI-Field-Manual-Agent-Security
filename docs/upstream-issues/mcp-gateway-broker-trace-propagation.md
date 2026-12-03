# MCP Gateway broker: no trace-context propagation, and x-mcp-toolname stamped on protocol requests

**Project:** Kuadrant/mcp-gateway 0.7.1. Related: #575 "[Router] Trace Context Propagation in MCP" (closed; the broker hop was descoped)
**Status:** second half not yet filed

## Summary
1. Headers injected on the public `mcp` hop (traceparent or a custom correlation id) are absent on the internal `mcps` hop: the broker opens its own session to the MCP server and forwards no unknown headers, and the image carries no HTTP instrumentation. Gateway spans therefore cannot join the client's trace.
2. The broker stamps `x-mcp-toolname` on all three requests of the session it opens per call (`initialize`, `notifications/initialized`, `tools/call`), so a per-tool policy or log sees one call three times unless it also checks `x-mcp-method`.

## Expected
Propagate W3C trace context across the broker hop; set `x-mcp-toolname` only on `tools/call`.

## Workaround
Join afterwards by time (stitcher); filter on `x-mcp-method == tools/call`.
