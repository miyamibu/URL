# りんばむ

共有された URL を「あとで開き直す」ために保存する Android / iOS アプリと、公開Web・Supabase連携・運用ドキュメントを含むリポジトリです。
Phase 1a/1b の URL 保存契約をコア不変条件として守りつつ、承認済みの検索・自作タグ・共有タグ・AI-friendly export・課金/権限まわりの後続機能も現在機能として扱います。Collection / UserLabel は既存DB・migration・旧出力の互換性だけを保つ退役済み要素です。

## Target User
SNS やメッセージで見つけた URL を後で見返したい人向けの、軽量な「あとで開く」保存アプリです。

## Core User Value
共有や手動入力で URL を迷わず保存し、保存後は Main / Archive / Detail で状態を理解しながら再オープンできます。

## Key Principles
- 保存主対象は URL
- 重複判定主キーは `normalizedUrl`
- `openUrl = normalizedUrl` (Phase 1a 固定)
- 保存時刻表示は `createdAt` を基準に統一
- `userTitle` は `fetchedTitle` より優先
- 一覧カードタップは詳細遷移のみ (直接外部起動しない)
- Main の active 一覧は右スワイプでアーカイブ、左スワイプで削除猶予 + Undo
- 検索・自作タグ・共有タグは承認済みの現在機能。保存画面の「保存先タグ」は自作タグの選択を指し、退役済みCollectionを指さない。`normalizedUrl` / `openUrl` / duplicate 契約は変更しない
- `ACTION_SEND_MULTIPLE` は複数 URL を順次保存し、集計結果を通知する

## Metadata Content Contract (Current)
- 保存契約: `fetchedTitle` / `fetchedBody` / `bodySummary` / `thumbnailUrl` / `canonicalId` / `normalizedHost` / `rawSourceHost`
- `fetchedBodyKind` で本文の取得元種別（例: `WEB_DESCRIPTION` / `WEB_EXCERPT`）を保持し、Web の表示ラベル判定はこの種別を優先する
- `bodySummary` は取得時に rule-based 生成して DB 保存する（UI 側 truncate に依存しない）
- `title/body/thumbnail` のうち一部でも取得できれば `READY` の部分成功として扱う
- 本文が取得できない場合は `fetchedBody = null` のまま保持し、Detail で制限を明示する
- サービス別方針（無料・APIキーなし）:
  - X: 公式 oEmbed -> syndication fallback（FixupX/TwStalker/Nitter など第三者ビューアには依存しない）
  - YouTube: oEmbed title + 埋め込み script (`shortDescription` / `simpleText`) -> JSON-LD -> meta description
  - Instagram: `instagram.com/api/v1/oembed` の公開 oEmbed -> `embed/captioned` の公式埋め込み HTML -> Meta `instagram_oembed`（token 設定時補助） -> JSON-LD -> 埋め込み JSON -> OG description 引用抽出
  - Web: `og:title/<title>` + `meta description` 優先、空なら `article/main/p` 抽出
- 表示ラベル:
  - YouTube: `概要欄` / `概要欄の要点`
  - Instagram: `キャプション` / `キャプションの要点`
  - X: `投稿内容` / `投稿内容の要点`
  - Web: `概要` または `本文抜粋`（抽出内容に応じて切替）
- 制約:
  - Instagram は公開投稿でも、通常HTMLがログアウト向けエラーシェルを返すことがある。その場合は public oEmbed と `embed/captioned` の公式埋め込み HTML を順に試す
  - それでも caption が返らない投稿は、公開範囲・年齢制限・地域制限・Instagram 側レスポンス制約により、本文を常に保証できない
  - X の Wayback Machine は「投稿削除時の閲覧救済リンク」としてのみ扱い、主取得経路には使わない
  - API キー未設定でも動作し、取得できない場合は service-aware 文言で graceful fallback する

