# Sightloom verification evidence

Date: 2026-12-03 development-machine verification (host clock output may render some test timestamps unusually because of local calendar settings).

## Environment

- macOS 27.0.1, arm64 Apple Silicon
- Swift 6.4.2 / Xcode 27.2 SDK
- Apple Intelligence available
- `SystemLanguageModel` capabilities: vision, guided generation, tool calling
- Model context size: 4096 tokens

## Passed checks

- `swift build`: green.
- `swift test`: **74 tests passed, 0 failed** (62 `SightloomCoreTests` + 12 `SightloomMCPTests`), about 1.5 s of test execution after a warm build.
  - Core, newly covered: PDF rendering with page limits and corrupt-PDF errors, downscaling, multi-format decoding (PNG, JPEG, TIFF, GIF), path allow-listing and sensitive-directory blocking, LRU cache eviction with recency refresh, attachment cache isolation, markdown rendering and truncation, configuration precedence, all 14 error descriptions, and multi-category Vision OCR.
  - Core, retained: input validation, partial config decoding, detail budgets, PNG hash stability, dominant colors, fixture OCR, compact summaries, cache key behavior, cache round trip/clear, benchmark scoring.
  - MCP: tool schemas and annotations, `extract_text` via base64 and data URL, caching through `clear_cache`, tool errors for invalid and conflicting inputs and unknown tools, and OCR through `InMemoryTransport`.
- `./Scripts/verify.sh`: passed end-to-end against the freshly rebuilt release binary (74 Swift tests, `check-availability` reporting `available`, and a stdio MCP `initialize` / `tools/list` / `extract_text` smoke test).
- Live stdio MCP exercise against `bin/sightloom` passed for all seven tools: `check_availability`; `extract_text` on `ui-settings.png`; `describe_ui` on `error-dialog-00.png`; `describe_image` on `diagram-pipeline-00.png`; `ask_about_image` on `ui-settings.png` (answer: Save Changes is blue); `describe_images` batch on two images; and `clear_cache`. A nonexistent path returned `isError: true` and the protocol stayed healthy for subsequent calls. These were first calls after `clear_cache`, so they are uncached, cold-start timings: 55 s, 27 s, 100 s, 20 s, and 49 s respectively.
- Release binary: `bin/sightloom`, arm64, 8,082,616 bytes (7.7 MiB) after `./Scripts/build-plugin-binary.sh release` (under the 20 MB PRD footprint target).
- `./bin/sightloom check-availability`: available; runtime approximately 0.55 s.
- Automatic OCR on the UI fixture extracted all six expected strings with confidence 1.00.
- Raw stdio MCP initialize/tools/call flow succeeded for all advertised tools.
- A generated 100-case deterministic benchmark corpus now exists under `Benchmarks/Corpus` with ground-truth text, facts, questions, and forbidden claims.
- Full OCR-only benchmark: 100/100 cases completed, mean character accuracy **99.3%**, median OCR latency **116 ms**, 0 errors. Result: `Benchmarks/Results/ocr-only.json`.
- Real Devin plugin installation succeeded:
  - `devin plugins install --local --yes .`
  - `devin plugins list` shows `sightloom v0.1.0`
  - `devin plugins info sightloom` shows the skill and MCP server command.
- Real Devin agent end-to-end check succeeded. A print-mode Devin run was asked to analyze `Tests/Fixtures/ui-settings.png` using the local on-device capability and answer only the button color. The agent automatically chose `mcp_call_tool` with server `sightloom`, tool `ask_about_image`, and the correct image path. Sightloom answered that the Save Changes button is blue with high confidence; Devin's final answer was `Blue.` Transcript evidence: `/tmp/sightloom-devin-export.jsonl` on the verification machine.

## Latency measurements

Representative MCP measurements on the development machine:

- initialize/tool discovery: ~0.05 s
- warm `ask_about_image` (`brief`): ~6.4-6.9 s end to end
- warm `describe_image` (`standard`): ~12.8 s end to end
- warm perception stage after Vision assets are loaded: ~0.22-0.35 s
- cold/first real perception request immediately after server launch: observed ~37-45 s while Apple model/compiler assets load
- CLI automatic OCR fixture extraction: ~0.55 s in a fresh process; ~0.02 s for a cache/content repeat

Conclusion: warm OCR meets the intended fast-path budget, but multimodal generation does not meet the PRD target of median end-to-end latency under 3 s on macOS 27.0.1. The implementation now measures stage timings and token usage in structured MCP output so future OS/model/hardware comparisons can be made objectively.

## Important resolved implementation facts

- Foundation Models on macOS 27 natively accepts image attachments; the service uses direct multimodal prompting and supplements it with exact Vision facts.
- `ContextOptions(reasoningLevel:)` / dynamic reasoning profiles caused `The model doesn't support the requested capability` with image attachments in testing and are intentionally not used.
- OCR defaults to Vision automatic language detection. Explicit languages remain configurable.
- Reused language sessions have transcripts reset after each request to prevent context accumulation across independent images.
- The server prewarms both a realistic Vision image and the multimodal language path in the background.

## Remaining gaps before catalog/release quality

1. Pasted-image handoff: Devin CLI print mode has no image-attachment flag, so the exact representation of a user-pasted `[Image #1]` (path vs bytes vs neither) still needs an interactive Desktop/CLI session test.
2. Auto-invocation rate: one successful explicit-image-path invocation is evidence, not the 90% metric. A repeated benchmark is needed.
3. Generation/question benchmark: the harness and 100-case corpus are implemented; a full multimodal run still needs sufficient uninterrupted time and OS/model comparisons.
4. Cold-start model compilation remains the largest latency risk.
5. Release packaging is ad-hoc signed locally. Developer ID signing and notarization are required for broad distribution.
6. PDF rendering and multi-format decoding now have unit coverage. Large-image tiling (images are downscaled for analysis, not tiled) and batch comparison quality still lack fixture coverage.
