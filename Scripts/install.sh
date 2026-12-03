#!/bin/sh
# Sightloom universal installer.
#
# Registers the Sightloom MCP server (bin/sightloom serve) and its skill /
# instruction snippets with supported agent harnesses on macOS:
#   devin, claude, codex, antigravity
#
# Idempotent and non-destructive: JSON configs are merged key-by-key,
# TOML/Markdown additions live inside managed marker blocks, and nothing
# outside sightloom-namespaced entries is ever overwritten.
#
# Usage:
#   Scripts/install.sh [--harness NAME]... [--all] [--dry-run]
#                      [--project DIR] [--uninstall]
set -eu

REPO_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
INTEGRATIONS="$REPO_ROOT/integrations"
SKILL_SRC="$REPO_ROOT/skills/sightloom/SKILL.md"
BIN_SRC="$REPO_ROOT/bin/sightloom"
BIN_DEST="$HOME/.local/bin/sightloom"

ALL_HARNESSES="devin claude codex antigravity"
MCP_FRAG='{"command": "__SIGHTLOOM_BIN__", "args": ["serve"]}'

DRY_RUN=0
UNINSTALL=0
INSTALL_ALL=0
PROJECT_DIR=""
HARNESS_ARGS=""

usage() {
  cat <<'EOF'
Usage: Scripts/install.sh [--harness NAME]... [--all] [--dry-run] [--project DIR] [--uninstall]

Installs the Sightloom MCP server and skill instructions into supported
agent harnesses. macOS only (Apple Silicon + Apple Intelligence).

Harnesses: devin, claude, codex, antigravity

Options:
  --harness NAME   Target one harness (repeatable, comma-separated ok)
  --all            Attempt every harness, printing skip reasons
  (default)        Auto-detect installed harnesses and install into each
  --project DIR    Also write project-level config/rules under DIR
                   (antigravity: DIR/.agents; codex: DIR/AGENTS.md)
  --dry-run        Print every action without writing anything
  --uninstall      Remove Sightloom entries instead of installing
  -h, --help       Show this help

With no flags, only harnesses detected on this machine (CLI on PATH,
config directory, or app bundle) are installed into. An explicitly named
harness with no trace on this machine is skipped with a reason.
EOF
}

while [ $# -gt 0 ]; do
  case "$1" in
    --harness)
      [ $# -ge 2 ] || { echo "error: --harness needs a name" >&2; exit 2; }
      HARNESS_ARGS="$HARNESS_ARGS $(printf '%s' "$2" | tr ',' ' ')"
      shift 2 ;;
    --harness=*)
      HARNESS_ARGS="$HARNESS_ARGS $(printf '%s' "${1#--harness=}" | tr ',' ' ')"
      shift ;;
    --all) INSTALL_ALL=1; shift ;;
    --dry-run) DRY_RUN=1; shift ;;
    --project)
      [ $# -ge 2 ] || { echo "error: --project needs a directory" >&2; exit 2; }
      PROJECT_DIR="$2"; shift 2 ;;
    --project=*)
      PROJECT_DIR="${1#--project=}"; shift ;;
    --uninstall) UNINSTALL=1; shift ;;
    -h|--help) usage; exit 0 ;;
    *) echo "error: unknown option: $1" >&2; usage >&2; exit 2 ;;
  esac
done

# ---- validation -----------------------------------------------------------

for h in $HARNESS_ARGS; do
  case " $ALL_HARNESSES " in
    *" $h "*) ;;
    *) echo "error: unknown harness '$h' (expected one of: $ALL_HARNESSES)" >&2; exit 2 ;;
  esac
done

if [ "$INSTALL_ALL" = "1" ] && [ -n "$HARNESS_ARGS" ]; then
  echo "error: --all and --harness are mutually exclusive" >&2
  exit 2
fi

if [ -n "$PROJECT_DIR" ]; then
  if [ ! -d "$PROJECT_DIR" ]; then
    echo "error: --project directory does not exist: $PROJECT_DIR" >&2
    exit 2
  fi
  PROJECT_DIR=$(CDPATH= cd -- "$PROJECT_DIR" && pwd)
fi

if [ "$(uname -s)" != "Darwin" ]; then
  if [ "$DRY_RUN" = "1" ]; then
    echo "warning: not macOS — showing dry-run plan only" >&2
  else
    echo "error: Sightloom supports macOS only (Apple Silicon + Apple Intelligence)" >&2
    exit 1
  fi
fi

: "${HOME:?HOME is not set}"
command -v python3 >/dev/null 2>&1 || {
  echo "error: python3 is required for config merging" >&2
  exit 1
}
[ -f "$SKILL_SRC" ] || {
  echo "error: missing $SKILL_SRC — run from a Sightloom checkout" >&2
  exit 1
}
PYTHON=python3

# ---- embedded python helper ----------------------------------------------