## Release Gate (Binary)
- `./gradlew assembleDebug` が成功する
- `./gradlew testDebugUnitTest` が成功する
- `./gradlew lintDebug` が成功する
- `docs/phase1b-ux-checklist.md` で P0 の確認状態が実測に基づいて記録されている
- 新規インストールの基本導線（起動 -> 保存 -> 詳細遷移）が silent failure なしで完了する
- Crash reporting は本リリースでは「未導入で公開可」とする運用判断を文書化済み

## Tech Stack
- Kotlin
- Jetpack Compose + Material3
- Navigation Compose
- Room
- ViewModel + Coroutines/Flow
- WorkManager
- Supabase / Postgres / Auth（shared tag sync v1 の内部実装。初回の契約前 release build では無効化できる）

## Shared Tag Invite Sync MVP
- 共有対象は `共有タグ` に入っている URL 一覧だけです。通常の保存 URL やローカル専用タグは自動共有されません。
- 新規タグはデフォルトでローカル作成です。クラウド共有したいときだけ、明示的に共有タグをクラウドへ移行します。
- 同一端末向けのローカルリンクは従来どおり `urlsaver://tag/{tagId}` を使います。これは cross-device 共有には使いません。
- 別ユーザー・別端末の参加は `urlsaver://invite/{token}` の招待リンクで行います。招待リンクはオーナーだけが発行できます。
- 招待参加やクラウド共有への移行には Supabase Auth でのサインインが必要です。
- 公開向け `release` では、運用用 Supabase 設定と web deletion route をそろえたときだけ shared tag cloud / Supabase Auth を有効化してください。未設定のままなら cloud 機能は自動で無効のままです。
- repo には shared-tag cloud 向けの account deletion RPC と Android / iOS の in-app 削除導線を追加済みです。公開面へ戻す前に、public web deletion route の配信と本番設定の投入をそろえてください。
- 設定済みの internal/debug ビルドでは shared tag invite 参加と Supabase Auth を検証できます。
- MVP で「同じ内容」とみなすのは URL 一覧のみです。`title`、`memo`、metadata、サムネイル取得状況は端末ごとに少し差が出ることがあります。
- 最新化は WorkManager ベースです。共有タグの変更時に加え、アプリの起動/復帰時にも軽いスロットル付きで同期を enqueue します。リアルタイム push は必須にしていません。

## AI-friendly Export
- Android / iOS では保存済み URL を AI-friendly ZIP / JSON としてエクスポートできます。
- エクスポート範囲:
  - 全件
  - 単一タグ
  - 複数タグ
  - 共有タグのみ
- 追加フィルター:
  - `ACTIVE / ARCHIVED / BOTH`
  - サービス別
  - メモありのみ
  - 作成日範囲
- ZIP の最低構成:
  - `manifest.json`
  - `entries.jsonl`
  - `entries/*.md`
  - `schema.json`
  - `README_FOR_AI.md`
  - `redaction_report.json`
- 復元用バックアップよりも、PC / Codex が読みやすい知識スナップショットを優先した形式です。
- 現在の実装済み形式は ZIP / JSON です。AI-safe 出力では raw `fetchedBody` を出さず、`bodyExcerpt` / `memoExcerpt`、`publicSafeId`、`aiEligible`、`redactionApplied` を含めます。
- CSV、メディア保存状態の明示出力、UI統合済みのAI receipt/draft/diff、production MCP/OpenAI提出は `docs/release/release-ops-readiness-2026-07-09.md` の P1 follow-up として扱い、未実装のまま提供済みと書かないでください。
- AI / MCP の詳細契約は `docs/ai/` を参照してください。

## Backup And Restore
- エクスポート画面（標準モード）に「バックアップと復元」セクションがあります。エクスポート（`rinbam.zip` / `rinbam.md`）とは別の、復元用データ保全機能です。
- バックアップ形式: `rinbam-backup` バージョン1。ZIP内に `backup.json` 1件。ファイル名は `rinbam-backup-<yyyyMMdd-HHmmss>.zip`、MIME `application/zip`。
- 対象は端末で保存したURL全件（アーカイブ済み含む）と自作タグです。メモ・本文は全文を含みます。共有タグ・参加者情報・削除猶予状態は含みません。
- 復元は既存データへマージします。重複は `normalizedUrl` で判定し、既存のタイトル/メモが入っている行は決して上書きしません（空欄だけ補完します）。
- 復元結果は「追加／更新／スキップ／失敗」の件数で表示します。
- バックアップには個人データがすべて含まれるため、書き出し時に警告を常に表示します。大切に保管してください。
- Android の OS 自動バックアップ (`allowBackup`) は無効のままです。本機能は手動バックアップのみです。
- 両OSとも相手方OSが書いたバックアップZIPを読み込めます（Android DEFLATE / iOS STORED 両対応）。

