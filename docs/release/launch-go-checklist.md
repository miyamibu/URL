# Launch GO Checklist

## Goal
Drive the repo from `LAUNCH_READY_REPO` through manual `STAGING_GO`, `INTERNAL_TEST_GO`, and final `LAUNCH_GO` without mixing external console actions into repo-local readiness.

## 0. Zero-cost infrastructure gate

- [x] Check:
  - Owner: Release owner / Infrastructure owner
  - Command / Console: Verify every production and failover provider against `monthly_fixed_cost = 0`, including the provider plan screen, free-tier limits, and overage behavior. For Railway, only `Free` is permitted; `Hobby`, `Pro`, Enterprise, card entry, and subscription actions are prohibited.
  - Expected result: Every required production path runs on a $0/month plan with no fixed minimum and no automatic paid overage. A free-tier outage or limit has a tested $0 failover or a clearly bounded `NOT_VERIFIED` state; paid upgrade is not a launch prerequisite.
  - Evidence to save: Sanitized plan/usage screenshot or primary-source URL, provider/service name, capture timestamp, free limits, overage behavior, and production smoke result. Never save card data or secret values.
  - Stop if: Any required/recommended path depends on a paid plan, fixed minimum, paid overage, card registration, or an unverified billing assumption. Redesign to a free provider, client/local execution, or failover before launch; do not request a paid upgrade.
  - Current evidence: `artifacts/production-go/2026-08-26/production/youtube-zero-cost-production.md` — Railway Free and Render Free public production smokes passed with no paid-plan/card/subscription action.

## 1. Pre-commit / diff freeze

- [ ] Check:
  - Owner: Release owner
  - Command / Console: `git status --short && git diff --check && bash scripts/check_launch_readiness.sh`
  - Expected result: Only intentional launch/release diffs; no whitespace errors; readiness script passes.
  - Evidence to save: Terminal log in a local release evidence folder outside git or approved artifacts folder.
  - Stop if: Unexpected source changes, generated root ZIP, `.env.production`, invalid docs reference, or actual secret appears.

- [ ] Check:
  - Owner: Release owner
  - Command / Console: Review `docs/release/repo-go-evidence.md`
  - Expected result: REPO_GO proof is current enough for this launch train.
  - Evidence to save: Timestamped release decision note.
  - Stop if: Evidence predates meaningful code/config changes.

## 2. Android internal testing

- [ ] Check:
  - Owner: Android release owner
  - Command / Console: `./gradlew testDebugUnitTest lintDebug assembleDebug`
  - Expected result: Build and validation pass.
  - Evidence to save: Gradle summary and versionCode/versionName.
  - Stop if: Test/lint/build fails or app ID is not `jp.miyamibu.urlalbum`.

- [ ] Check:
  - Owner: Android release owner
  - Command / Console: Play Console internal testing upload, following `docs/release/android-internal-testing-checklist.md`
  - Expected result: Internal testing build available to testers.
  - Evidence to save: Play Console build/version screenshot.
  - Stop if: Data Safety, signing, tester access, or package identity mismatch appears.

## 3. iOS TestFlight

- [ ] Check:
  - Owner: iOS release owner
  - Command / Console: `xcodebuild -project ios/URLSaveriOS.xcodeproj -scheme URLSaveriOS -configuration Release CODE_SIGNING_ALLOWED=NO clean build`
  - Expected result: Code compiles without signing.
  - Evidence to save: xcodebuild success log.
  - Stop if: Swift compile, schema, entitlement, or bundle ID mismatch appears.

- [ ] Check:
  - Owner: iOS release owner
  - Command / Console: App Store Connect upload/TestFlight, following `docs/release/ios-testflight-checklist.md`
  - Expected result: Internal TestFlight build processing and installable.
  - Evidence to save: App Store Connect build/version screenshot.
  - Stop if: signing/provisioning mismatch, privacy manifest issue, or Share Extension failure appears.

## 4. MCP staging

- [ ] Check:
  - Owner: Web/MCP owner
  - Command / Console: Follow `docs/release/staging-deploy-checklist.md`
  - Expected result: Staging HTTPS MCP endpoint exists and is disabled until explicitly enabled.
  - Evidence to save: endpoint URL, env var list without values, deploy ID.
  - Stop if: production secrets are pasted into repo, noauth data is exposed, or endpoint is HTTP.