PYHELPER=$(mktemp "${TMPDIR:-/tmp}/sightloom-helper.XXXXXX")
RESULTS=$(mktemp "${TMPDIR:-/tmp}/sightloom-results.XXXXXX")
trap 'rm -f "$PYHELPER" "$RESULTS"' EXIT HUP INT TERM

cat > "$PYHELPER" <<'PYEOF'
import json
import os
import re
import sys

MD_START = "<!-- sightloom:start -->"
MD_END = "<!-- sightloom:end -->"
TOML_START = "# sightloom:start"
TOML_END = "# sightloom:end"


def finish(status):
    print(status)
    sys.exit(0)


def fail(msg):
    print("error: " + msg, file=sys.stderr)
    sys.exit(3)


def read_text(path):
    try:
        with open(path, "r", encoding="utf-8") as fh:
            return fh.read()
    except FileNotFoundError:
        return None
    except (OSError, UnicodeDecodeError) as exc:
        fail("cannot read %s: %s" % (path, exc))


def write_atomic(path, content):
    parent = os.path.dirname(path) or "."
    os.makedirs(parent, exist_ok=True)
    tmp = path + ".sightloom.tmp"
    mode = None
    try:
        mode = os.stat(path).st_mode & 0o777
    except OSError:
        pass
    with open(tmp, "w", encoding="utf-8") as fh:
        fh.write(content)
    if mode is not None:
        os.chmod(tmp, mode)
    os.replace(tmp, path)


def load_json(path):
    text = read_text(path)
    if text is None or not text.strip():
        return {}
    try:
        data = json.loads(text)
    except ValueError as exc:
        fail("%s is not valid JSON: %s" % (path, exc))
    if not isinstance(data, dict):
        fail("%s top level is not a JSON object" % path)
    return data


# --- JSON (antigravity mcp_config.json) ---

def json_merge(path, binpath):
    fragment_raw = sys.stdin.read()
    fragment_raw = fragment_raw.replace("__SIGHTLOOM_BIN__", binpath)
    try:
        fragment = json.loads(fragment_raw)
    except ValueError as exc:
        fail("bad fragment JSON: %s" % exc)
    data = load_json(path)
    servers = data.get("mcpServers")
    if not isinstance(servers, dict):
        servers = {}
        data["mcpServers"] = servers
    if servers.get("sightloom") == fragment:
        finish("unchanged")
    servers["sightloom"] = fragment
    write_atomic(path, json.dumps(data, indent=2, ensure_ascii=False) + "\n")
    finish("merged")


def json_remove(path):
    data = load_json(path)
    servers = data.get("mcpServers")
    if not isinstance(servers, dict) or "sightloom" not in servers:
        finish("absent")
    del servers["sightloom"]
    write_atomic(path, json.dumps(data, indent=2, ensure_ascii=False) + "\n")
    finish("removed")


# --- TOML (codex config.toml) ---

def _toml_parts(header):
    inner = header.strip().lstrip("[").rstrip("]").strip()
    return [p.strip().strip('"').strip("'") for p in inner.split(".")]


def _is_sightloom_header(header):
    parts = _toml_parts(header)
    return len(parts) >= 2 and parts[0] == "mcp_servers" and parts[1] == "sightloom"


def toml_present(text):
    if TOML_START in text:
        return True
    in_mcp_servers = False
    for line in text.splitlines():
        s = line.strip()
        if not s or s.startswith("#"):
            continue
        if s.startswith("["):
            if _is_sightloom_header(s):
                return True
            in_mcp_servers = _toml_parts(s) == ["mcp_servers"]
            continue
        if in_mcp_servers and re.match(r"^sightloom\s*=", s):
            return True
    return False


def toml_ensure(path, snippet_path, binpath):
    text = read_text(path)
    if text is None:
        text = ""
    if toml_present(text):
        finish("present")
    snippet = read_text(snippet_path)
    if snippet is None:
        fail("missing snippet %s" % snippet_path)
    block = snippet.replace("__SIGHTLOOM_BIN__", binpath)
    if not block.endswith("\n"):
        block += "\n"
    new = text
    if new and not new.endswith("\n"):
        new += "\n"
    if new and not new.endswith("\n\n"):
        new += "\n"
    new += block
    write_atomic(path, new)
    finish("appended")


def toml_remove(path):
    text = read_text(path)
    if text is None:
        finish("absent")
    lines = text.splitlines(keepends=True)

    # 1) installer-managed marked block
    start = end = None
    for idx, line in enumerate(lines):
        if start is None and TOML_START in line:
            start = idx
        elif start is not None and TOML_END in line:
            end = idx
            break
    if start is not None and end is not None:
        del lines[start:end + 1]
        write_atomic(path, "".join(lines))
        finish("removed")

    # 2) unmarked [mcp_servers.sightloom...] table (+ subtables)
    start = None
    for idx, line in enumerate(lines):
        s = line.strip()
        if s.startswith("[") and _is_sightloom_header(s):
            start = idx
            break
    if start is not None:
        end = len(lines)
        for idx in range(start + 1, len(lines)):
            s = lines[idx].strip()
            if s.startswith("[") and not _is_sightloom_header(s):
                end = idx
                break
        del lines[start:end]
        write_atomic(path, "".join(lines))
        finish("removed")

    # 3) inline `sightloom = {...}` key inside a [mcp_servers] table
    out_lines = []
    in_mcp_servers = False
    removed = False
    for line in lines:
        s = line.strip()
        if s.startswith("["):
            in_mcp_servers = _toml_parts(s) == ["mcp_servers"]
        if in_mcp_servers and re.match(r"^sightloom\s*=", s):
            removed = True
            continue
        out_lines.append(line)
    if removed:
        write_atomic(path, "".join(out_lines))
        finish("removed")
    finish("absent")