## Photo Library Save
- エントリ詳細画面に「写真に保存」導線があります。サムネイル画像（OG画像等）を端末の写真ライブラリへ保存します。バックエンドのメディア解析サーバーには依存しません。
- 画像を持たないエントリでは導線を表示しません（静かに隠します）。
- メディアビューアでも、画像ページを表示中のときだけ「この画像を写真に保存」導線が出ます（動画ページでは出ません）。
- iOS: 写真への追加専用権限（`NSPhotoLibraryAddUsageDescription` / PHPhotoLibrary `.addOnly`）だけを要求します。拒否された場合は理由を表示します。
- Android: API 29+ は `MediaStore.Images`（`Pictures/りんばむ`）へ権限なしで保存します。API 26-28 のみ `WRITE_EXTERNAL_STORAGE`（`maxSdkVersion=28`）の実行時許可を、理由の説明と一緒に要求します。
- 保存形式はJPEG（iOS `UIImage` 再エンコード / Android `Bitmap` 再エンコード）。ダウンロードは既存のネットワークポリシー（URL検証・8MiB画像上限）に従います。

## Local Suggestions (Title / Tag)
- エントリ詳細画面に、端末内で作ったタイトル候補・タグ候補を表示します。外部AI API・ネットワークは使いません（オフラインで動作）。DBに保存済みのデータだけから作ります。
- タイトル候補: タイトル未取得（手入力タイトルもページタイトルも無い）のときだけ、取得済み本文/概要/description の先頭の文から候補を1件出します。「このタイトルにする」をタップすると、既存のタイトル保存（Undo 付き）が実行されます。
- タグ候補: 既存の自作タグから最大3件。同じサイト（ドメイン）の他エントリに付いているタグ（「同じサイトで使っています」）を、タイトル/本文と語が重なるタグ（「内容と語が重なります」）より優先します。すでに付いているタグは候補に出しません。
- 候補は必ずユーザーがタップして採用するまで反映されません（自動保存なし）。候補がないときは何も表示しません（静かに隠します）。

## Crash / Diagnostic Report (Local)
- クラッシュ・異常終了を端末内に記録します（Android: DataStore / iOS: UserDefaults）。外部送信サービスは使いません（zero-cost・アカウント不要・オフラインで動作）。
- 記録するのは例外シグネチャ（例外クラス名、メッセージ冒頭、スタック冒頭、タイムスタンプ）のみ。保存URL・メモ・タグ名・メールアドレス等の個人データは記録経路に入らず、万一紛れ込んでも個人データの手がかりになるキーワードで打ち切ります。保持件数は最大20件です。
- 問い合わせ画面から診断情報（アプリ版、OS、端末種別、地域設定、直近エラーログ要約）を確認できます。**自動送信はしません**。ユーザーが内容を確認し、「コピー」して自分で問い合わせ本文へ貼り付ける運用に限定します。

## Home Screen Widget
- ホーム画面ウィジェット（Android: RemoteViews AppWidgetProvider / iOS: WidgetKit）。OS標準フレームワークのみで、新規依存関係は追加していません。
- 表示は最小構成: 見出し「最近の保存」+ 最近保存した最大4件のタイトル一覧（新しい順、effectiveTitle 規則で解決し40字まで）。
- **行には保存URL・メモ等の個人データを含みません**（エントリID + タイトルのみ）。
- 行タップで該当エントリの詳細画面を開きます（削除済みなどで開けない場合はアプリ起動のみにフォールバック）。空のときは「保存はまだありません」の1行を表示します。
- Android はホーム一覧と同じ対象条件（自分の保存のみ・ACTIVE）の Room クエリから供給し、iOS は本体アプリが app group へ書き出した ID+タイトルのスナップショットから供給します（ウィジェットがデータベースへ直接アクセスしません）。

