# 項目H リリース準備 棚卸し（2026-11-16）

## この文書の位置づけ

- 対象: `muse-help-20261116-final-items.md` の項目H（リリース準備）。
- 目的: 実装セッションが項目Hに到達したとき、調査をやり直さず「実行するだけ」に近い状態にする。
- 本調査は**静的読み取りのみ**。ビルド・テスト・署名検証・ストア操作は一切実行していない。
- 秘密情報の値は本文書に記載していない。keystore・証明書・パスワード類は「存在と参照先」だけを記載する。
- 本番Supabaseへの適用、ストア提出、コミット、pushは行っていない。

## 0. 結論サマリ

| 領域 | 現状 | 項目Hで必要なこと |
|---|---|---|
| Android リリースビルド | 手順・署名方式・過去の署名済みAABは揃っている | JDK 21で `testDebugUnitTest lintDebug bundleRelease` を実行し、生成AABを外部署名して検証 |
| iOS リリースビルド | 手順・unsigned build確認・archive例は揃っている | Release archiveを作成し、署名・Bundle ID・Share Extensionを確認 |
| バージョン管理 | Android/iOSとも `1.0.27`。Android `43`、iOS `42` | 新規リリースなら両OSとも版上げが必要（後述） |
| ストア素材 | フィーチャーグラフィックあり。スクリーンショットは2026-05-13で陳腐化 | 最終RCから撮り直し、オーナー承認 |
| プライバシー申告 | 草案・チェックリストあり。コンソール入力はオーナー操作 | 最終バイナリに合わせてData Safety / App Privacyを確定 |
| リリースゲート | 作業ツリーが項目A並行実装でdirty。manifestのmigration headも古い | クリーンな状態でゲートを再実行し、manifestを更新 |
| オーナー操作 | Play Console / App Store Connect / 2FA / 署名 / 申告 / 提出 | ここで止め、必要操作を報告する（本体ブリーフの前提どおり） |

**判定: 手順はほぼ揃っているが、そのままでは実行不可。** 理由は (1) 作業ツリーがdirty、(2) `release-manifest.json` のmigration headが実体と不一致、(3) ランブック本文に旧バージョン記載が残る、(4) READMEとコードでminify方針が矛盾。これらを項目Hの冒頭で解消する必要がある。

## 1. 現在のバージョン・ID・管理場所

| 項目 | 現在値 | 管理場所 |
|---|---|---|
| Android applicationId | `jp.miyamibu.urlalbum` | `app/build.gradle.kts` |
| Android versionName | `1.0.27` | `app/build.gradle.kts` |
| Android versionCode | `43` | `app/build.gradle.kts` |
| iOS Bundle ID（本体） | `com.mibu.codebridge.ios` | `ios/URLSaveriOS.xcodeproj/project.pbxproj`、`ios/URLSaveriOS/Info.plist` |
| iOS Bundle ID（Share Extension） | `com.mibu.codebridge.ios.share` | `project.pbxproj`、`ios/URLSaverShareExtension/Info.plist` |
| iOS CFBundleShortVersionString | `1.0.27`（本体・Extensionとも） | 各 `Info.plist` |
| iOS CFBundleVersion | `42`（本体・Extensionとも） | 各 `Info.plist` |
| manifest | 上記値を記録 | `docs/release/release-manifest.json` |
| Supabase migration head（manifest） | `20261013090000_auto_group_for_shared_tag_invite_accept.sql` | 同上 |
| Supabase migration head（実体） | `20261115120000_list_shared_tag_group_invites.sql` | `supabase/migrations/` の最終ファイル |

補足:

- `scripts/verify_release_manifest.py` は manifest とソース（Gradle / Info.plist / migrations）を突合する。**現状のまま実行すると migration head 不一致で失敗する可能性が高い**（静的比較による推測。実行はしていない）。
- Android と iOS で build 番号の体系が異なる（43 / 42）。ストア間で揃える必要はないが、同一プラットフォーム内では必ず単調増加させる。
- 項目FでiOSに英語ローカライズを追加する場合、`Info.plist` の `CFBundleLocalizations` が現在 `ja` のみである点も更新対象になる。リリース準備と多言語対応の依存関係として扱う。

## 2. Android リリース手順

### 2.1 前提

- JDK 21（本体ブリーフの検証ゲート指定）。
- 作業ツリーがクリーンであること（`git status --porcelain` が空）。
- `local.properties` に必要なSDKパスがあること（値は記載しない）。
- リリース用のSupabase / メディアリゾルバ / 問い合わせ先の設定は、リポジトリ外の設定ファイルまたは環境変数で渡す。実値はドキュメント・ログ・チャットに出さない。