- [ ] Check:
  - Owner: Web/MCP owner
  - Command / Console: `bash scripts/smoke_mcp_staging.sh`
  - Expected result: disabled/noauth/invalid token checks are safe; authenticated staging search/fetch behave as read-only.
  - Evidence to save: sanitized smoke log.
  - Stop if: raw body, token, prompt, shared-tag default inclusion, write side effect, or unbounded external call appears.

## 5. OpenAI Developer Mode

- [ ] Check:
  - Owner: OpenAI app owner
  - Command / Console: Follow `docs/ai/openai-apps-developer-mode-test-plan.md`
  - Expected result: Developer Mode app connects to staging MCP and returns expected read-only outputs.
  - Evidence to save: screenshots of connector settings and test prompt responses.
  - Stop if: Developer Mode unavailable, connector uses production unintentionally, auth fails open, or write tools appear.

## 6. Privacy / policy

- [ ] Check:
  - Owner: Privacy/store owner
  - Command / Console: Follow `docs/release/privacy-policy-and-store-disclosure-checklist.md`
  - Expected result: Privacy Policy, Data Safety, App Privacy, and review notes match actual data flow.
  - Evidence to save: final disclosure text and console screenshots.
  - Stop if: AI/MCP data use is misstated, manual handoff is confused with provider/API processing, shared-tag/raw body handling is incorrect, known-pattern masking/unknown-secret confirmation is missing, or current store-form definitions were not reviewed for the submitted binary.

## 7. Production secrets

- [ ] Check:
  - Owner: Infrastructure owner
  - Command / Console: Follow `docs/release/production-secrets-and-flags.md`
  - Expected result: Secrets are entered only in external secret stores; no real values in git/chat/logs.
  - Evidence to save: secret name list only, not values.
  - Stop if: `.env.production` or real secret values appear in repo.

## 8. Feature flags / kill switch

- [ ] Check:
  - Owner: Release owner
  - Command / Console: Verify AI and MCP flags in hosting/mobile build settings.
  - Expected result: AI Transparency and provider/MCP sync remain off or unavailable in normal Release UI; MCP can be disabled immediately. The separately documented manual `ChatGPTに聞く` export entry may remain visible because it uses local ZIP + OS share and no API/OAuth.
  - Evidence to save: sanitized settings screenshots or command output.
  - Stop if: normal public UI exposes unapproved Debug/provider UI, manual handoff bypasses preview/explicit confirmation, or MCP cannot be disabled quickly.

## 9. Real device QA

- [ ] Check:
  - Owner: QA owner
  - Command / Console: Follow `docs/release/manual-qa-matrix.md`
  - Expected result: Pixel 9a and iPhone/TestFlight flows pass.
  - Evidence to save: screenshots/videos/logs per matrix row.
  - Stop if: crash, data loss, share-sheet failure, export leak, known-pattern leak, missing unknown-secret warning/confirmation, or feature flag violation appears.

## 10. Rollback

- [ ] Check:
  - Owner: Release owner
  - Command / Console: Review `docs/release/rollback-plan.md`
  - Expected result: AI/MCP/store rollback steps are understood before launch.
  - Evidence to save: rollback owner and contact path.
  - Stop if: there is no tested path to disable MCP or remove a bad build from testers.

## 11. Final launch decision

- [ ] Check:
  - Owner: Release owner
  - Command / Console: Compare evidence against `docs/release/launch-status-model.md`
  - Expected result: `STAGING_GO` and `INTERNAL_TEST_GO` are achieved; privacy/store/OpenAI stop conditions clear; the zero-cost evidence proves `monthly_fixed_cost = 0` for every required production path.
  - Evidence to save: final `LAUNCH_GO` decision note.
  - Stop if: any stop condition remains unresolved, evidence is stale, or a paid infrastructure plan is required/recommended.

## AI Release Gate Skill

Use this skill when changing AI-friendly export, ChatGPT personal-link sync, MCP, OpenAI Apps SDK integration, or AI transparency docs for りんばむ.

