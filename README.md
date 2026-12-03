# Sightloom

Sightloom is a local Devin plugin and stdio MCP server that gives text-only coding agents practical image understanding on macOS. It analyzes screenshots, UI mockups, diagrams, documents, and other images entirely on-device with Apple Foundation Models and Apple Vision.

No image, extracted text, or generated description is sent to a network service by Sightloom.

## Requirements

- macOS 27 or newer on Apple Silicon
- Apple Intelligence enabled and the system model downloaded
- A system model with the vision capability
- Devin CLI/Desktop with local plugin support

Check the machine with:

```sh
./bin/sightloom check-availability
```

## Install in Devin

From this repository checkout:

```sh
./Scripts/build-plugin-binary.sh release
devin plugins install --local --yes .
devin plugins info sightloom
```

The plugin manifest starts `./bin/sightloom serve` over stdio and installs the `sightloom` skill. MCP tools are exposed through Devin's MCP bridge as server `sightloom`, including `describe_image`, `describe_ui`, `extract_text`, `ask_about_image`, `describe_images`, `check_availability`, and `clear_cache`.

For a catalog/git installation, the `bin/sightloom` arm64 binary must be present in the distributed plugin bundle or produced by the install workflow. The local development binary is currently ad-hoc linker-signed; notarized distribution remains release packaging work.

## CLI usage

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

Supported inputs are PNG, JPEG, HEIC/HEIF, WebP, GIF (first frame), TIFF, and PDF (first pages, rendered as images). Paths and base64/data-url payloads are supported by the MCP tools; paths are preferred.

## Configuration

Sightloom works with no configuration. Optional JSON can be supplied through, in precedence order:

1. `SIGHTLOOM_CONFIG_JSON` (inline JSON)
2. `SIGHTLOOM_CONFIG` (path to JSON)
3. `$PLUGIN_DATA/config.json` when `PLUGIN_DATA` exists
4. `~/.config/sightloom/config.json`

Example:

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

`includeImageAttachments` defaults to true for maximum visual grounding. Set it to false to force a facts-only two-stage prompt when you want to compare speed/accuracy or avoid image attachment overhead. An empty `ocrLanguages` uses Vision automatic language detection. Set explicit BCP-47 identifiers for predictable OCR in multilingual environments. `allowedRoots` defaults to the user home, `/Volumes`, temporary directories, and the server working directory while blocking sensitive credential locations; set narrower roots for stricter deployments.

## Development

```sh
swift build
swift test
./Scripts/build-plugin-binary.sh release
./Scripts/verify.sh
```

`./Scripts/verify.sh` runs `swift test` (through `agent-heavyweight` when present), `./bin/sightloom check-availability`, and a stdio MCP smoke test (`initialize`, `tools/list`, `extract_text`). Run `build-plugin-binary.sh release` first so `bin/sightloom` exists.

The package has three products/target layers:

- `SightloomCore`: loading, security checks, perception extraction, language generation, rendering, cache, configuration
- `SightloomMCP`: MCP tool catalog and stdio server
- `sightloom`: executable CLI

The Swift Testing suite has 74 tests (62 `SightloomCoreTests` + 12 `SightloomMCPTests`), all fast and deterministic, with no Foundation Models inference:

- Image loading: file, raw base64, and `data:` URL inputs with identical content hashes; invalid, empty, oversized, corrupt, missing, and directory inputs.
- Security: path allow-listing against custom roots, and blocking of sensitive directories (`.ssh`, `.aws`, `.gnupg`, `.kube`, keychains) even inside an allowed root.
- Formats: PNG, JPEG, TIFF, and GIF decoding; downscaling to the configured dimension; PDF rendering with page limits; corrupt PDF errors.
- Rendering: markdown sections for descriptions, UI, answers, comparisons, OCR, fallback, and availability; output truncation.
- Cache: size-based LRU eviction, recency refresh on read, key order independence, corrupt-entry handling, and cross-mode isolation of attachment-dependent results.
- Configuration: `SIGHTLOOM_CONFIG_JSON` / `SIGHTLOOM_CONFIG` / `PLUGIN_DATA` precedence, cache directory and allowed-root resolution, and all 14 `SightloomError` descriptions.
- Perception: dominant colors (solid colors and a two-color split) and Vision OCR on error-dialog, diagram, and mockup benchmark cases; benchmark scoring.
- MCP: tool schemas (strict `additionalProperties`, annotations, required fields), `extract_text` via base64 and data URLs, caching through `clear_cache`, and tool-error responses for invalid input and unknown tools.

### Benchmark corpus

`Benchmarks/Corpus/benchmark.json` contains 100 deterministic synthetic cases across UI screenshots, mockups, error dialogs, charts, diagrams, handwriting, and photo-like scenes, each with ground-truth text, facts, questions, acceptable answers, and forbidden claims. Regenerate it with `python3 Benchmarks/generate_corpus.py` (a development asset-generation step; the plugin runtime remains pure Swift).

```sh
# Fast corpus/OCR validation
sightloom benchmark --ocr-only

# Representative smoke run
sightloom benchmark --limit 10 --skip-questions

# Full generation + question benchmark
sightloom benchmark --output Benchmarks/Results/full.json
```

The current full OCR-only run completed all 100 cases with 0 errors, mean character accuracy 99.3%, and median OCR latency 116 ms. One small bar-chart case was the main outlier at 64.1%; all other categories were at or near 100%.

## Privacy and security properties

- Fully on-device analysis through Apple frameworks; Sightloom itself makes no network calls.
- Read-only image loading with input-size, type, page-count, batch-count, cache-size, and output-length limits.
- Path allow-listing plus explicit blocks for credential-oriented locations such as SSH, GnuPG, cloud credentials, Kubernetes config, and keychains.
- File-backed cache keyed by SHA-256 image content plus tool/parameters; clear it with `clear_cache` or `sightloom clear-cache`.
- Image contents are not logged by default.

## Current performance and limitations

Measured on the development machine (macOS 27.0.1, Apple Silicon):

- MCP startup/tool discovery: about 0.05 s after process launch.
- `check-availability`: about 0.55 s in a fresh CLI process.
- OCR fixture extraction: about 0.2-0.6 s warm and 95%+ accurate on the included UI fixture.
- Warm targeted visual question answering: roughly 6-7 s.
- Warm standard full descriptions: roughly 12-13 s for verbose output.
- The first real Vision/language request immediately after server launch can take tens of seconds while Apple compiles/loads on-device assets. Sightloom prewarms both Vision and the multimodal model in the background, so an idle warm server is much faster, but the PRD's 3 s median target is **not currently met** on this OS/model generation.

The small 4096-token model context means very complex images, multi-page PDFs, and batches are summarized and capped. Sightloom is not suitable for pixel-perfect visual diffing, exact measurement, or safety-critical interpretation. Results include caveats and should be treated as machine-perception evidence rather than human sight.

## Verification evidence

See `docs/verification.md` for the current local verification transcript summary and known gaps.