## Build Prerequisites
- Java 21（`./gradlew --version` の Launcher JVM / Daemon JVM が 21 系であることを確認）
  - AndroidソースのJava/Kotlin bytecode targetは互換性のため17のままで、Gradle/AGPを実行するJDK 21とは別です。
- Android SDK Platform 36（`compileSdk = 36` / `targetSdk = 36`）
- Android SDK Build-Tools / Platform-Tools / Command-line Tools
- `local.properties` の `sdk.dir` が有効であること
- Instagram oEmbed 補助を使う場合のみ、`local.properties` に `instagram.oembed.access.token=<Meta access token>` を設定する
  - 前提: Meta app + access token + **Meta oEmbed Read** が有効であること
  - 未設定時でも `instagram.com/api/v1/oembed` と `embed/captioned` による公開投稿の caption / thumbnail / 投稿者アイコン取得を先に試す
- shared tag sync を internal/debug ビルドで有効にする場合のみ、`local.properties` に以下を設定する
  - `supabase.url=https://<project-ref>.supabase.co`
  - `supabase.anon.key=<supabase publishable or legacy anon key>`
  - 未設定時は shared tag sync を開始せず、既存のローカル共有タグ / JSON export-import をそのまま使う
  - 設定済み build variant では shared tag invite 参加時に Supabase Auth を使う
  - Android の `release` build は、`release.shared.tag.cloud.enabled=true` のときだけクローズドβ/本番向け Supabase 設定を必須にしている。`local.properties` または環境変数に以下を設定する
    - `release.supabase.url=https://<project-ref>.supabase.co`
    - `release.supabase.anon.key=<supabase publishable or legacy anon key>`
    - `release.shared.tag.cloud.enabled=true`
    - または `URLSAVER_RELEASE_SUPABASE_URL` / `URLSAVER_RELEASE_SUPABASE_ANON_KEY` / `URLSAVER_RELEASE_SHARED_TAG_CLOUD_ENABLED=true`
    - `service_role` / `sb_secret` などの secret key は mobile app に入れない
    - 契約前の local-only release build では `release.shared.tag.cloud.enabled` を未設定または `false` にし、shared tag cloud / Supabase Auth を公開面へ出さない
  - βの招待リンクの正本は `https://miyamibu.xyz/invite/{token}`。変更が必要な場合のみ `invite.link.base.url` または `URLSAVER_INVITE_LINK_BASE_URL` を設定する
  - 問い合わせのアプリ内即送信を有効にする場合は、Supabase Edge Function `contact-support` をデプロイし、`contact.support.endpoint.url` または `URLSAVER_CONTACT_SUPPORT_ENDPOINT_URL` に公開Function URLを設定する
    - 例: `https://<project-ref>.supabase.co/functions/v1/contact-support`
    - `RESEND_API_KEY`、`CONTACT_SUPPORT_FROM`、`CONTACT_SUPPORT_TO`、`CONTACT_SUPPORT_HASH_SECRET`、`RESEND_WEBHOOK_SECRET` はSupabase secretsにだけ設定し、mobile appには入れない
    - ユーザー本人への控えメールは送らず、問い合わせ先メールへの `reply_to` としてユーザー入力メールを使う
  - iOS では `ruby ios/generate_xcodeproj.rb` 実行前に以下の環境変数を渡す
    - `URLSAVER_SHARED_TAG_CLOUD_ENABLED=true`
    - `URLSAVER_SUPABASE_URL=https://<project-ref>.supabase.co`
    - `URLSAVER_SUPABASE_ANON_KEY=<supabase publishable or legacy anon key>`
    - `URLSAVER_INVITE_LINK_BASE_URL=https://miyamibu.xyz`
    - `URLSAVER_CONTACT_SUPPORT_ENDPOINT_URL=https://<project-ref>.supabase.co/functions/v1/contact-support`
    - CLI Archive で cloud-sharing build を作る場合だけ、`ios/Config/URLSaverSecrets.xcconfig.example` を `ios/Config/URLSaverSecrets.xcconfig` にコピーし、実値を入れて `xcodebuild ... -xcconfig ios/Config/URLSaverSecrets.xcconfig archive` のように渡す。実値入り xcconfig は gitignore 済み。TestFlight 配信は行わない（2026-11-16 オーナー決定）。
    - local-only v1.0 の App Store / Release 検証では、dev Supabase 向け `ios/Config/URLSaverSecrets.xcconfig` を `-xcconfig` で渡さない。必要なら `ios/Config/URLSaverSecrets.local-only.xcconfig` を渡し、`URLSAVER_SHARED_TAG_CLOUD_ENABLED=false` と空の Supabase URL/key を確認する。
  - Supabase Auth の Google ログイン画面に表示される `*.supabase.co` 名を変更する場合は、Supabase vanity subdomain を有効化してから `docs/release/supabase-vanity-domain-switch.md` の手順で Android / iOS / Web の URL を同時に切り替える。未有効化の `linbam.supabase.co` を先にアプリへ入れるとログイン、問い合わせ、Edge Functions が壊れる。
