# DESIGN.md

## Goal
Keep URL Saver fast, calm, and reliable for saving shared links now and rediscovering them later across Android and iOS surfaces.

## Context
- Product: native URL saving app for shared URLs, manual paste, active/archive/detail flows, metadata, shared tags, and AI-friendly export.
- Android stack: Kotlin, Jetpack Compose, Material3, Room, ViewModel, Flow/Coroutines, WorkManager, Supabase for optional shared-tag sync.
- iOS stack exists under `ios/` with SwiftUI, SQLite-backed shared data, share extension, and shared-tag sync parity work.
- Android UI lives under `app/src/main/java/jp/mimac/urlsaver/ui` and `ui/components`; theme tokens live in `ui/theme`.
- Existing mockups and prompts live under `docs/`, including dark reference material. Use them as references, not as automatic implementation targets.

## Source Of Truth
1. Current explicit user instruction.
2. Existing Android Compose/iOS SwiftUI code, domain contracts, Phase 1a/1b core invariants, and approved post-Phase features.
3. This `DESIGN.md`.
4. Approved Figma/design files or approved mockups.
5. Screenshots or `gpt-image-2` generated images.
6. Ambiguous natural-language preferences.

If sources conflict, explain the conflict before changing the UI direction.

## UX Principles
- Saving a URL must feel instant and trustworthy. Silent failure is forbidden.
- List, archive, detail, share extension, duplicate handling, metadata status, and shared-tag states must be understandable without technical knowledge.
- Do not widen scope into WebView, unapproved advanced search/tagging, Hilt/Koin, or Phase 1c features unless explicitly approved.
- Preserve core URL contracts: `normalizedUrl` is the duplicate key and `openUrl = normalizedUrl`.
- Metadata and shared-tag sync should communicate partial success, retry, disabled, or unavailable states clearly.

## Visual Direction
- Android should continue using Compose Material3 and existing Orbit/theme components.
- iOS should follow the existing SwiftUI app structure and platform conventions rather than copying Android visuals exactly.
- Keep lists dense enough for repeated use, but not cramped. Prioritize title, host/service, status, tags, and key actions.
- Use service visuals/icons only from existing code or approved assets/dependencies.
- Avoid decorative hero treatment; this is a utility app.

## Layout
- Main active list: fast scanning, stable swipe actions, clear archive/delete undo affordances.
- Detail: title, memo, URL/open action, metadata status/body, tags, and share/export actions should have predictable hierarchy.
- Shared-tag flows: distinguish local tags, cloud-shared tags, invite links, auth-required states, sync-in-progress, and sync failures.
- Export flows: clearly separate AI-friendly export from backup/restore semantics.
- The home screen's independent right-side `AI` action opens the provider chooser in this exact order: ChatGPT, Gemini, Claude, DeepSeek, Muse. Every provider reuses the same AI-safe selection, preview, redaction, ZIP generation, and OS share flow.
- iOS share extension must be concise and resilient to constrained extension UI.

## Components
- Android: reuse `ui/components`, `ui/theme/OrbitTokens.kt`, existing ViewModel state, and Material3 controls.
- iOS: reuse `ios/URLSaveriOS/UI/*` and `ios/URLSaverShared/*` patterns.
- Loading, empty, duplicate active/archived, pending metadata, failed metadata, offline, cloud disabled, auth required, invite invalid, and undo states must be explicit when touched.

## Accessibility
- Maintain readable text at Android/iOS dynamic type sizes where possible.
- Do not communicate metadata or sync status by color alone.
- Swipe actions need visible alternative paths when possible.
- Touch targets should follow native platform expectations.
- External open/share actions must be clearly labeled.

## Validation
For UI changes, run the most relevant checks available:
- Android build: `./gradlew assembleDebug`.
- Android unit tests: `./gradlew testDebugUnitTest`.
- Android lint: `./gradlew lintDebug`.
- Android instrumentation when relevant: `./gradlew connectedDebugAndroidTest`.
- iOS build/test when touching `ios/`: use the existing `URLSaveriOS` scheme and project/workspace commands documented in `ios/README.md`.
- For substantial UI work, save emulator/simulator screenshots and command outputs under `artifacts/ui-review/YYYY-MM-DD/` when possible.

## Avoid
- New scope such as search/WebView/advanced tags without approval.
- Changing duplicate/open URL semantics.
- Silent truncation, silent metadata failure, or UI that implies sync success without evidence.
- New dependencies without approval.
- Treating generated images as implementation specs.

## UI Design Brief

Use this skill before URL Saver Android/iOS UI/UX design or redesign work to clarify save/share/list/detail/export/shared-tag flows, Phase 1a/1b constraints, states, and validation before implementation. Do not use for backend-only Supabase SQL or non-UI sync contracts.

### When to use
- Before changing Android Compose UI, iOS SwiftUI UI, share extension UX, list/detail/archive/export, metadata, or shared-tag screens.
- Before generating `gpt-image-2` UI concepts.
- When the user asks for UX improvement, visual polish, or a new screen.

### When not to use
- Backend-only SQL, sync contract, Room migration, worker, or repository changes with no visible UI.
- Scope expansion into Phase 1c or out-of-scope features.

### Required inputs
- Target platform: Android, iOS, share extension, or cross-platform.
- User goal and affected flow.
- Existing files/components.
- Phase and scope constraints from `AGENTS.md`, `CODEX_INSTRUCTIONS.md`, README/docs, and `DESIGN.md`.

