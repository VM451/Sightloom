<p align="center">
  <img src="./assets/readme/hero.gif" width="100%" alt="Sightloom — on-device image understanding for text-only coding agents on macOS Apple Silicon">
</p>

<p align="center">
  <a href="#quick-start">Quick Start</a> · <a href="#mcp-tools">MCP Tools</a> · <a href="#verification--benchmarks">Verification</a> · <a href="#configuration-privacy--current-limits">Configuration</a>
</p>

<p align="center"><sub>Static fallback: <a href="./assets/readme/hero.svg">assets/readme/hero.svg</a></sub></p>

Sightloom is a local plugin and stdio MCP server for macOS Apple Silicon coding agents — Devin, Claude Code, Codex, and Antigravity — each with a native plugin where the harness supports one. It gives text-only coding models structured visual evidence from screenshots, UI mockups, diagrams, and documents, using Apple Foundation Models and Apple Vision entirely on-device. Coding agents that cannot see pixels get grounded facts instead of guesses, and no image, extracted text, or description ever leaves the machine.

<p align="center">
  <img src="./assets/readme/harnesses.svg" width="100%" alt="Supported coding-agent platforms: Devin, Claude Code, Codex, and Antigravity">
</p>

## See It Work (Real Output)

Real output from `Tests/Fixtures/ui-settings.png`, a 900×600 settings screen.

`extract_text` (Vision OCR only):

```text
- [1] Settings — top-left, confidence 1.00
- [2] Allow Notifications — top-center, confidence 1.00
- [3] Show Previews — center, confidence 1.00
- [4] When Unlocked — middle-right, confidence 1.00
- [5] Save Changes — bottom-center, confidence 1.00
- [6] Error: Header spacing is inconsistent — bottom-left, confidence 1.00
```

`ask_about_image` with `What color is the Save Changes button?`:

```text
## Answer
The Save Changes button is blue.

## Supporting evidence
- Save Changes is displayed inside a blue rectangular button.

## Confidence and caveats
- Confidence: high
- Caveat: No color swatch or color picker is visible to confirm the exact shade of blue.
```

| Verified | Result |
| --- | --- |
| Swift tests | `74/74` passing |
| OCR accuracy | `99.3%` mean character accuracy on 100 benchmark cases |
| OCR latency | `116 ms` median |
| Binary | `7.7 MiB` arm64 release build |

## How It Works

<p align="center">
  <img src="./assets/readme/architecture.svg" width="100%" alt="Sightloom pipeline: image input, Swift stdio MCP server, Apple Intelligence with Vision OCR and layout, and structured evidence with a SHA-256 LRU cache, all inside an on-device sandbox with zero network calls">
</p>

- **Multimodal grounding.** Foundation Models receives the image directly, and Vision facts (OCR text, regions, colors, classifications) are supplied alongside it, so answers are checked against exact extracted text.
- **OCR-only fallback.** When Apple Intelligence is unavailable, description tools return a clearly labeled Vision-only result, and `extract_text` always works without the language model.
- **Zero network calls.** Sightloom makes no network requests. Analysis runs through Apple frameworks, and results are cached locally by image content hash.

## Quick Start

Requirements: macOS 27 or newer on Apple Silicon, Apple Intelligence enabled with the system model downloaded, and a supported coding agent.

The universal installer detects which harnesses are present and registers Sightloom with each — MCP server config plus skill/rule instructions. It is idempotent, merges into existing configs without overwriting them, and supports `--dry-run` and `--uninstall`:

```sh
./Scripts/install.sh                          # auto-detect and install into each detected harness
./Scripts/install.sh --all                    # attempt every harness, printing skip reasons
./Scripts/install.sh --dry-run                # preview every action without writing
./Scripts/install.sh --uninstall              # remove everything the installer added
./Scripts/install.sh --harness codex --project /path/to/project    # also write project AGENTS.md
```