# --- Markdown instruction blocks (AGENTS.md) ---

def _md_block(body):
    if not body.endswith("\n"):
        body += "\n"
    return MD_START + "\n" + body + MD_END + "\n"


def _md_find(lines):
    start = end = None
    for idx, line in enumerate(lines):
        if start is None and MD_START in line:
            start = idx
        elif start is not None and MD_END in line:
            end = idx
            return start, end
    return start, end


def md_set(path, snippet_path):
    snippet = read_text(snippet_path)
    if snippet is None:
        fail("missing snippet %s" % snippet_path)
    block = _md_block(snippet)
    text = read_text(path)
    if text is None:
        write_atomic(path, block)
        finish("created")
    lines = text.splitlines(keepends=True)
    start, end = _md_find(lines)
    if start is not None:
        if end is None:
            fail("%s has an unterminated sightloom block" % path)
        new = "".join(lines[:start]) + block + "".join(lines[end + 1:])
        if new == text:
            finish("unchanged")
        write_atomic(path, new)
        finish("updated")
    new = text
    if new and not new.endswith("\n"):
        new += "\n"
    if new and not new.endswith("\n\n"):
        new += "\n"
    new += block
    write_atomic(path, new)
    finish("appended")


def md_remove(path):
    text = read_text(path)
    if text is None:
        finish("absent")
    lines = text.splitlines(keepends=True)
    start, end = _md_find(lines)
    if start is None or end is None:
        finish("absent")
    del lines[start:end + 1]
    write_atomic(path, "".join(lines))
    finish("removed")


MODE = sys.argv[1]
if MODE == "json-merge":
    json_merge(sys.argv[2], sys.argv[3])
elif MODE == "json-remove":
    json_remove(sys.argv[2])
elif MODE == "toml-ensure":
    toml_ensure(sys.argv[2], sys.argv[3], sys.argv[4])
elif MODE == "toml-remove":
    toml_remove(sys.argv[2])
elif MODE == "md-set":
    md_set(sys.argv[2], sys.argv[3])
elif MODE == "md-remove":
    md_remove(sys.argv[2])
else:
    fail("unknown mode " + MODE)
PYEOF

# ---- small helpers ---------------------------------------------------------

say()  { printf '[%s] %s\n' "$1" "$2"; }
act()  { printf '  %s\n' "$*"; }
record() { printf '%s\t%s\t%s\n' "$1" "$2" "$3" >> "$RESULTS"; }

py() { "$PYTHON" "$PYHELPER" "$@"; }

json_merge() { # $1 = target file
  if [ "$DRY_RUN" = "1" ]; then
    act "[dry-run] merge mcpServers.sightloom into $1 (other keys preserved)"
    return 0
  fi
  printf '%s' "$MCP_FRAG" | py json-merge "$1" "$BIN_DEST"
}

json_remove() {
  if [ "$DRY_RUN" = "1" ]; then
    act "[dry-run] remove mcpServers.sightloom from $1"
    return 0
  fi
  py json-remove "$1"
}

toml_ensure() { # $1 = target, $2 = snippet
  if [ "$DRY_RUN" = "1" ]; then
    act "[dry-run] ensure [mcp_servers.sightloom] in $1 (append marked block if absent)"
    return 0
  fi
  py toml-ensure "$1" "$2" "$BIN_DEST"
}

toml_remove() {
  if [ "$DRY_RUN" = "1" ]; then
    act "[dry-run] remove sightloom block/table from $1"
    return 0
  fi
  py toml-remove "$1"
}

md_set() { # $1 = target, $2 = snippet
  if [ "$DRY_RUN" = "1" ]; then
    act "[dry-run] upsert marked sightloom block in $1"
    return 0
  fi
  py md-set "$1" "$2"
}

md_remove() {
  if [ "$DRY_RUN" = "1" ]; then
    act "[dry-run] remove marked sightloom block from $1"
    return 0
  fi
  py md-remove "$1"
}

rm_f() {
  if [ "$DRY_RUN" = "1" ]; then
    act "[dry-run] rm -f $1"
  elif [ -e "$1" ]; then
    rm -f "$1" 2>/dev/null || act "warning: could not remove $1"
  fi
}

rm_rf() {
  if [ "$DRY_RUN" = "1" ]; then
    act "[dry-run] rm -rf $1"
  elif [ -e "$1" ]; then
    rm -rf "$1" 2>/dev/null || act "warning: could not remove $1"
  fi
}