### 2.2 署名の現状（存在と場所のみ）

- `app/build.gradle.kts` には **`signingConfigs` ブロックが無い**。`release` ビルドタイプにも `signingConfig` 指定が無い。
- したがって `bundleRelease` が生成する `app/build/outputs/bundle/release/app-release.aab` は**署名なし**が既定。これは過去の運用と一致する（`docs/release/repo-go-evidence.md` に「リポジトリ生成AABは設計上unsigned」と明記）。
- 署名済みAABはリポジトリにコミットせず、`build/store/`（gitignore対象）に保管する運用。既存例:
  - `build/store/rinbam-1.0.27-43-play-signed-v3.aab`（最新の43）
  - `build/store/rinbam-1.0.27-42-play-signed.aab`
  - 過去版の `rinbam-1.0.26-41-play-signed.aab` など
- keystoreの存在場所（**ファイル名のみ。中身・パスワードは読まない**）:
  - `/Users/mimac/.urlsaver-signing/` 配下に `urlsaver-upload.jks`、`urlsaver-upload-20260715.jks`、`urlsaver-upload-reset-20260526-*.jks` が存在。
  - どれが現行のupload keyかは `docs/release/final-submission-checklist.md` の記録（`urlsaver-upload-reset-20260526-122511.jks`、alias `urlsaver-upload`）に依存する。**最終的な選択はオーナー確認事項**。
- 署名は `jarsigner` で行う（AABはJAR形式のため、APK用の `apksigner` ではなくJAR署名）。コマンド例はパスワードを引数に書かない形にする（対話入力またはリポジトリ外の保護された設定を使う）。具体的な署名コマンドはリポジトリに記録されていないため、**未確認**。過去の実施記録（`final-submission-checklist.md`）を再現するのが安全。

### 2.3 ビルドと検証

1. バージョンを決める。
   - 新規リリースなら `app/build.gradle.kts` の `versionCode` を+1、`versionName` を更新する。
   - 現在値のまま再提出するのは、ストア側で同一versionCodeが拒否されるため不可。
2. テスト・lint・release bundle:
   ```bash
   ./gradlew assembleDebug testDebugUnitTest lintDebug bundleRelease
   ```
   - 本体ブリーフの合格ラインは **586件・0失敗**（新規テスト分の増加は可）。
   - `lintDebug` の既存警告数は基準ではない。Fatal/Error 0を確認する。
3. 生成物:
   - `app/build/outputs/bundle/release/app-release.aab`（unsigned）
   - `app/build/outputs/mapping/release/mapping.txt`（R8 mapping）
4. リポジトリ内の検証スクリプト:
   ```bash
   bash scripts/verify_android_release_artifacts.sh app/build/outputs/bundle/release/app-release.aab
   ```
   - R8 mappingの埋め込み、native libraryの有無を確認する。
5. 外部署名後、署名済みAABに対して:
   - `jarsigner -verify -strict`
   - `bundletool` で package / versionCode / versionName / targetSdk を確認
   - 署名証明書がPlayに受け入れ済みのupload certificateと一致することを確認
   - 署名前後のpayloadが一致することを確認
6. Play Consoleへのアップロードは**オーナー操作**。Codexは行わない。

### 2.4 Androidの停止条件（既存ランブックより）

- 起動・共有保存時のクラッシュ
- アップグレード時のデータ消失
- package / 署名の不一致
- Export / MCP / ログへのraw body・prompt・token露出
- 共有タグが既定でAI対象になっている
- feature flagがOFFなのにDebug/provider UIが出る、または手動ハンドオフが確認工程を飛ばす

## 3. iOS リリース手順

### 3.1 前提

- XcodeとApple Developer Teamが設定されていること（Team IDは**未確認**。リポジトリに値は無い）。
- App Group / Associated Domains / Share Extensionのentitlementが維持されていること。
- 配布証明書・プロビジョニングプロファイル・App Store Connect APIキーはリポジトリ外で管理する。
- iOSプロジェクトは `ruby ios/generate_xcodeproj.rb` で再生成できる。`project.pbxproj` を直接編集した変更（項目A等）がある場合は、生成元スクリプトとの二重管理になっていないか確認し、再生成後の差分をレビューする。

### 3.2 署名の現状（存在と場所のみ）