| Harness | Install |
| --- | --- |
| Devin | `./Scripts/install.sh --harness devin` or `devin plugins install VM451/Sightloom` |
| Claude Code | `./Scripts/install.sh --harness claude` (also ships `.claude-plugin/plugin.json` for plugin mode) |
| Codex | `./Scripts/install.sh --harness codex` — adds the Sightloom marketplace via `codex plugin marketplace add VM451/Sightloom`; install the plugin via `/plugins` in Codex CLI or the Plugins Directory in the ChatGPT desktop app (falls back to `config.toml` + `AGENTS.md` merge when the `codex` CLI is absent; `--project DIR` also writes project `AGENTS.md`) |
| Antigravity | `./Scripts/install.sh --harness antigravity` (covers the Antigravity app + `agy` CLI; or `agy plugin install .` / `agy plugin validate --strict .`; `--project DIR` adds `.agents/` files) |

The installer copies the release binary to `~/.local/bin/sightloom` (building it first if `bin/sightloom` is missing) and points each harness's MCP config at it. Plugin modes (Devin, Claude Code, Codex, Antigravity) use the repo-relative `./bin/sightloom` shipped in this repository instead.

Or install just the Devin plugin directly:

```sh
./Scripts/build-plugin-binary.sh release
devin plugins install --local --yes .
./bin/sightloom check-availability
```

The plugin starts `./bin/sightloom serve` over stdio and installs the `sightloom` skill. Verify the plugin with `devin plugins info sightloom`.

## MCP Tools

All tools run locally and take either a local `path` (preferred) or `base64` / a `data:` URL.

| Tool | Purpose | Notes |
| --- | --- | --- |
| `describe_image` | Structured text description of any supported image | `detail`, `focus` |
| `describe_ui` | UI screenshots, mockups, and error dialogs | Components, layout, colors, visible states |
| `extract_text` | OCR-only visible text in reading order | Fast path; no visual reasoning |
| `ask_about_image` | Answer one targeted question about an image | `question` is required |
| `describe_images` | Batch analysis, up to `batchImageLimit` images | `paths` / `base64_images`, optional `comparison` |
| `check_availability` | Apple Intelligence and vision capability report | Use for setup and diagnostics |
| `clear_cache` | Delete the local analysis cache | Does not delete user images |

Supported inputs: PNG, JPEG, HEIC/HEIF, WebP, GIF (first frame), TIFF, and PDF (first pages, rendered as images).

CLI equivalents:

```sh
sightloom describe-image <image> [--detail brief|standard|detailed] [--focus <text>] [--json]
sightloom describe-ui <image> [--detail brief|standard|detailed] [--focus <text>] [--json]
sightloom extract-text <image> [--languages en-US th-TH] [--json]
sightloom ask-about-image <image> <question> [--detail brief|standard|detailed] [--json]
sightloom describe-images <image...> [--comparison] [--json]
sightloom check-availability [--json]
sightloom prewarm
sightloom clear-cache
sightloom benchmark [--ocr-only] [--skip-questions] [--limit N] [--category NAME]
sightloom serve
```

## Verification & Benchmarks

Run the full check in one command:

```sh
./Scripts/verify.sh
```

It runs `swift test` (through `agent-heavyweight` when present), `./bin/sightloom check-availability`, and a stdio MCP smoke test (`initialize`, `tools/list`, `extract_text`). Build the release binary first.

The Swift Testing suite has **74 tests** (62 `SightloomCoreTests` + 12 `SightloomMCPTests`), all fast and deterministic with no language-model inference:

- **Image loading:** file, raw base64, and `data:` URL inputs with identical content hashes; invalid, empty, oversized, corrupt, missing, and directory inputs.
- **Security:** path allow-listing against custom roots, and blocking of sensitive directories (`.ssh`, `.aws`, `.gnupg`, `.kube`, keychains) even inside an allowed root.
- **Formats:** PNG, JPEG, TIFF, and GIF decoding; downscaling; PDF rendering with page limits; corrupt-PDF errors.
- **Rendering:** markdown sections for every tool output, fallbacks, and truncation.
- **Cache:** size-based LRU eviction, recency refresh on read, key order independence, corrupt-entry handling, and cross-mode isolation of attachment-dependent results.
- **Configuration:** `SIGHTLOOM_CONFIG_JSON` / `SIGHTLOOM_CONFIG` / `PLUGIN_DATA` precedence, cache and allowed-root resolution, and all 14 error descriptions.
- **Perception:** dominant colors and Vision OCR across error-dialog, diagram, and mockup benchmark cases.
- **MCP:** tool schemas and annotations, base64 and data-URL extraction, caching through `clear_cache`, and tool errors for invalid input and unknown tools.

