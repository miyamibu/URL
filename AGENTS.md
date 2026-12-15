# AGENTS.md

## Repository Purpose
Android / iOS / Web / Supabase を含む「共有された URL をあとで開き直す」ための実装を維持する。
Phase 1a/1b の URL 保存契約をコア不変条件として守りつつ、承認済みの検索・自作タグ・共有タグ・AI-friendly export・課金/権限まわりの後続機能は現在機能として扱う。Collection / 保存先 / Android UserLabel は既存データ保護のための互換殻であり、現行のユーザー機能として復活させない。

## Phase 1a Scope
- `ACTION_SEND` の単一 URL 共有受信
- `ACTION_SEND_MULTIPLE` の複数 URL 共有受信（順次保存 + 集計通知）
- 手動貼り付け保存
- URL 抽出 / 正規化 / 重複判定
- Room 永続化（`normalizedUrl` DB unique）
- Main / Archive / Detail
- Main の active 一覧スワイプ（右: archive、左: pending delete + Undo）
- 削除猶予 + Undo（DB-backed）
- metadata WorkManager enqueue
- 仕様・テスト・文書更新

## Phase 1b Scope
- duplicate active/archived の状態理解導線改善（`見る`）
- metadata の内部状態と UI 文言の分離
- 手動追加 UX 改善（エラー文言、duplicate 導線、最小入力補助）
- 一覧の軽量な再発見性改善（構造は維持）

## Out of Scope
- WebView
- 未承認の高度検索 / 高度タグ拡張
- Hilt / Koin
- 未承認の Phase 1c 以降の拡張を先行追加

## Directory Roles
- `app/src/main/java/.../domain`: URL ルール・表示ルール・状態モデル
- `app/src/main/java/.../data`: Room/DAO/Repository/Share extras/Work scheduler
- `app/src/main/java/.../worker`: Resolve/Fetch workers
- `app/src/main/java/.../ui`: Compose 画面・Navigation・ViewModel
- `ios/`: SwiftUI app / share extension / iOS parity implementation
- `web/`: public privacy/account-deletion/invite pages and admin web app
- `supabase/`: migrations, functions, and local validation assets
- `docs/`: specs, prompts, release docs, and canonical QA trackers

## Commands
- Build: `./gradlew assembleDebug`
- Unit test: `./gradlew testDebugUnitTest`
- Lint: `./gradlew lintDebug`
- Instrumentation: `./gradlew connectedDebugAndroidTest`

## AI / Release Work
- AI/release作業では `docs/release/launch-go-checklist.md` のリリース条件と「AI Release Gate Skill」節を確認する。
- commit/push/deploy/store/OpenAI submission/production secrets投入はユーザー明示指示なしに行わない。

## Zero-Cost Infrastructure Policy
- インフラ構成の正準コスト条件は `monthly_fixed_cost = 0`。月額固定費、最低利用額、無料クレジット超過後の自動従量課金が発生しうるプランを本番の `required`、`recommended`、または GO 条件にしない。
- Railway を使う場合は `Free`（$0/月）だけを選択する。`Hobby`、`Pro`、Enterprise、その他の有料プラン、カードの選択・登録・送信、購読・課金開始操作は禁止する。
- Railway Free の容量、時間帯、サービス数、ネットワーク、継続性の制約で成立しない場合、有料化を確認せず、必要機能を維持したまま Railway を本番必須依存から外す。
- 無料経路は、(1) Railway Free の最小構成、(2) 既存の月額0円インフラ、(3) 月額0円の代替ホスティング、(4) 安全なクライアント側・ローカル処理、(5) failover の順で検討・実装・実走する。
- 外部サービスの追加・変更前に、料金、無料枠上限、超過時挙動、自動課金の有無を公式画面または一次資料で確認する。0円を証明できない構成は採用せず、GO証拠へ昇格させない。
- 無料枠の不足だけを理由に作業を停止したり、有料プランをユーザーへ要求したりしない。無料代替の設計・検証を継続し、実走できなかった外部境界だけを正確に `NOT_VERIFIED` または `BLOCKED_EXTERNAL` とする。
- Ox Alpha Free、Nemotron 3 Ultra Free、その他の委任先にも、この節を最上位制約として明示的に継承させる。

