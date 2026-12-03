#!/bin/sh
set -eu

root="$(cd "$(dirname "$0")/.." && pwd)"
cd "$root"

heavyweight="${HOME}/.agents/bin/agent-heavyweight"
echo "==> swift test"
if [ -x "$heavyweight" ]; then
  "$heavyweight" swift test
else
  swift test
fi

binary="$root/bin/sightloom"
if [ ! -x "$binary" ]; then
  echo "error: $binary is missing; run Scripts/build-plugin-binary.sh first" >&2
  exit 1
fi

echo "==> sightloom check-availability"
"$binary" check-availability

echo "==> MCP stdio smoke test (initialize, tools/list, extract_text)"
fixture="$root/Tests/Fixtures/ui-settings.png"
workdir="$(mktemp -d)"
requests="$workdir/requests.fifo"
responses="$workdir/responses.jsonl"
mkfifo "$requests"
"$binary" < "$requests" > "$responses" 2>/dev/null &
server=$!
exec 3> "$requests"

send() {
  printf '%s\n' "$1" >&3
}

# Cold model and Vision loads can take minutes on first run, so poll for each response instead of sleeping.
await_response() {
  attempts=0
  until grep -q "\"id\":$1," "$responses" 2>/dev/null; do
    attempts=$((attempts + 1))
    if [ "$attempts" -gt 240 ]; then
      echo "FAIL: no response for request id $1 after 240s" >&2
      exit 1
    fi
    sleep 1
  done
}

send '{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2025-06-18","capabilities":{},"clientInfo":{"name":"sightloom-verify","version":"1.0"}}}'
await_response 1
send '{"jsonrpc":"2.0","method":"notifications/initialized"}'
send '{"jsonrpc":"2.0","id":2,"method":"tools/list"}'
await_response 2
send "{\"jsonrpc\":\"2.0\",\"id\":3,\"method\":\"tools/call\",\"params\":{\"name\":\"extract_text\",\"arguments\":{\"path\":\"$fixture\",\"languages\":[\"en-US\"]}}}"
await_response 3
exec 3>&-
wait "$server" || true

expect() {
  if grep -q -- "$1" "$responses"; then
    echo "ok: $2"
  else
    echo "FAIL: $2" >&2
    cat "$responses" >&2
    rm -rf "$workdir"
    exit 1
  fi
}

expect '"id":1,' "initialize responded"
expect '"name":"describe_image"' "tools/list advertises tools"
expect 'Allow Notifications' "extract_text returned OCR text"
expect '"isError":false' "extract_text succeeded"

rm -rf "$workdir"

echo "==> plugin manifest JSON lint"
for f in .mcp.json mcp.json mcp_config.json plugin.json .antigravity-plugin/plugin.json .claude-plugin/plugin.json .devin-plugin/plugin.json .codex-plugin/plugin.json .agents/plugins/marketplace.json integrations/antigravity/mcp_config.snippet.json; do
  python3 -m json.tool "$f" >/dev/null
  echo "ok: $f"
done

echo "==> install.sh syntax"
sh -n Scripts/install.sh
bash -n Scripts/install.sh

echo "==> install.sh dry-run (all harnesses)"
Scripts/install.sh --dry-run --all

if command -v claude >/dev/null 2>&1; then
  echo "==> claude plugin validate"
  claude plugin validate .
else
  echo "==> claude CLI not found — skipping plugin validate"
fi

echo "All verification checks passed."