# ---- detection -------------------------------------------------------------

detected() {
  case "$1" in
    devin)
      command -v devin >/dev/null 2>&1 && return 0
      [ -d "$HOME/.config/devin" ] && return 0
      ;;
    claude)
      command -v claude >/dev/null 2>&1 && return 0
      [ -d "$HOME/.claude" ] && return 0
      ;;
    codex)
      command -v codex >/dev/null 2>&1 && return 0
      [ -d "$HOME/.codex" ] && return 0
      ;;
    antigravity)
      command -v agy >/dev/null 2>&1 && return 0
      command -v antigravity >/dev/null 2>&1 && return 0
      # ~/.gemini/config is Antigravity-specific (plain ~/.gemini is shared
      # with Gemini CLI and is intentionally not a signal on its own)
      [ -d "$HOME/.gemini/config" ] && return 0
      [ -d "/Applications/Antigravity.app" ] && return 0
      ;;
  esac
  # --project counts as intent for project-scoped harnesses
  if [ -n "$PROJECT_DIR" ]; then
    case "$1" in
      codex|antigravity) [ -d "$PROJECT_DIR" ] && return 0 ;;
    esac
  fi
  return 1
}

# ---- selection --------------------------------------------------------------

SELECTED=""
if [ -n "$HARNESS_ARGS" ]; then
  for h in $HARNESS_ARGS; do
    case " $SELECTED " in
      *" $h "*) continue ;;
    esac
    if detected "$h"; then
      SELECTED="$SELECTED $h"
    else
      say "$h" "skipped: no CLI, config directory, or app found on this machine"
      record "$h" skipped "not detected"
    fi
  done
elif [ "$INSTALL_ALL" = "1" ]; then
  for h in $ALL_HARNESSES; do
    if detected "$h"; then
      SELECTED="$SELECTED $h"
    else
      say "$h" "skipped: no CLI, config directory, or app found on this machine"
      record "$h" skipped "not detected"
    fi
  done
else
  for h in $ALL_HARNESSES; do
    if detected "$h"; then
      SELECTED="$SELECTED $h"
    fi
  done
fi

SELECTED=$(printf '%s' "$SELECTED" | tr -s ' ' | sed 's/^ //;s/ $//')
if [ -z "$SELECTED" ]; then
  if [ "$UNINSTALL" = "1" ]; then
    echo "No harnesses detected; nothing to uninstall."
  else
    echo "No supported harnesses detected on this machine."
    echo "Use --harness NAME to target one, or --all to see per-harness skip reasons."
  fi
  exit 0
fi

# ---- binary -----------------------------------------------------------------

BIN_OK=0
if [ "$UNINSTALL" = "0" ]; then
  NEED_BIN=0
  for h in $SELECTED; do
    [ "$h" = "devin" ] || NEED_BIN=1
  done
  if [ "$NEED_BIN" = "1" ]; then
    say "sightloom" "ensuring MCP binary at $BIN_DEST"
    if [ -x "$BIN_SRC" ]; then
      if [ "$DRY_RUN" = "1" ]; then
        if [ -x "$BIN_DEST" ]; then
          act "[dry-run] cmp -s $BIN_SRC $BIN_DEST (skip copy if identical)"
        fi
        act "[dry-run] mkdir -p $HOME/.local/bin && cp $BIN_SRC $BIN_DEST && chmod +x"
        BIN_OK=1
      elif [ -x "$BIN_DEST" ] && cmp -s "$BIN_SRC" "$BIN_DEST"; then
        say "sightloom" "binary already up to date"
        BIN_OK=1
      else
        if mkdir -p "$HOME/.local/bin" && cp "$BIN_SRC" "$BIN_DEST" && chmod +x "$BIN_DEST"; then
          say "sightloom" "installed binary -> $BIN_DEST"
          BIN_OK=1
        else
          say "sightloom" "FAILED to install binary to $BIN_DEST"
        fi
      fi
    else
      # binary missing — build release first
      if [ "$DRY_RUN" = "1" ]; then
        act "[dry-run] bin/sightloom missing: would run Scripts/build-plugin-binary.sh release, then install -> $BIN_DEST"
        BIN_OK=1
      else
        say "sightloom" "bin/sightloom missing — building release binary first"
        if [ -x "$REPO_ROOT/Scripts/build-plugin-binary.sh" ]; then
          "$REPO_ROOT/Scripts/build-plugin-binary.sh" release || true
        else
          sh "$REPO_ROOT/Scripts/build-plugin-binary.sh" release || true
        fi
        if [ -x "$BIN_SRC" ] && mkdir -p "$HOME/.local/bin" && cp "$BIN_SRC" "$BIN_DEST" && chmod +x "$BIN_DEST"; then
          say "sightloom" "built and installed binary -> $BIN_DEST"
          BIN_OK=1
        else
          say "sightloom" "FAILED to build/install binary"
        fi
      fi
    fi
  fi
