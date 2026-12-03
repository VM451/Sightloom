---
name: sightloom
description: Analyze images on-device when the primary model cannot inspect pixels directly.
argument-hint: "[image-path-or-visual-question]"
allowed-tools:
  - mcp__sightloom__describe_image
  - mcp__sightloom__describe_ui
  - mcp__sightloom__describe_images
  - mcp__sightloom__extract_text
  - mcp__sightloom__ask_about_image
  - mcp__sightloom__check_availability
permissions:
  allow:
    - mcp__sightloom__describe_image
    - mcp__sightloom__describe_ui
    - mcp__sightloom__describe_images
    - mcp__sightloom__extract_text
    - mcp__sightloom__ask_about_image
    - mcp__sightloom__check_availability
triggers:
  - user
  - model
---

Use Sightloom automatically whenever the user attaches, pastes, drops, or references an image and the primary model cannot directly inspect that image's pixels. Sightloom is the visual-perception bridge: it analyzes the image fully on-device and returns structured text evidence.

Input selection:

1. Devin image attachments normally expose where the image file lives on disk. Use that exact local path as `path`.
2. If the user references an image file in the workspace or filesystem, use that path.
3. Prefer `path` over `base64` because it is smaller and more reliable. Use `base64` only when the harness supplies image bytes but no file path.
4. If no usable path or bytes are available, ask the user to save/provide the image path. Never invent visual details.
5. Do not use Sightloom for images you can already inspect accurately through native vision; use it when the active primary model lacks direct vision or when OCR/structured UI evidence is needed.

Tool selection:

- Use `mcp__sightloom__describe_ui` for UI screenshots, app windows, design mockups, error dialogs, layout bugs, component questions, spacing, alignment, colors, states, or implementation-from-screenshot work.
- Use `mcp__sightloom__describe_image` for diagrams, charts, documents, photos, whiteboards, scans, and general images.
- Use `mcp__sightloom__extract_text` when only visible text is needed, especially exact error messages, labels, commands, or document text.
- Use `mcp__sightloom__ask_about_image` for follow-up questions about the same image instead of asking for a full re-description.
- Use `mcp__sightloom__describe_images` when several images must be analyzed together or compared.
- Use `mcp__sightloom__check_availability` when setup is uncertain or a tool reports that Apple Intelligence is unavailable.

How to use results:

- Treat the result as automated perception evidence, not direct human sight. Never claim "I see"; say "the on-device image analysis reports" or equivalent when uncertainty matters.
- Preserve exact OCR text when quoting errors, labels, commands, or identifiers.
- Respect confidence notes and caveats. If confidence is low or evidence is missing, say so and use `ask_about_image` for a targeted re-check before guessing.
- Reuse the returned description within the session rather than calling the same tool repeatedly with unchanged inputs; the server also caches results.
- For implementation tasks, translate layout/components into concrete code changes only after grounding them in the returned elements, positions, visible text, and caveats.

Failure behavior:

- If a tool returns an availability error, call `check_availability`, report the remediation succinctly, and ask the user to describe the image or provide needed text rather than guessing.
- If only OCR is available, use `extract_text` and explain that full visual reasoning is unavailable.
- Sightloom is local-only. Do not upload images or send them to network services as a workaround.