## Android Device Data Guard
- Never run `connectedDebugAndroidTest`, `pm clear`, uninstall/reinstall, or any command/test that can clear app data on the user's normal physical Android device when saved URLs may matter.
- Treat Android app data on real devices as user data. DB resets inside instrumentation tests, including `clearAllTables()`, are destructive on that device.
- Before any physical Android instrumentation run, explicitly confirm the target device is a disposable test install or that the user approves data deletion for that run.
- The connected Android Gradle guard must require `URLSAVER_ALLOW_CONNECTED_ANDROID_TESTS=true`, `URLSAVER_APPROVE_ANDROID_APP_DATA_RESET=true`, and a non-empty `URLSAVER_CONNECTED_ANDROID_SERIAL`.
- Before any connected Android test/install task starts, `adb devices` must contain exactly one entry, that entry must be in `device` state, and its serial must exactly match `URLSAVER_CONNECTED_ANDROID_SERIAL`. Multiple entries (including mixed ready/offline entries), zero entries, unauthorized/offline entries, serial mismatch, malformed output, or adb failure must fail closed.
- Set `ANDROID_SERIAL` to the same approved serial as defense in depth, but do not rely on it instead of the Gradle guard. Never bypass the one-device check on a normal user device.
- Prefer emulator, throwaway test device/user profile, or a separate test-only application id for destructive instrumentation.
- If physical-device validation is requested, first state whether the planned commands preserve app data. If they do not, stop and ask before running them.

## Device Install
- When installing on a physical iPhone, use the iPhone Device Install procedure in `docs/release/launch-go-checklist.md` first. Prefer the existing signed `Debug-iphoneos/URLSaveriOS.app` + `devicectl device install app` route before trying a fresh Xcode device build.

## iPhone Real Device Verification
- When confirming an iPhone screen, operation, scroll behavior, share flow, picker flow, or UI regression, follow the physical-device verification requirements in this section.
- Prefer USB-connected physical iPhone + Appium/WebDriverAgent. If the repository provides a device-control script, use `IOS_CONTROL_BACKEND=appium` before falling back to visual-only methods.
- iPhone Mirroring is only a fallback or visual aid. Do not use Mirroring-only clicks/screenshots as the primary basis for claiming physical-iPhone operation proof when Appium/WebDriverAgent is available or can reasonably be recovered.
- Before reporting iPhone proof, confirm and report the active Bundle ID, physical device UDID, backend used, checked screens, performed operations, and captured screenshots/log artifacts.
- If Appium/WebDriverAgent was not used, explicitly say why and mark any requested operation proof as weaker evidence. Use `NOT VERIFIED on physical iPhone` for requested physical-iPhone checks that were not actually proven on the device.
- Do not treat `devicectl` install/launch success as UI operation proof. Install/launch proof and Appium/WebDriverAgent screen/source proof must be reported separately.

## Canonical App IDs
- Canonical iOS app Bundle ID is `com.mibu.codebridge.ios`; share extension is `com.mibu.codebridge.ios.share`.
- Canonical Android applicationId is `jp.miyamibu.urlalbum`.
- Do not treat `jp.mimac.urlsaver`, `jp.mimac.urlsaver.ios`, or other development IDs as the user-facing app unless the user explicitly asks for a separate test build.
- Before device verification, install, OAuth/auth testing, deep-link testing, or UI regression work, confirm the active package/bundle ID and report which app was actually operated.
- If both old and new IDs are installed on a device, operate the canonical ID above and avoid drawing conclusions from the non-canonical app.

## URL Save Philosophy
- 主対象は URL
- 重複主キーは `normalizedUrl`
- `originalUrl` は生入力保持
- `canonicalId` は補助情報
- `displayUrl` は表示専用
- `openUrl = normalizedUrl`（Phase 1a 固定）
- 一覧カードタップは詳細遷移のみ（直接 open しない）

## Title/Memo Rules
- `effectiveTitle`: `userTitle > fetchedTitle > サービス名 + のリンク > normalizedHost > 保存したリンク`
- `userTitle` 空白入力は `null`
- `memo` 空白のみは `""`
- `userTitle` 最大 120、`memo` 最大 2000
- `userTitle` はインライン編集 + IME Done で即保存 + `UNDO_TITLE_EDIT`
- `memo` はダイアログ編集、Undo なし

## WorkManager
- 役割: metadata 取得
- unique work key: `metadata:{entryId}`
- `ExistingWorkPolicy.KEEP`
- `NetworkType.CONNECTED`
- exponential backoff 初期 10 秒
- retry 合計 3 回