fi

# ---- per-harness install -----------------------------------------------------

need_bin() { # returns 0 if caller may proceed
  if [ "$BIN_OK" = "1" ]; then return 0; fi
  say "$1" "skipped: MCP binary unavailable at $BIN_DEST"
  record "$1" skipped "binary unavailable"
  return 1
}

h_devin_install() {
  if command -v devin >/dev/null 2>&1; then
    if devin plugins list 2>/dev/null | grep -qw 'sightloom'; then
      say devin "already installed (devin plugins list)"
      record devin installed "already installed"
      return 0
    fi
    if [ "$DRY_RUN" = "1" ]; then
      act "[dry-run] devin plugins install --local --yes $REPO_ROOT"
      say devin "would install local plugin from $REPO_ROOT"
      record devin installed "dry-run"
    elif devin plugins install --local --yes "$REPO_ROOT"; then
      say devin "installed plugin from $REPO_ROOT"
      record devin installed "plugin installed"
    else
      say devin "FAILED: devin plugins install --local --yes \"$REPO_ROOT\""
      record devin failed "devin plugins install failed"
    fi
  else
    say devin "devin CLI not found — manual: devin plugins install --local --yes \"$REPO_ROOT\""
    record devin skipped "devin CLI not found"
  fi
}

h_claude_install() {
  skill_dir="$HOME/.claude/skills/sightloom"
  if [ "$DRY_RUN" = "1" ]; then
    act "[dry-run] mkdir -p $skill_dir"
    act "[dry-run] cp $SKILL_SRC -> $skill_dir/SKILL.md"
  else
    if mkdir -p "$skill_dir" && cp "$SKILL_SRC" "$skill_dir/SKILL.md"; then
      say claude "installed skill -> $skill_dir/SKILL.md"
    else
      say claude "FAILED to install skill"
      record claude failed "skill copy failed"
      return 0
    fi
  fi

  if [ "$BIN_OK" != "1" ]; then
    say claude "MCP registration skipped: binary unavailable at $BIN_DEST (skill installed)"
    record claude installed "skill only (binary unavailable)"
    return 0
  fi

  if command -v claude >/dev/null 2>&1; then
    add_args=""
    help_out=$(claude mcp add --help 2>&1 || true)
    case "$help_out" in *--scope*) add_args="$add_args --scope user" ;; esac
    case "$help_out" in *--transport*) add_args="$add_args --transport stdio" ;; esac
    if [ "$DRY_RUN" = "1" ]; then
      act "[dry-run] claude mcp add sightloom$args -- $BIN_DEST serve"
      say claude "would register MCP server via claude mcp add"
    else
      if claude mcp add sightloom $add_args -- "$BIN_DEST" serve 2>/dev/null \
         || claude mcp add sightloom $add_args "$BIN_DEST" serve 2>/dev/null \
         || claude mcp list 2>/dev/null | grep -qw sightloom; then
        say claude "registered MCP server via claude mcp add"
      else
        say claude "claude mcp add failed — manual: claude mcp add sightloom --scope user --transport stdio -- \"$BIN_DEST\" serve"
        record claude failed "claude mcp add failed"
        return 0
      fi
    fi
    say claude "note: plugin manifest at .claude-plugin/plugin.json — test with: claude plugin validate . && claude --plugin-dir ."
    record claude installed "skill + MCP"
  else
    say claude "claude CLI not found — skill installed; for MCP use the plugin (.claude-plugin/) or run: claude mcp add sightloom --scope user --transport stdio -- \"$BIN_DEST\" serve"
    record claude installed "skill only (no claude CLI)"
  fi
}

# Writes the marked sightloom instruction block into a project AGENTS.md.
# Codex reads AGENTS.md at the project root, so --project DIR upserts there.
codex_project_agents() {
  [ -n "$PROJECT_DIR" ] || return 0
  if [ "$DRY_RUN" = "1" ]; then
    act "[dry-run] upsert marked sightloom block in $PROJECT_DIR/AGENTS.md"
    return 0
  fi
  if out=$(py md-set "$PROJECT_DIR/AGENTS.md" "$INTEGRATIONS/codex/AGENTS.sightloom.md"); then
    say codex "project AGENTS.md: $out"
  else
    say codex "FAILED project AGENTS.md update"
    record codex failed "project AGENTS.md"
  fi
}