- `connectedDebugAndroidTest` 実行時は接続済み端末または起動済み AVD が必要

## Ads (AdMob / Debug-safe)
- 実装は Google Mobile Ads SDK（`com.google.android.gms:play-services-ads`）を使用
- debug ビルドは Google 公式 test ad unit を固定使用（本番 ID 不要）
  - App ID: `ca-app-pub-3940256099942544~3347511713`
  - Banner: `ca-app-pub-3940256099942544/9214589741`
  - Interstitial: `ca-app-pub-3940256099942544/1033173712`
- 公開向け `release` ビルドは ads を常時無効化する
  - `ADS_ENABLED=false`
  - Google Mobile Ads SDK は `compileOnly` + `debugImplementation` に限定し、release APK へ同梱しない
  - release manifest から AdMob App ID / ad permissions / ad provider 宣言を除去する
  - 本番広告を再開する場合は、別パスで App ID・privacy・審査要件をそろえてから有効化する
- internal/debug で広告動作を試す場合だけ test ad unit を使う
- `MobileAds.initialize()` はアプリ起動時に1回のみ呼び、初期化後に広告ロードする

## AdMob Mediation Notes
- AdMob 管理画面で行う設定（アプリコード外）
  1. Android アプリに Banner / Interstitial の標準 ad unit を作成する
  2. Banner 用と Interstitial 用で mediation group を分ける
  3. Platform は Android、配信地域は Japan を設定する
  4. AdMob Network / Unity / AppLovin / Ad Generation を用途に応じて group に追加する
- Ad Generation は AdMob 側の bidding source なので、通常はアプリ側 SDK 追加は不要
- AppLovin の Banner 可否は時期で変わるため、実運用前に AdMob UI と公式資料で再確認する
- 現在のリポジトリ（Kotlin 1.9 / AGP 8.4）では最新 mediation adapter の一部が Kotlin 2.x metadata を要求するため、adapter 依存は保留にしている

## Commands
- `./gradlew assembleDebug`
- `./gradlew testDebugUnitTest`
- `./gradlew lintDebug`
- `./gradlew connectedDebugAndroidTest`（手動検証。CI hard gate ではない。通常の物理端末では保存データを消し得るため、テスト専用AVD/端末または明示承認がある場合のみ実行）
- `psql -h <socket-or-host> -d postgres -f supabase/tests/shared_tag_sync_validation.sql`（Supabase SQL migration / RPC / validation のローカル確認）
- `python3 scripts/verify_shared_url_normalization_contract.py --dsn <database-or-connection-string>`（Android/iOSと同じJSON fixtureをSupabase SQL関数で検証。接続せずfixtureだけ確認する場合は`--skip-sql`）
- 契約前 release dry run: `./gradlew assembleRelease`（`release.shared.tag.cloud.enabled=false` または未設定）

