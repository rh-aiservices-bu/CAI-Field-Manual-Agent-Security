# Example values: Hermes, the water-plant maintenance assistant.
#   source scripts/env.sh && source examples/hermes/env.sh
# Every value here is specific to the worked example. The scripts in scripts/
# read only the variables, never these names.
SANDBOX_NAME="${SANDBOX_NAME:-hermes}"
# TODO(owner): move both images to quay.io/rh-aiservices-bu before publishing.
# The personal-org tags are the only builds that carry the attested-identity
# token refresher (test3) and the 0.0.116 CLI (test1). See docs/backlog.md.
AGENT_IMAGE="${AGENT_IMAGE:-quay.io/rlundber/waterplant-hermes:test3}"
OPENSHELL_CLI_IMAGE="${OPENSHELL_CLI_IMAGE:-quay.io/rlundber/openshell-cli:test1}"
# The processes allowed through the sandbox's network doors: Hermes' interpreter
# (both names) and its entrypoint. Nothing else in the sandbox may use them.
AGENT_BINARIES="/usr/bin/python3 /usr/bin/python3.12 /usr/local/bin/hermes"
# Hermes' API server inside the sandbox; what `openshell service expose` publishes.
AGENT_PORT=8080
# The header that starts a fresh conversation per request (Hermes derives a
# session from an identical first message otherwise), and the directory name
# start-hermes reads the uploaded files from (/sandbox/<AGENT_FILES_DIR>).
AGENT_SESSION_HEADER=X-Hermes-Session-Id
AGENT_FILES_DIR=hermes
# The example's MCP servers (names are also the Service names and the
# MCPServerRegistration names) and the images behind them.
MCP_SERVERS="telemetry-mcp maintenance-mcp control-mcp"
MCP_IMAGE_REGISTRY="${MCP_IMAGE_REGISTRY:-quay.io/rh-aiservices-bu}"
MCP_IMAGE_TAG="${MCP_IMAGE_TAG:-latest}"
PLANT_API_IMAGE="${PLANT_API_IMAGE:-quay.io/rh-aiservices-bu/plant-api:0.2.0}"
UI_IMAGE="${UI_IMAGE:-quay.io/rh-aiservices-bu/waterplant-ui:0.2.1}"
export SANDBOX_NAME AGENT_IMAGE OPENSHELL_CLI_IMAGE AGENT_BINARIES AGENT_PORT AGENT_SESSION_HEADER AGENT_FILES_DIR MCP_SERVERS \
  MCP_IMAGE_REGISTRY MCP_IMAGE_TAG PLANT_API_IMAGE UI_IMAGE
AGENT_RESTART_CMD="${AGENT_RESTART_CMD:-start-hermes}"; export AGENT_RESTART_CMD
# Make the example's variables available to scripts/render.sh too.
ENV_SUBST_VARS="${ENV_SUBST_VARS:-} $(printf '${%s} ' SANDBOX_NAME AGENT_IMAGE OPENSHELL_CLI_IMAGE AGENT_BINARIES AGENT_PORT AGENT_SESSION_HEADER AGENT_FILES_DIR MCP_SERVERS MCP_IMAGE_REGISTRY MCP_IMAGE_TAG PLANT_API_IMAGE UI_IMAGE AGENT_RESTART_CMD)"
export ENV_SUBST_VARS