h_codex_install() {
  need_bin codex || return 0
  cfg_dir="$HOME/.codex"

  # Primary path: codex CLI on PATH with plugin-marketplace support → add the
  # Sightloom marketplace; the plugin itself is installed via /plugins (or the
  # desktop Plugins Directory). No config.toml write here — the plugin's own
  # mcp.json would otherwise double-register the MCP server.
  if command -v codex >/dev/null 2>&1; then
    if [ "$DRY_RUN" = "1" ]; then
      act "[dry-run] codex plugin marketplace list (skip add if 'sightloom' already listed)"
      act "[dry-run] codex plugin marketplace add VM451/Sightloom"
      codex_project_agents
      say codex "would add the Sightloom marketplace via codex plugin marketplace add"
      record codex installed "dry-run"
      return 0
    fi
    if list_out=$(codex plugin marketplace list 2>/dev/null); then
      marketplace_ready=""
      if printf '%s\n' "$list_out" | grep -Eq '(^|[[:space:]])sightloom([[:space:]]|$)'; then
        say codex "marketplace 'sightloom' already added"
        marketplace_ready=1
      elif codex plugin marketplace add VM451/Sightloom; then
        say codex "added marketplace VM451/Sightloom"
        marketplace_ready=1
      else
        say codex "codex plugin marketplace add failed — falling back to config files"
      fi
      if [ -n "$marketplace_ready" ]; then
        say codex "note: install Sightloom via /plugins in Codex CLI or the Plugins Directory in the ChatGPT desktop app (CLI: codex plugin add sightloom --marketplace sightloom)"
        codex_project_agents
        record codex installed "marketplace (+ project AGENTS.md if --project)"
        return 0
      fi
    else
      say codex "codex CLI has no 'plugin marketplace' support — falling back to config files"
    fi
  fi

  # Fallback path: no codex CLI, an older CLI without marketplaces, or a failed
  # marketplace add → merge config.toml + AGENTS.md directly.
  if [ "$DRY_RUN" = "1" ]; then
    act "[dry-run] mkdir -p $cfg_dir"
    act "[dry-run] upsert marked sightloom block in $cfg_dir/AGENTS.md"
    act "[dry-run] append [mcp_servers.sightloom] to $cfg_dir/config.toml if absent"
    codex_project_agents
    say codex "would install MCP config + AGENTS.md instructions"
    record codex installed "dry-run"
    return 0
  fi

  mkdir -p "$cfg_dir"
  md_out=$(py md-set "$cfg_dir/AGENTS.md" "$INTEGRATIONS/codex/AGENTS.sightloom.md") \
    && say codex "AGENTS.md: $md_out" \
    || { say codex "FAILED AGENTS.md update"; record codex failed "AGENTS.md"; return 0; }

  # config.toml is the authoritative write (idempotent)
  if toml_out=$(toml_ensure "$cfg_dir/config.toml" "$INTEGRATIONS/codex/config.toml.snippet"); then
    say codex "config.toml: $toml_out"
  else
    say codex "FAILED config.toml update"
    record codex failed "config.toml"
    return 0
  fi
  codex_project_agents
  record codex installed "MCP + instructions (+ project AGENTS.md if --project)"
}