## 実機インストール（USB / LAN）
- 端末へ debug APK を入れて起動する標準コマンド:
  - `./scripts/install_on_device.sh`
- 複数デバイス接続時に対象を固定:
  - `./scripts/install_on_device.sh --serial <adb-serial>`
- 無線デバッグ（LAN）時に connect まで一緒に実行:
  - `./scripts/install_on_device.sh --connect <ip:debug-port>`
- エミュレータを明示的に対象にする場合のみ:
  - `./scripts/install_on_device.sh --allow-emulator`
- クリーンなテスト端末へ初回インストールする場合のみ:
  - `./scripts/install_on_device.sh --serial <adb-serial> --allow-fresh-install`

無線デバッグ初回ペアリング:
1. 端末側で「開発者向けオプション > ワイヤレスデバッグ > ペア設定コードでペア設定」を開く
2. PC 側で `adb pair <ip:pairing-port>` を実行し、表示コードを入力
3. `adb connect <ip:debug-port>` を実行
4. `adb devices -l` に `device` 状態で表示されることを確認
5. `./scripts/install_on_device.sh --serial <adb-serial>` でインストール・起動

## CI / Instrumentation Policy
- GitHub Actions CI は `assembleDebug` / `testDebugUnitTest` / `lintDebug` のみ実行する
- `connectedDebugAndroidTest` はローカル手動検証として実行し、結果を記録する

## Failure Triage
- Launcher JVM / Daemon JVM が 21 以外: JDK 21 を選択し、`./gradlew --version` で再確認する。Java/Kotlinのbytecode target 17は変更しない
- SDK 関連エラー: `local.properties` の `sdk.dir` と SDK Platform 36 / Build-Tools を確認する
- `connectedDebugAndroidTest` が失敗: 端末/AVD 接続状態を確認し、`adb devices` で認識を確認する
- `No connected devices!`: 端末未接続またはエミュレータ未起動。接続後に再実行する
- `assembleDebug` は成功するのに実機へ入らない:
  - `adb devices -l` で実機が `device` になっているか確認（`offline`/`unauthorized` は不可）
  - まず `./scripts/install_on_device.sh --serial <adb-serial>` を実行し、失敗理由を表示させる
  - `INSTALL_FAILED_UPDATE_INCOMPATIBLE` は旧アプリIDや署名違いの可能性がある。通常端末ではアンインストールせず、対象が正準ID `jp.miyamibu.urlalbum` か、テスト端末でデータ削除が承認済みかを確認する
- `NoSuchMethodException: android.hardware.input.InputManager.getInstance`: 既知の instrumentation blocker。テストコード変更とは別問題として記録し、pass 扱いしない

## Release Build Policy
- `release` の `isMinifyEnabled=true`（R8 有効・R8 mapping 生成前提）を正とする。過去の署名済み AAB とリリース検証スクリプトもこの前提で運用されている（2026-11-16 オーナー決定）
- 機能整合修正と shrinker/R8 調整は分離して扱う。ルール調整が必要な場合は `proguard-rules.pro` を機能変更と混ぜずに扱う

## Verification Status (2026-04-23)
- `./gradlew assembleDebug`: success
- `./gradlew assembleRelease`: success
- `./gradlew testDebugUnitTest`: success
- `./gradlew lintDebug`: success
- release artifact inspection:
  - release `BuildConfig` で `ADS_ENABLED=false` / `ADMOB_APP_ID=""` を確認し、cloud を出す場合は `SHARED_TAG_CLOUD_ENABLED=true` と production Supabase 値が入っていることを確認する
  - merged release manifest から AdMob App ID / ad permissions / ad provider 宣言を除去
- connected instrumentation:
  - targeted runtime checks の一部は emulator で再確認済み（Main swipe、metadata retry/delay、privacy dialog）
  - `Phase1aFlowTest` 全体実行は emulator 上で Compose timing / ActivityScenario teardown の flake が残るため、CI/release hard gate には含めない
