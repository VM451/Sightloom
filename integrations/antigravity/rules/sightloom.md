---
description: On-device image understanding via the Sightloom MCP server — use whenever the user shares an image or asks about visual content you cannot inspect directly.
---

Sightloom is installed as a local MCP server (`sightloom`, stdio) that analyzes images fully on-device with Apple Intelligence and Apple Vision — no network calls, no uploads. Its tools:

- `describe_image` — structured description of diagrams, charts, documents, photos, whiteboards, scans.
- `describe_ui` — UI screenshots, app windows, mockups, error dialogs, layout/components/colors/states.
- `extract_text` — OCR-only visible text in reading order (exact errors, labels, commands).
- `ask_about_image` — answer one targeted follow-up question about an image.
- `describe_images` — analyze several images together or compare them (batch).
- `check_availability` — report Apple Intelligence / vision capability and setup issues.
- `clear_cache` — delete the local analysis cache (never deletes user images).

Use Sightloom automatically whenever the user attaches, pastes, drops, or references an image and you cannot directly inspect its pixels:

1. Prefer a local file `path` over `base64`; use `base64` only when only image bytes are available. If neither exists, ask for the image path — never invent visual details.
2. Pick the tool by content: `describe_ui` for UI/screenshots/mockups/errors, `describe_image` for general images, `extract_text` when only text is needed, `ask_about_image` for follow-ups on the same image, `describe_images` for batches.
3. Treat results as on-device analysis evidence, not direct sight — say "the image analysis reports" when it matters. Preserve exact OCR text for errors, labels, and identifiers.
4. If a tool reports Apple Intelligence unavailable, call `check_availability`, report the fix succinctly, and ask the user for a description instead of guessing. Sightloom is local-only: never upload images or send them to network services as a workaround.