Benchmark corpus: `Benchmarks/Corpus/benchmark.json` holds 100 deterministic synthetic cases across UI screenshots, mockups, error dialogs, charts, diagrams, handwriting, and photo-like scenes, each with ground-truth text, facts, questions, and forbidden claims.

```sh
# Fast corpus/OCR validation
sightloom benchmark --ocr-only

# Representative smoke run
sightloom benchmark --limit 10 --skip-questions

# Full generation + question benchmark
sightloom benchmark --output Benchmarks/Results/full.json
```

The full OCR-only run completed all 100 cases with 0 errors, mean character accuracy 99.3%, and median OCR latency 116 ms. The one main outlier was a small bar-chart case at 64.1%; other categories were at or near 100%. Full evidence and known gaps: [docs/verification.md](docs/verification.md).

## Configuration, Privacy & Current Limits

<details>
<summary>Full configuration JSON</summary>

Sightloom works with no configuration. Optional JSON is read from, in precedence order:

1. `SIGHTLOOM_CONFIG_JSON` (inline JSON)
2. `SIGHTLOOM_CONFIG` (path to JSON)
3. `$PLUGIN_DATA/config.json` when `PLUGIN_DATA` exists
4. `~/.config/sightloom/config.json`

```json
{
  "defaultDetail": "standard",
  "outputCharacterCap": 3500,
  "ocrLanguages": [],
  "cacheEnabled": true,
  "cacheMaximumBytes": 209715200,
  "maximumInputBytes": 31457280,
  "maximumImageDimension": 2048,
  "pdfPageLimit": 5,
  "batchImageLimit": 8,
  "allowedRoots": [],
  "loggingEnabled": false,
  "ocrFallbackWhenModelUnavailable": true,
  "includeImageAttachments": true
}
```

- `includeImageAttachments` defaults to `true` for maximum visual grounding. Set it to `false` for a facts-only prompt when you want to compare speed and accuracy or avoid attachment overhead.
- An empty `ocrLanguages` uses Vision automatic language detection. Set explicit BCP-47 identifiers for predictable OCR in multilingual environments.
- `allowedRoots` defaults to the user home, `/Volumes`, temporary directories, and the server working directory, while blocking sensitive credential locations. Set narrower roots for stricter deployments.

</details>

**Privacy and security**

- Analysis runs entirely on-device through Apple frameworks. Sightloom makes no network calls.
- Read-only image loading, with limits on input size, file type, page count, batch count, cache size, and output length.
- Path allow-listing, plus explicit blocks for SSH, GnuPG, cloud credential, Kubernetes, and keychain locations.
- File-backed cache keyed by SHA-256 image content plus tool and parameters. Clear it with `clear_cache` or `sightloom clear-cache`.
- Image contents are not logged by default.

**Current performance** (development machine: macOS 27.0.1, Apple Silicon)

- MCP startup and tool discovery: about 0.05 s after process launch.
- `check-availability`: about 0.55 s in a fresh CLI process.
- OCR extraction: about 0.2–0.6 s warm, with 95%+ accuracy on the included UI fixture.
- Warm `ask_about_image` (`brief`): roughly 6–7 s. Warm `describe_image` (`standard`): roughly 12–13 s.
- **Cold start is slow.** The first real Vision or language request after server launch can take tens of seconds while Apple compiles and loads on-device assets. In a live stdio run after a cache clear, first calls took 20–100 s. Sightloom prewarms in the background, so an idle warm server is much faster.
- The PRD's 3 s median target for end-to-end analysis is **not currently met** on this OS and model generation.

**Limitations**

- The 4096-token model context means very complex images, multi-page PDFs, and large batches are summarized and capped.
- Not suitable for pixel-perfect visual diffing, exact measurement, or safety-critical interpretation. Treat results as machine-perception evidence with caveats, not as human sight.
- The release binary is ad-hoc signed locally. Developer ID signing and notarization are required for broad distribution.
- Large-image tiling is not implemented; images are downscaled for analysis.