- リポジトリ内に `.mobileprovision` / `.p12` / 証明書 / APIキーは置かない方針（`ios-testflight-checklist.md`）。
- Team IDと署名設定はXcodeまたは`xcodebuild`の引数で渡す。**現在のTeam IDは未確認**。
- 本体とShare Extensionの両方に同じTeam/プロファイルが必要。Bundle IDは上表のとおり。

### 3.3 ビルドと検証

1. バージョンを決める。
   - 新規リリースなら `ios/URLSaveriOS/Info.plist` と `ios/URLSaverShareExtension/Info.plist` の `CFBundleShortVersionString` / `CFBundleVersion` を**両方**更新する。
   - 本体とExtensionでbuild番号を揃える（現在は両方42）。
2. iOSプロジェクトを再生成する（新しいSwiftファイルやリソースを追加した場合は必須）:
   ```bash
   ruby ios/generate_xcodeproj.rb
   ```
   - `project.pbxproj` を直接編集した変更がある場合は、再生成で失われないか確認する。生成後は `git diff -- ios/URLSaveriOS.xcodeproj/project.pbxproj` をレビューする。
3. シミュレータテスト:
   ```bash
   xcodebuild \
     -workspace ios/URLSaveriOS.xcodeproj/project.xcworkspace \
     -scheme URLSaveriOS \
     -destination 'platform=iOS Simulator,name=iPhone 17 Pro Max' \
     test
   ```
   - 合格ラインは **288件以上・0失敗**（skipは既存の実機依存のみ）。利用可能なdestinationは `xcodebuild ... -showdestinations` で確認する。
4. 署名なしコンパイル確認:
   ```bash
   xcodebuild \
     -project ios/URLSaveriOS.xcodeproj \
     -scheme URLSaveriOS \
     -configuration Release \
     CODE_SIGNING_ALLOWED=NO \
     clean build
   ```
5. 署名付きarchive（オーナー環境で実行。署名値はシェル履歴に残さない）:
   ```bash
   xcodebuild \
     -project ios/URLSaveriOS.xcodeproj \
     -scheme URLSaveriOS \
     -configuration Release \
     -destination 'generic/platform=iOS' \
     archive \
     -archivePath build/archives/URLSaveriOS-<version>-<build>.xcarchive
   ```
6. archive/export後、以下を確認:
   - 本体 `com.mibu.codebridge.ios`、Extension `com.mibu.codebridge.ios.share`
   - 両方の署名と `get-task-allow=false`
   - App Group / Associated Domains entitlement
   - 本番/ローカルのruntime設定が意図どおり（値を出力しない）
7. App Store Connectへのアップロードは**オーナー操作**。Codexは行わない。
8. TestFlight内部テストで `docs/release/manual-qa-matrix.md` のiOS sectionを実行する。

### 3.4 iOSの停止条件（既存ランブックより）

- 起動・Share Extension・保存・Export時のクラッシュ
- アップグレード後のデータ消失
- Bundle ID / Team / 署名の不一致
- Privacy Manifest / App Privacyの不一致
- raw body・prompt・tokenの露出
- feature flagがOFFなのにDebug/provider UIが出る

## 4. ストア素材・プライバシー申告の現状

| 素材 | 現状 | 根拠・備考 |
|---|---|---|
| Google Play フィーチャーグラフィック | あり（1024×500） | `artifacts/store-assets/google-play-feature-graphic-1024x500.png` |
| Android スクリーンショット | 2026-05-13撮影の6枚。ホーム/追加/詳細/タグ/アーカイブ/Export | `artifacts/store-assets/screenshots/2026-05-13/android/` |
| iOS スクリーンショット | 2026-05-13撮影のホーム1枚のみ | `artifacts/store-assets/screenshots/2026-05-13/ios/01-home.png` |
| スクリーンショットの最終判定 | `NEEDS_USER_ACTION` | `docs/release/screenshot-capture-plan.md`。最終RCからの完全セットが未作成 |
| ストア説明文 | 日本語・英語の草案あり。ただし版番号が旧い | `docs/release/store-listing-draft.md` に `1.0.17 (21)` / `1.0.19 (21)` 等の旧記載が残る |
| Android Data Safety | 草案・チェックリストあり。コンソール入力はオーナー | `docs/release/privacy-data-safety-draft.md` |
| iOS App Privacy | 草案・チェックリストあり。コンソール入力はオーナー | `docs/release/privacy-policy-and-store-disclosure-checklist.md` |
| プライバシーポリシーURL | 公開済みかを最終確認する必要あり | ランブックの停止条件に「公開され現行であること」とある |
| App Links SHA-256 | プレースホルダ（beta/debug値） | `web/invite-link/.well-known/assetlinks.json`。Play App Signing確定後に置換 |
| Universal Links Team ID | プレースホルダ（beta/provisioning値） | `web/invite-link/.well-known/apple-app-site-association`。Apple Team確定後に置換 |
| アプリアイコン | Android mipmap / iOS AppIcon とも存在 | 最終的な視覚承認はオーナー判断 |

