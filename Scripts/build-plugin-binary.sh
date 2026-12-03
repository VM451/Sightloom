#!/bin/sh
set -eu

configuration="${1:-release}"
echo "Building sightloom ($configuration)..."
heavyweight="${HOME}/.agents/bin/agent-heavyweight"
if [ -x "$heavyweight" ]; then
  "$heavyweight" swift build -c "$configuration" --product sightloom
else
  swift build -c "$configuration" --product sightloom
fi
bin_path="$(swift build -c "$configuration" --show-bin-path)"
mkdir -p bin
cp "$bin_path/sightloom" bin/sightloom.tmp && chmod +x bin/sightloom.tmp && mv -f bin/sightloom.tmp bin/sightloom
echo "Copied $bin_path/sightloom to bin/sightloom"
ls -lh bin/sightloom