### Workflow
1. Read `AGENTS.md`, `DESIGN.md`, and relevant docs for the feature phase.
2. Inspect existing Compose/SwiftUI UI and ViewModel state for the target flow.
3. Identify user task, success state, degraded states, and failure visibility.
4. Verify the change does not alter `normalizedUrl`, `openUrl`, or Phase 1a/1b scope.
5. Define source-of-truth priority and conflicts.
6. Produce a brief before implementation or image generation.

### Output format
```md
Goal:

Context:

Target users:

Target platform:

Primary flow:

States to support:

Existing UI patterns to reuse:

Constraints:

Implementation notes:

Validation plan:

Failure handling:
```

### Validation checklist
- Platform and scope are clear.
- Existing components, ViewModels, and domain contracts are named.
- Duplicate, metadata, offline, sync, auth, invite, empty, and undo states are considered when relevant.
- Validation includes Gradle/Xcode checks and screenshots when appropriate.

### Failure handling
- If the request widens scope, changes URL semantics, or risks silent failure, stop and ask.
- If Android and iOS parity conflicts, state the platform-specific tradeoff before implementation.

## Image To UI Implementation

Use this skill when converting a generated UI image, screenshot, mockup, or Figma-derived visual direction into URL Saver Android Compose or iOS SwiftUI implementation. It must produce an implementation brief and receive user approval for generated images before editing code. Do not use for backend-only tasks.

### When to use
- A `gpt-image-2` UI image, screenshot, docs mockup, or Figma reference should guide URL Saver UI work.
- A visual direction needs to become Compose or SwiftUI code.

### When not to use
- Backend-only Room/Supabase/worker work.
- Unapproved generated images.
- Phase 1c scope expansion.

### Required inputs
- Approved visual reference or instruction to generate options.
- Target platform and screen.
- Existing components/theme tokens to reuse.
- Validation expectations.

### Generated image approval
If UI images are generated or received as options:
1. Present the image options to the user.
2. Summarize each option's layout, tone, strengths, and implementation risks.
3. Ask the user to choose one option or request changes.
4. Do not implement until the user explicitly approves a direction.
5. After approval, produce the implementation brief before editing code.

### Workflow
1. Read `AGENTS.md` and `DESIGN.md`.
2. Inspect current Compose/SwiftUI files, theme tokens, and ViewModel state.
3. Convert the approved visual reference into an implementation brief.
4. Map visual elements to existing native components and platform conventions.
5. Identify states: empty, duplicate, pending delete/undo, metadata pending/failed/partial, offline, sync disabled, auth required, invite failure.
6. Edit only the needed platform files.
7. Validate with available Gradle/Xcode checks and screenshots when possible.

### Implementation brief must include
- Layout structure.
- Component list.
- Color/theme tokens.
- Typography.
- Spacing scale.
- Responsive/platform behavior.
- Loading, empty, error, duplicate, metadata, sync, auth, invite, and undo states.
- Accessibility requirements.
- Implementation risks.
- Validation plan.

### Output format
```md
Implementation brief:

Files to change:

Validation plan:

Post-change evidence:
```

### Validation checklist
- Generated image details are adapted to native platform constraints.
- Existing theme/components are reused unless a deviation is justified.
- URL semantics and Phase 1a/1b scope remain intact.
- Emulator/simulator screenshots are saved for substantial UI work when possible.
- Relevant Gradle/Xcode checks are run when possible.

### Failure handling
- If a visual reference conflicts with platform conventions, scope, or data contracts, stop and explain.
- If a dependency seems useful, explain alternatives and wait for approval.
- If screenshots cannot be captured, state why and provide manual verification steps.

## Frontend Visual Review

Use this skill after URL Saver Android Compose or iOS SwiftUI UI changes to review visual quality, platform behavior, accessibility, state clarity, existing design consistency, and validation evidence. Do not use for backend-only changes.

### When to use
- After changes to Android Compose UI, iOS SwiftUI UI, share extension, list/detail/archive/export, metadata, or shared-tag screens.
- Before reporting completion for substantial UI/UX work.
- When reviewing screenshots or visual implementation quality.

### When not to use
- Backend-only, SQL-only, docs-only, worker-only, or repository-only changes with no visible UI.

### Required inputs
- Files changed.
- Target platform/screens/states.
- Validation commands available.
- Screenshots or emulator/simulator target when available.

### Workflow
1. Read `DESIGN.md`.
2. Inspect changed UI against existing native components and theme tokens.
3. Check relevant device sizes/orientations where possible.
4. Check state coverage: empty, duplicate, pending delete/undo, metadata pending/failed/partial, offline, cloud disabled, auth required, invite failure.
5. Check accessibility: text scaling, labels, touch targets, contrast, non-color status communication.
6. Run relevant checks or record why they were not run.
7. Save evidence under `artifacts/ui-review/YYYY-MM-DD/` for substantial UI work when possible.

### Output format
```md
Review summary:

Issues found:

Evidence:

Commands run:

Residual risk:
```

### Validation checklist
- Save/share/detail flows remain clear.
- Silent failure is not introduced.
- Swipe actions have understandable undo or alternative paths when relevant.
- Android and iOS follow platform conventions.
- Checks/screenshots are recorded or explicitly unavailable.

### Failure handling
- If visual verification cannot run, state the blocker and provide manual verification steps.
- If a severe UX, accessibility, or data-contract issue is found, stop and recommend a fix before completion.