**重要**: 現在のスクリーンショットは項目A〜Fの実装前のUIであり、バックアップ・ウィジェット・多言語の画面が反映されていない。最終RCでの撮り直しが必須。

## 5. オーナー自身の操作が必要な手順（ここで止まる）

以下はCodexが代行しない。項目Hの報告書には「提出直前の状態」と「必要なオーナー操作」を書いて止める。

### Android

1. Play Consoleへのログイン（2FA含む）。
2. 署名済みAABのアップロード（Internal testing / Closed testing / Productionの選択）。
3. versionCode / versionNameの確認。
4. テスター追加、opt-inリンクの保存。
5. Data Safetyフォームの最終入力・送信。
6. 必要に応じたClosed testing（新規個人アカウントの12テスター×14日要件の該当可否判断）。
7. 審査提出、段階的ロールアウト、停止/復旧判断。
8. Play App SigningのSHA-256を`assetlinks.json`へ反映。

### iOS

1. Apple Developer Portal / App Store Connectへのログイン（2FA含む）。
2. Team ID、App ID、App Group、Associated Domains、プロビジョニングの最終確認。
3. 配布証明書でのarchive/export、TransporterまたはOrganizerからのアップロード。
4. App Privacy（Privacy Nutrition Labels）の最終入力・送信。
5. TestFlight内部テストグループへの追加。
6. 審査メモ・テストアカウント（必要な場合）の用意。
7. 審査提出、リリース方式（手動/自動）の選択。
8. Universal LinksのTeam IDを`apple-app-site-association`へ反映。

### 共通

- 本番Supabaseのmigration適用判断（新RPC `list_shared_tag_group_invites` はローカル検証済みだが、本番適用はオーナー判断）。
- 本番シークレットの投入（名前は `docs/release/production-secrets-and-flags.md`。値は読まない・書かない）。
- プライバシーポリシー / 利用規約 / 問い合わせ先の公開状態の最終確認。
- ストア説明文・スクリーンショット・アイコンの最終承認。

## 6. 陳腐化・矛盾の一覧（根拠付き）

行番号は執筆時点（2026-11-16）のもの。並行項目Aの変更でREADME等は既にずれているため、編集前に該当節を再確認する。

| # | 内容 | 根拠 | 項目Hでの扱い |
|---|---|---|---|
| 1 | Androidランブック本文が `versionName=1.0.17` / `versionCode=21` のまま | `docs/release/android-internal-testing-checklist.md` 16行目。同ファイル8行目のsnapshotは `1.0.27 / 43` | 16行目を現行値へ更新 |
| 2 | manifestのmigration headが実体より古い | `release-manifest.json` は `20261013090000...`、実体は `20261115120000_list_shared_tag_group_invites.sql` | manifestを更新。`verify_release_manifest.py` を再実行 |
| 3 | READMEが `isMinifyEnabled=false` 維持と記載 | `README.md` の「Release Build Policy」節（執筆時点213行目）。`app/build.gradle.kts` の `release` ブロックは `isMinifyEnabled = true` | どちらを正とするか**オーナー判断**。コードが実態ならREADMEを更新 |
| 4 | ストア説明文の版番号が旧い | `store-listing-draft.md` 4行目に `1.0.17 (21)` / `1.0.19 (21)`、本文にも旧版記載 | 最終版に合わせて更新。過去の提出記録は消さず履歴として残す |
| 5 | Androidランブックのmigration head記載も旧い | `android-internal-testing-checklist.md` 10行目 | 上記#2と同じ |
| 6 | スクリーンショットが最終RCでない | `screenshot-capture-plan.md` の `NEEDS_USER_ACTION` | 最終RCで撮り直し |
| 7 | `final-submission-checklist.md` は歴史的記録を含む | 同ファイルに1.0.23〜1.0.27の提出記録が混在 | 現行手順として再利用せず、事実確認に使う |
| 8 | iOS `CFBundleLocalizations` が `ja` のみ | `ios/URLSaveriOS/Info.plist` 7-10行目。projectの`knownRegions`は`en, Base`、`developmentRegion=en` | 項目F完了後に整合を取る |
| 9 | 作業ツリーがdirty | 項目A並行実装で `AppContainer.kt` 等が変更中 | 項目A完了・コミット後にクリーンな状態でHを実行 |
| 10 | `build/store/` の最新AABは項目A〜F実装前 | 2026-10-15の43が最新 | 新実装を含むAABを作り直す |