h_antigravity_install() {
  need_bin antigravity || return 0

  # Plugin mode: `agy` CLI present → install this repo as an Antigravity
  # plugin (.antigravity-plugin/plugin.json takes precedence over the root
  # plugin.json; root mcp_config.json + skills/ are auto-discovered, so the
  # plugin bundles MCP + skill with no extra config writes).
  if command -v agy >/dev/null 2>&1; then
    if [ "$DRY_RUN" = "1" ]; then
      act "[dry-run] agy plugin list (skip if sightloom already installed)"
      act "[dry-run] agy plugin install $REPO_ROOT"
      say antigravity "would install plugin via agy plugin install (covers app + CLI)"
      record antigravity installed "dry-run"
      return 0
    fi
    if agy plugin list 2>/dev/null | grep -qw 'sightloom'; then
      say antigravity "already installed (agy plugin list)"
      record antigravity installed "already installed"
      return 0
    fi
    if agy plugin install "$REPO_ROOT"; then
      say antigravity "installed plugin via agy plugin install"
      record antigravity installed "plugin (agy plugin install)"
    else
      say antigravity "FAILED: agy plugin install \"$REPO_ROOT\""
      record antigravity failed "agy plugin install failed"
    fi
    if [ -n "$PROJECT_DIR" ]; then
      say antigravity "note: plugin already covers MCP + skill; --project .agents files skipped in plugin mode"
    fi
    return 0
  fi

  # Config mode: Antigravity app / ~/.gemini/config present but no agy CLI.
  cfg_dir="$HOME/.gemini/config"
  cfg_mcp="$cfg_dir/mcp_config.json"
  if [ "$DRY_RUN" = "1" ]; then
    act "[dry-run] mkdir -p $cfg_dir/skills/sightloom $cfg_dir/rules"
    act "[dry-run] merge mcpServers.sightloom into $cfg_mcp (other keys preserved)"
    act "[dry-run] cp $SKILL_SRC -> $cfg_dir/skills/sightloom/SKILL.md"
    act "[dry-run] cp $INTEGRATIONS/antigravity/rules/sightloom.md -> $cfg_dir/rules/sightloom.md"
    if [ -n "$PROJECT_DIR" ]; then
      act "[dry-run] mkdir -p $PROJECT_DIR/.agents/skills/sightloom $PROJECT_DIR/.agents/rules"
      act "[dry-run] merge mcpServers.sightloom into $PROJECT_DIR/.agents/mcp_config.json"
      act "[dry-run] cp $SKILL_SRC -> $PROJECT_DIR/.agents/skills/sightloom/SKILL.md"
      act "[dry-run] cp $INTEGRATIONS/antigravity/rules/sightloom.md -> $PROJECT_DIR/.agents/rules/sightloom.md"
    fi
    say antigravity "would install MCP config + skill + rule (config mode)"
    record antigravity installed "dry-run"
    return 0
  fi

  mkdir -p "$cfg_dir/skills/sightloom" "$cfg_dir/rules" || {
    say antigravity "FAILED creating $cfg_dir"
    record antigravity failed "mkdir $cfg_dir"
    return 0
  }
  if out=$(json_merge "$cfg_mcp"); then
    say antigravity "mcp_config.json: $out"
  else
    say antigravity "FAILED mcp_config.json update (invalid JSON left untouched)"
    record antigravity failed "mcp_config.json"
    return 0
  fi
  if cp "$SKILL_SRC" "$cfg_dir/skills/sightloom/SKILL.md"; then
    say antigravity "installed skill -> $cfg_dir/skills/sightloom/SKILL.md"
  else
    say antigravity "FAILED skill copy"
    record antigravity failed "skill copy"
    return 0
  fi
  if cp "$INTEGRATIONS/antigravity/rules/sightloom.md" "$cfg_dir/rules/sightloom.md"; then
    say antigravity "installed rule -> $cfg_dir/rules/sightloom.md"
  else
    say antigravity "FAILED rule copy"
    record antigravity failed "rule copy"
    return 0
  fi

  if [ -n "$PROJECT_DIR" ]; then
    pdir="$PROJECT_DIR/.agents"
    mkdir -p "$pdir/skills/sightloom" "$pdir/rules" || {
      say antigravity "FAILED creating $pdir"
      record antigravity failed "mkdir $pdir"
      return 0
    }
    if out=$(json_merge "$pdir/mcp_config.json"); then
      say antigravity "project mcp_config.json: $out"
    else
      say antigravity "FAILED project mcp_config.json update"
      record antigravity failed "project mcp_config.json"
      return 0
    fi
    if cp "$SKILL_SRC" "$pdir/skills/sightloom/SKILL.md"; then
      say antigravity "installed project skill -> $pdir/skills/sightloom/SKILL.md"
    else
      say antigravity "FAILED project skill copy"
      record antigravity failed "project skill copy"
      return 0
    fi
    if cp "$INTEGRATIONS/antigravity/rules/sightloom.md" "$pdir/rules/sightloom.md"; then
      say antigravity "installed project rule -> $pdir/rules/sightloom.md"
    else
      say antigravity "FAILED project rule copy"
      record antigravity failed "project rule copy"
      return 0
    fi
  fi
  record antigravity installed "MCP + skill + rule (+ project .agents if --project)"
}

# ---- per-harness uninstall ---------------------------------------------------

h_devin_uninstall() {
  say devin "manual removal: devin plugins remove sightloom"
  record devin skipped "manual: devin plugins remove sightloom"
}

h_claude_uninstall() {
  d="$HOME/.claude/skills/sightloom"
  if [ "$DRY_RUN" = "1" ]; then
    act "[dry-run] rm -rf $d"
    say claude "manual MCP removal if registered via CLI: claude mcp remove sightloom"
  else
    if [ -d "$d" ]; then
      if rm -rf "$d"; then
        say claude "removed skill dir $d"
      else
        say claude "FAILED removing $d"
      fi
    else
      say claude "no skill dir present"
    fi
    say claude "manual MCP removal if registered via CLI: claude mcp remove sightloom"
  fi
  record claude removed "skill dir removed; MCP entry manual"
}

h_codex_uninstall() {
  # Plugin/marketplace cleanup — best-effort and independent of the config
  # cleanup below; both are idempotent so whichever path was used gets covered.
  if command -v codex >/dev/null 2>&1; then
    if [ "$DRY_RUN" = "1" ]; then
      act "[dry-run] codex plugin marketplace remove sightloom"
      say codex "manual plugin removal if installed: /plugins in Codex CLI or the Plugins Directory (CLI: codex plugin remove sightloom --marketplace sightloom)"
    elif codex plugin marketplace remove sightloom >/dev/null 2>&1; then
      say codex "removed marketplace 'sightloom'"
      say codex "note: if the Sightloom plugin itself is installed, remove it via /plugins or: codex plugin remove sightloom --marketplace sightloom"
    else
      say codex "note: 'codex plugin marketplace remove sightloom' found nothing to remove (marketplace may not be added)"
      say codex "note: if the Sightloom plugin is installed, remove it via /plugins or: codex plugin remove sightloom --marketplace sightloom"
    fi
  fi
  if [ "$DRY_RUN" = "1" ]; then
    act "[dry-run] toml-remove sightloom from $HOME/.codex/config.toml"
    act "[dry-run] md-remove sightloom block from $HOME/.codex/AGENTS.md"
    if [ -n "$PROJECT_DIR" ]; then
      act "[dry-run] md-remove sightloom block from $PROJECT_DIR/AGENTS.md"
    fi
    say codex "manual MCP removal if registered via CLI: codex mcp remove sightloom"
  else
    if [ -f "$HOME/.codex/config.toml" ]; then
      if out=$(toml_remove "$HOME/.codex/config.toml"); then
        say codex "config.toml: $out"
      else
        say codex "FAILED config.toml cleanup"
      fi
    fi
    if [ -f "$HOME/.codex/AGENTS.md" ]; then
      if out=$(md_remove "$HOME/.codex/AGENTS.md"); then
        say codex "AGENTS.md: $out"
      else
        say codex "FAILED AGENTS.md cleanup"
      fi
    fi
    if [ -n "$PROJECT_DIR" ] && [ -f "$PROJECT_DIR/AGENTS.md" ]; then
      if out=$(md_remove "$PROJECT_DIR/AGENTS.md"); then
        say codex "project AGENTS.md: $out"
      else
        say codex "FAILED project AGENTS.md cleanup"
      fi
    fi
    say codex "manual MCP removal if registered via CLI: codex mcp remove sightloom"
  fi
  record codex removed "marketplace/config + instructions cleaned"
}