## Never / Always / Ask first
- Never: `normalizedUrl` 以外を重複主キーにしない
- Never: `openUrl` を `normalizedUrl` 以外にしない
- Never: Phase 1c へ勝手に広げない
- Always: ViewModel/Repository/Worker/Domain の責務分離を守る
- Always: metadata 更新だけで `updatedAt` を更新しない
- Always: ShareReceiverActivity → MainActivity は Intent extras のみ
- Always: 修正後は「直した対象の動作」と「周辺の既存動作が壊れていないこと」を、関連テスト・ビルド・実機/エミュレータ確認などで検証してから完了報告する。確認できない場合は未確認理由と残リスクを明記する
- Ask first: 破壊的変更、仕様外の拡張、データ互換性を壊す変更

## UI / UX work

- For UI/UX tasks, read `DESIGN.md` before editing code and follow the UI Design Brief, Image To UI Implementation, and Frontend Visual Review procedures there.
- For Android/iOS home, card list, tag management, detail tag sections, physical-device UI regression, or rollback/restoration work, first read `docs/mobile-ui-regression-contract.md`, including its Rinbam Single Route procedure, then run `python3 scripts/verify_mobile_ui_contract.py` before and after the change when those surfaces are in scope.
- Product source-of-truth priority is defined only in `docs/rinbam-canonical-spec.md#source-of-truth`. Collection / UserLabel を含む現行・退役判定は、その順位と同書の `Current And Compatibility-Only Features` に従う。
- The top bookmark/book "使い方" button must open the rich illustrated usage-list page with sections such as "まず覚える", "便利な操作", and "共有とAI"; it must not open or replace that page with the first-run onboarding/spotlight overlay.
- First-run onboarding and the manual "使い方" list are separate UI surfaces. After UI changes, verify the bookmark/book button on both canonical iOS and Android apps before reporting completion.
- The main bottom action bar must keep five visible actions on the home screen: グループ, エクスポート, center ＋, タグ, アーカイブ. The manual "使い方" list should hide that bottom action bar and provide an in-page back button to return to the top/home screen.
- The iOS center ＋ button must visually protrude above the bottom bar background; the background top edge should sit below the upper part of the circular ＋ button.
- Do not implement directly from generated images or screenshots. First convert the visual reference into an implementation brief covering layout, components, tokens, states, responsive behavior, accessibility, risks, and validation.
- If `gpt-image-2` images are generated or received for UI direction, show the options, summarize strengths/risks, and wait for explicit user approval before implementation.
- Do not add new UI, icon, animation, CSS framework, font, or design-token dependencies without explicit approval.
- Do not commit, push, deploy, publish builds, or change release configuration without explicit approval.
- For substantial UI changes, state the validation plan and save available evidence under `artifacts/ui-review/YYYY-MM-DD/`.

## Destructive Operations Guard

Do not delete, rename, move, overwrite, reset, clean, truncate, drop, or destroy existing project files, folders, source files, docs, tests, migrations, assets, screenshots, logs, evidence files, database records, local data, user data, business data, or audit/traceability data without explicit user approval in the current conversation.

Hard delete/destructive operations include, but are not limited to:

- deleting files or folders
- deleting source files, docs, migrations, tests, assets, logs, screenshots, or evidence files
- `rm`, `rm -rf`, `rmdir`, `unlink`, `shred`, `truncate`
- `git clean`
- `git reset --hard`
- `git checkout --` or broad `git restore` that discards work
- SQL `DELETE`, `DROP`, or `TRUNCATE`
- deleting database files, app data, local storage, seed data, fixtures containing meaningful records, or exported data
- removing data needed to reconstruct user, business, accounting, audit, review, payment, refund, or app state
- running scripts whose purpose or side effect is deletion or irreversible cleanup

Before any destructive operation, ask the user for explicit approval and explain:
1. exactly what would be deleted or changed
2. why it is necessary
3. whether it is reversible
4. what backup or recovery path exists

Prefer reversible alternatives:
- status transitions
- archive flags
- soft-delete fields
- quarantine folders
- backup copies
- narrow diffs
- explicit migration scripts with rollback notes

Safe cleanup exceptions are narrow:
- temporary files created during the current task
- generated build artifacts that are clearly reproducible
- isolated test-only outputs
- isolated temporary test databases
- local throwaway outputs created during the current task

These exceptions do not apply to source files, docs, migrations, tests, production-like data, user/business/audit data, evidence files, screenshots, logs, exported data, or anything needed to explain app behavior.

When uncertain, do not delete. Ask first.
