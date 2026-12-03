#!/usr/bin/env bash
# Regenerate every diagram: gen_*.py -> diagrams/*.excalidraw -> assets/images/*.svg
# Run from the repository root:  scripts/diagrams/render.sh
set -euo pipefail
cd "$(dirname "$0")/../.."
mkdir -p diagrams assets/images
for g in scripts/diagrams/gen_*.py; do
  name=$(basename "$g" .py); name=${name#gen_}; name=${name//_/-}
  python3 -I "$g" "diagrams/${name}.excalidraw"
  echo "generated diagrams/${name}.excalidraw"
done
python3 -I scripts/diagrams/excalidraw_to_svg.py diagrams/*.excalidraw assets/images