### Goal
Keep AI-facing changes read-only, redacted, and release-gated unless the owner explicitly approves a production action.

### Required context
- Read `docs/ai/feature-inventory.md`.
- Read `docs/ai/privacy-data-flow.md`.
- Read `docs/ai/ai-receipt.md` for Preview/Receipt/Draft/Diff changes.
- Read `docs/ai/redaction-policy.md` for raw-body/prompt/secret boundaries.
- For export changes, read `docs/ai/ai-safe-export-contract.md`.
- For MCP changes, read `docs/ai/mcp-readonly-contract.md`, `docs/ai/mcp-tools.md`, and `docs/ai/mcp-auth.md`.
- For launch-readiness work, read `docs/release/launch-go-checklist.md`, `docs/release/launch-status-model.md`, `docs/release/staging-deploy-checklist.md`, `docs/release/manual-qa-matrix.md`, `docs/release/rollback-plan.md`, `docs/ai/mcp-staging-smoke-test.md`, `docs/ai/openai-apps-developer-mode-test-plan.md`, and `docs/ai/openai-submission-readiness.md`.

### Constraints
- Do not expose raw `fetchedBody`, raw prompts, secrets, tokens, local paths, or raw DB UUIDs.
- Do not add MCP write tools without explicit approval and a new contract.
- Do not deploy, submit to OpenAI, commit, push, or change production secrets without explicit approval.
- Keep shared-tag entries AI-ineligible by default unless a future owner-approved opt-in flow exists.
- Keep Receipt/Draft/Diff local-only. Receipt stores metadata and bucketed request/response sizes only.
- Keep MCP default disabled unless `URLSAVER_MCP_ENABLED=true`; auth and user boundary are mandatory.
- Treat production deploy, OAuth registration, OpenAI submission, store submission, production secrets, and live/store recheck as Manual steps, not repo-internal blockers.
- Login with ChatGPT remains Docs only / adoption review; do not wire it as app login.
- Do not use YouTube/TikTok/X unofficial video download or headless/browser resolver as the default link-death solution.

### Validation
- Android export/transparency: `./gradlew testDebugUnitTest --tests jp.mimac.urlsaver.ExportRepositoryTest --tests jp.mimac.urlsaver.AiTransparencyPolicyTest --tests jp.mimac.urlsaver.AiTransparencyRepositoryTest --tests jp.mimac.urlsaver.LinkDeathInsuranceContractTest`
- iOS export/transparency: `xcodebuild ... build-for-testing` and `test-without-building` on a dedicated simulator when possible.
- MCP: `python3 scripts/verify_mcp_contract.py`
- Web: `cd web/admin && npm run typecheck`
- Release hygiene: `bash scripts/check_release_hygiene.sh`
- Launch readiness: `bash scripts/check_launch_readiness.sh`

### Failure handling
- If any validation cannot run, state the exact reason.
- If a raw data leak, unconfirmed Diff apply, noauth MCP data, or write path is found, mark the repo `NO_GO_INTERNAL`.
- If only CoreSimulator Busy/preflight remains after build-for-testing passes, report `NOT_VERIFIED` instead of treating it as internal code failure.

## iPhone Device Install

Use this skill whenever installing りんばむ on a physical iPhone. Prefer the previously signed Debug-iphoneos .app route with devicectl before trying a fresh Xcode device build.

### Goal
Install りんばむ on the paired physical iPhone without getting blocked by Xcode account or provisioning setup when a usable signed device build already exists.

### Context
This repo has an iOS project at `ios/URLSaveriOS.xcodeproj`. A direct `xcodebuild` device build can fail with missing Xcode account or provisioning profiles, even when a previously signed `Debug-iphoneos/URLSaveriOS.app` is still installable.

The canonical current app identity is:
- Bundle ID: `com.mibu.codebridge.ios`.
- Share extension Bundle ID: `com.mibu.codebridge.ios.share`.