h_antigravity_uninstall() {
  # Plugin mode cleanup (best-effort; agy may be absent on this machine).
  # Verified against agy 1.5.16: the subcommand is `uninstall`, not `remove`.
  if command -v agy >/dev/null 2>&1; then
    if [ "$DRY_RUN" = "1" ]; then
      act "[dry-run] agy plugin uninstall sightloom"
    elif agy plugin uninstall sightloom >/dev/null 2>&1; then
      say antigravity "removed plugin via agy plugin uninstall"
    else
      say antigravity "note: 'agy plugin uninstall sightloom' failed or is unavailable — remove the sightloom plugin manually (agy plugin list)"
    fi
  fi
  # Config-mode cleanup — safe no-ops when only the plugin was installed.
  cfg_dir="$HOME/.gemini/config"
  if [ "$DRY_RUN" = "1" ]; then
    act "[dry-run] json-remove sightloom from $cfg_dir/mcp_config.json"
    act "[dry-run] rm -rf $cfg_dir/skills/sightloom"
    act "[dry-run] rm -f $cfg_dir/rules/sightloom.md"
  else
    if [ -f "$cfg_dir/mcp_config.json" ]; then
      if out=$(json_remove "$cfg_dir/mcp_config.json"); then
        say antigravity "mcp_config.json: $out"
      else
        say antigravity "FAILED mcp_config.json cleanup"
      fi
    fi
    rm_rf "$cfg_dir/skills/sightloom"
    rm_f "$cfg_dir/rules/sightloom.md"
  fi
  if [ -n "$PROJECT_DIR" ]; then
    pdir="$PROJECT_DIR/.agents"
    if [ "$DRY_RUN" = "1" ]; then
      act "[dry-run] json-remove sightloom from $pdir/mcp_config.json"
      act "[dry-run] rm -rf $pdir/skills/sightloom"
      act "[dry-run] rm -f $pdir/rules/sightloom.md"
    else
      if [ -f "$pdir/mcp_config.json" ]; then
        if out=$(json_remove "$pdir/mcp_config.json"); then
          say antigravity "project mcp_config.json: $out"
        else
          say antigravity "FAILED project mcp_config.json cleanup"
        fi
      fi
      rm_rf "$pdir/skills/sightloom"
      rm_f "$pdir/rules/sightloom.md"
    fi
  fi
  record antigravity removed "plugin/config cleaned"
}

# ---- dispatch ----------------------------------------------------------------

MODE_SUFFIX=install
[ "$UNINSTALL" = "1" ] && MODE_SUFFIX=uninstall

for h in $SELECTED; do
  # '|| true' keeps set -e from aborting the run mid-loop; each function
  # guards its own fallible steps and always records a status.
  "h_${h}_${MODE_SUFFIX}" || true
done

# shared binary cleanup on uninstall
if [ "$UNINSTALL" = "1" ]; then
  if [ "$DRY_RUN" = "1" ]; then
    act "[dry-run] rm -f $BIN_DEST"
  elif [ -e "$BIN_DEST" ]; then
    rm -f "$BIN_DEST" && say sightloom "removed $BIN_DEST"
  fi
fi

# ---- summary -----------------------------------------------------------------

echo
echo "== Summary =="
printf '%-10s %-10s %s\n' "harness" "status" "note"
while IFS="$(printf '\t')" read -r h status note; do
  [ -n "$h" ] && printf '%-10s %-10s %s\n' "$h" "$status" "$note"
done < "$RESULTS"

FAILS=$(awk -F '\t' '$2 == "failed" {n++} END {print n+0}' "$RESULTS")
if [ "$FAILS" -gt 0 ]; then
  echo "($FAILS harness step(s) failed — see notes above)"
  exit 1
fi
exit 0