- iOS:
  - Android launch readiness とは分離して compile state を別途確認する

## Pre-contract Launch Prep
- 外部契約前に完了できる作業は `docs/release/pre-contract-launch-plan.md` に集約する。
- ストア文言・privacy / Data safety の下書きは `docs/release/store-listing-draft.md` と `docs/release/privacy-data-safety-draft.md` を正本にする。
- Apple Team ID、Google Play App Signing SHA-256、production Supabase URL/key、公開削除URLは契約後に差し込む値として扱う。

## Project Structure
- `app/src/main/java/jp/mimac/urlsaver/domain`: URL ルール/モデル
- `app/src/main/java/jp/mimac/urlsaver/data`: DB/Repository
- `app/src/main/java/jp/mimac/urlsaver/worker`: metadata worker
- `app/src/main/java/jp/mimac/urlsaver/ui`: 画面/Navigation/ViewModel
- `docs/phase1a-spec.md`: Phase 1a 詳細仕様
- `docs/phase1b-draft.md`: Phase 1b 実装仕様（状態理解と再発見性改善）
- `docs/phase1b-ux-checklist.md`: Phase 1b 人手 UX 確認表

## Codex Prompt Index
- [`CODEX_INSTRUCTIONS.md`](CODEX_INSTRUCTIONS.md): Codex 実行時の互換入口。詳細な現行ルールは `AGENTS.md` を参照
- [`docs/prompts/README.md`](docs/prompts/README.md): Codex prompt docs の統合インデックス（最初に参照）
- [`docs/codex-cross-platform-review-prompt.md`](docs/codex-cross-platform-review-prompt.md): Android/iOS の差分と回帰を守る防御的レビュー用
- [`docs/codex-dark-ui-implementation-prompt.md`](docs/codex-dark-ui-implementation-prompt.md): HTML モック由来の Dark UI 実装用
- [`docs/codex-ios-port-prompt.md`](docs/codex-ios-port-prompt.md): historical な Android Phase 1a/1b iOS 移植 prompt。現在の iOS parity は `AGENTS.md` と canonical QA tracker も参照
- [`docs/codex-shared-tag-invite-sync-prompt.md`](docs/codex-shared-tag-invite-sync-prompt.md): shared tag invite sync MVP 実装用
- [`docs/codex-swipe-list-actions-prompt.md`](docs/codex-swipe-list-actions-prompt.md): Main 一覧 swipe archive/delete 実装用

## Privacy / Local Storage Policy
- 保存データは端末内 Room DB に保持する（URL、タイトル、メモ、metadata 状態）
- 端末バックアップは無効化している（`allowBackup=false`, `fullBackupContent=false`）
- API 31+ は `dataExtractionRules` で cloud backup / device transfer の抽出を除外している
- 復元機能を提供している前提ではない
- Crash reporting は本リリースでは未導入（OS ログ + 手動再現手順で運用）
- アプリ内の Main 画面から「プライバシー情報」を確認できる
- shared-tag cloud を公開面に出す場合は、`docs/account-deletion.md` と `docs/account-deletion-request.html` を release checklist に含める
- Google Play 向け web deletion route は `.github/workflows/account-deletion-page.yml` で GitHub Pages 配信できる
  - Pages を有効化したら `https://<owner>.github.io/<repo>/account-deletion/` を Play Console の削除 URL に設定する

## Share Intake Degradation Policy
- `ACTION_SEND_MULTIPLE` は対応済み（有効 URL を重複除外して順次保存）
- `ACTION_SEND_MULTIPLE` は「総件数・新規・既存・復元・失敗」の集計を通知する
- `ACTION_SEND` で1つの共有テキストに複数 URL が含まれる場合は、先頭 1 件のみ保存し、UI で明示通知する
- 共有 Intent が mime 未指定でも、`ACTION_SEND` / `ACTION_SEND_MULTIPLE` の最小フォールバック受信を行う
- URL が見つからない / 無効な場合は明示エラーを表示し、無言ドロップしない