## 7. 提出前チェックリスト（リポジトリ内で完結する部分）

- [ ] 項目A〜Gの変更がコミットされ、作業ツリーがクリーン。
- [ ] `git diff --check` が空。
- [ ] `bash scripts/check_launch_readiness.sh` が通る（クリーンなツリーが前提）。
- [ ] `python3 scripts/verify_release_manifest.py` が通る（migration head更新後）。
- [ ] `bash scripts/check_release_hygiene.sh` が通る。
- [ ] `python3 scripts/verify_mobile_ui_contract.py` がPassed。
- [ ] Android: JDK 21で `assembleDebug testDebugUnitTest lintDebug bundleRelease` が合格（586件以上・0失敗）。
- [ ] Android: `verify_android_release_artifacts.sh` がOK。
- [ ] Android: 署名済みAABのpackage/version/署名/payloadを確認。
- [ ] iOS: プロジェクト再生成後も `project.pbxproj` の意図した変更が保持されている（再生成する場合）。
- [ ] iOS: `xcodebuild test` が288件以上・0失敗（skipは既存の実機依存のみ）。
- [ ] iOS: `CODE_SIGNING_ALLOWED=NO` のRelease buildが成功。
- [ ] iOS: 本体・Extensionのversion/buildが一致。
- [ ] iOS: 署名付きarchive/exportが成功し、Bundle ID・entitlement・`get-task-allow=false` を確認。
- [ ] ストア説明文の版番号・機能記載が最終バイナリと一致。
- [ ] スクリーンショットが最終RCで、個人情報・実招待トークンを含まない。
- [ ] Data Safety / App Privacyの草案が最終バイナリのデータフローと一致。
- [ ] `docs/rinbam-canonical-spec.md` とREADMEの「未導入」「Deferred」記述が実装済み状態に更新済み。
- [ ] 本番migrationの適用要否をオーナーが判断済み。
- [ ] オーナー操作一覧（第5節）を報告書に転記済み。

## 8. 未確認・オーナー判断事項

### 未確認（このセッションでは確認していない）

- 署名済みAABの実在検証（`jarsigner` / `bundletool` は未実行）。
- iOSのTeam ID、配布証明書、プロビジョニングプロファイルの現行性。
- App Store Connect / Play Consoleの現在の審査・公開状態。
- 本番Supabaseのmigration適用状態（項目2の報告書では適用済みと記録されているが、本セッションでは再確認していない）。
- プライバシーポリシーURLの公開状態。
- `check_launch_readiness.sh` / `verify_release_manifest.py` の現在の実行結果（未実行）。

### オーナー判断事項

1. 今回のリリースで版上げするか（Android 43→44、iOS 42→43 など）。項目A〜Fの新機能を含めるなら必須。
2. `isMinifyEnabled` を `true` のままにするか、READMEどおり `false` に戻すか。
3. 現行のupload keystoreをどれにするか（`urlsaver-upload.jks` 系が複数存在）。
4. Closed testingの12テスター×14日要件に該当するか。
5. ストア説明文で共有タグクラウド/アカウント機能をどう表現するか（local-only構成かcloud-enabled構成か）。
6. 本番migration `20261115120000_list_shared_tag_group_invites.sql` を適用するか。
7. スクリーンショットの最終セットと掲載順。

## 9. 実装セッションへの申し送り

- 項目Hの最初に**第6節の矛盾解消**を行う。特にmanifestとAndroidランブックの版番号は、放置すると検証スクリプトが落ちる。
- ビルドは項目A〜Gのコミット後、クリーンなツリーで1回だけ実行する。並行セッションが作業中の間は実行しない。
- 署名済みAABの作成・アップロードはオーナー操作領域。Codexは「unsigned AABの生成と検証」までで止める。
- iOSは`CODE_SIGNING_ALLOWED=NO`のRelease buildまでをCodex側の確認とし、署名付きarchiveはオーナー環境で行う。
- 報告書には「ビルド結果」「署名確認結果」「ストア提出直前の状態」「オーナーに必要な操作」を分けて記載する。提出・公開・審査通過を推測で書かない。