The historical working route from 2026-05-01 used an old development bundle ID and is no longer the user-facing target:
- Device: iPhone 12 shown by `devicectl` as paired/available.
- Historical Bundle ID: `jp.mimac.urlsaver.ios`.
- Reinstall a signed `.app` from Xcode DerivedData with `xcrun devicectl device install app`.
- Confirm with `xcrun devicectl device info apps`.
- For a fresh current-source physical build, passing `DEVELOPMENT_TEAM=8R3B5675ZJ -allowProvisioningUpdates` allowed Xcode to create/use the local development profile without editing project signing settings.

### Constraints
- Do not edit signing settings, bundle IDs, entitlements, project files, or release configuration just to install on the iPhone unless the user explicitly asks.
- Do not delete DerivedData, provisioning profiles, app data, or old build outputs as part of this flow.
- Prefer an existing signed `Debug-iphoneos` app before attempting a fresh physical-device `xcodebuild`.
- Simulator builds under `Debug-iphonesimulator` cannot be installed on the physical iPhone.
- If multiple signed device apps exist, choose the newest signed `Debug-iphoneos/URLSaveriOS.app`.

### Workflow
1. Find the paired iPhone device identifier:

```bash
xcrun devicectl list devices
```

2. Check whether りんばむ is already installed:

```bash
xcrun devicectl device info apps --device <DEVICE_ID> 2>/dev/null | rg -i 'りんばむ|com\.mibu\.codebridge\.ios' || true
```

3. Find existing physical-device builds:

```bash
find "$HOME/Library/Developer/Xcode/DerivedData" \
  -path '*/Build/Products/Debug-iphoneos/URLSaveriOS.app' \
  -type d 2>/dev/null
```

4. Pick the newest candidate and verify it is signed for iPhoneOS:

```bash
for app in "$HOME"/Library/Developer/Xcode/DerivedData/URLSaveriOS-*/Build/Products/Debug-iphoneos/URLSaveriOS.app; do
  [ -d "$app" ] && stat -f '%Sm %N' -t '%Y-%m-%d %H:%M:%S' "$app"
done | sort

/usr/bin/codesign -dv "<APP_PATH>" 2>&1 | sed -n '1,24p'
```

Expected signs:
- `Identifier=com.mibu.codebridge.ios`
- `Format=app bundle with Mach-O thin (arm64)`
- `TeamIdentifier=...`

5. Install the signed app directly:

```bash
xcrun devicectl device install app --device <DEVICE_ID> "<APP_PATH>"
```

6. Confirm installation:

```bash
xcrun devicectl device info apps --device <DEVICE_ID> 2>/dev/null | rg -i 'りんばむ|com\.mibu\.codebridge\.ios'
```

### Fresh build fallback
Only if no usable signed `Debug-iphoneos` app exists, try a fresh build. First inspect local signing identity:

```bash
security find-identity -p codesigning -v
```

Then try `xcodebuild` with explicit team only when the team/account is known and available:

```bash
xcodebuild \
  -project ios/URLSaveriOS.xcodeproj \
  -scheme URLSaveriOS \
  -configuration Debug \
  -destination 'id=<DEVICE_ID>' \
  DEVELOPMENT_TEAM=8R3B5675ZJ \
  -allowProvisioningUpdates \
  build
```

If this succeeds, install the current signed device build:

```bash
xcrun devicectl device install app \
  --device <DEVICE_ID> \
  "$HOME/Library/Developer/Xcode/DerivedData/<CURRENT_DERIVED_DATA>/Build/Products/Debug-iphoneos/URLSaveriOS.app"
```

If it fails with `No Account for Team` or `No profiles for ... were found`, stop and report that Xcode account/provisioning must be repaired instead of changing project signing settings automatically.

### Done when
- `devicectl device install app` reports `App installed` for `com.mibu.codebridge.ios`.
- `devicectl device info apps` lists `りんばむ    com.mibu.codebridge.ios`.
- Final response says which app path was installed and whether Android was also installed if that was part of the user request.

### Output format
- Install result
- Device ID used
- App path used
- Verification result
- Any remaining signing/profile issue, if relevant

### Failure handling
- If no paired iPhone is available, ask the user to connect/unlock/trust the iPhone and rerun `devicectl list devices`.
- If no signed `Debug-iphoneos` app exists, report that a fresh signed build is needed and include the exact Xcode signing error.
- If install fails despite a signed app, preserve the error output and do not delete or reset DerivedData without explicit approval.
