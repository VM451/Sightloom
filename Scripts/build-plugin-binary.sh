#!/bin/sh
set -eu

configuration="${1:-release}"
echo "Building sightloom ($configuration)..."
if [ -x /Users/nitiptc/.agents/bin/agent-heavyweight ]; then
  /Users/nitiptc/.agents/bin/agent-heavyweight swift build -c "$configuration" --product sightloom
else
  swift build -c "$configuration" --product sightloom
fi
bin_path="$(swift build -c "$configuration" --show-bin-path)"
mkdir -p bin
cp "$bin_path/sightloom" bin/sightloom
chmod +x bin/sightloom
echo "Copied $bin_path/sightloom to bin/sightloom"
ls -lh bin/sightloom
