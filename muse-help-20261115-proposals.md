# りんばむ オーナー向け提案書（2026-11-15）

- 作成目的: 実装セッション（`muse-help-20261115-report.md` を作る側）とは別に、オーナーが意思決定できるよう「新機能・改善機能」「デザイン改善」「ロードマップ」を提案する。
- 本書の性質: **提案のみ**。本書の作成以外にコード・文書・設定は変更していない。
- 根拠: 実在のコードと文書のみ。推測で書ける部位は「要確認」と明示する。
- 主な根拠ファイル:
  - `README.md`、`DESIGN.md`、`AGENTS.md`
  - `docs/rinbam-canonical-spec.md`（採用/不採用/Deferred の正準仕様）
  - `docs/mobile-ui-regression-contract.md`（UI 巻き戻り防止契約）
  - `docs/ai/ai-safe-export-contract.md`（AI-safe Export 契約）
  - `docs/phase1b-ux-checklist.md`、`docs/qa/rinbam_canonical_story_status.csv`（QA トラッカー）
  - Android: `app/src/main/java/jp/mimac/urlsaver/ui/UrlSaverRoot.kt`、`ui/ExportScreen.kt`、`ui/SharedTagCloudScreens.kt`、`data/ExportRepository.kt`、`ShareReceiverEntrypointRouter.kt`、`AndroidManifest.xml`
  - iOS: `ios/URLSaveriOS/UI/RootView.swift`、`UI/ExportSheet.swift`、`App/URLSaverAppModel.swift`、`URLSaverShared/Data/ExportArchiveBuilder.swift`
  - バックエンド: `supabase/migrations/*`（特に `20261013090000_auto_group_for_shared_tag_invite_accept.sql`）、`web/invite-link/invite/invite.js`
- QA トラッカーの現状（`docs/qa/rinbam_canonical_story_status.csv`、59 stories）:
  `PASS 27 / BLOCKED_EXTERNAL 23 / PARTIAL 4 / LOCAL_ONLY 1 / REMOVED 4`。PARTIAL の残 gate は主に実機確認（US-013 メタデータ再取得、US-021 プロフィール、US-025 エクスポート、CH-013 ChatGPT活用例）と署名/配布（US-028）。
- 実装規模の目安表記: **S**（約0.5日以内・画面/文言単位）、**M**（1〜3日・複数画面＋テスト）、**L**（3日以上・複数領域または契約更新を伴う）。

---

## 1. おすすめの新機能・改善機能の提案

区分の意味:
- **[制約内]**: 現行機能・正準仕様の採用済み項目の範囲内で実装可能。
- **[契約更新]**: 既存の文書契約（README / docs/ai / 正準仕様）の明示的な更新を伴う。オーナー指示がある場合のみ実施。
- **[要承認の拡張案]**: 正準仕様の Deferred / Out of Scope に触れるため、事前にオーナー承認が必要。

### 1-1. グループ・招待まわりの「状態が見える化」改善 [制約内]

- **狙い**: オーナー報告の「招待が使えないことがある／招待経路が分散／メンバー同一性の不整合」に対し、実装側のバグ修正に加えて、ユーザーが状態を自己判断できる UI を用意する。
- **具体案**:
  1. グループ詳細に「同期状態」を常設表示する。現状 Android のグループ一覧は「同期状態を確認中 / 同期済み」の 2 値テキストのみ（`UrlSaverRoot.kt` の `SharedTagGroupListContent`）、iOS のグループカードは権限と件数のみ（`RootView.swift` の `SharedTagGroupCard`）。**同期失敗・最終同期時刻・再同期ボタンはグループ画面に存在しない**。
  2. オーナー向けに「発行済み招待の状況」（期限・失効・未使用）をグループ詳細から確認できる表示を追加。バックエンドの `shared_tag_group_invites` は `token_hash / expires_at / revoked_at` を持つ（`supabase/migrations/`）ため、データモデル上は表示可能。**一覧取得用 RPC の有無は要確認**（無ければ read-only RPC の追加が必要＝migration 追加）。
  3. 招待リンク作成直後のフィードバックを両 OS で統一。Android は「グループ招待リンクをコピーしました」SnackBar＋共有先選択、iOS は UIPasteboard への自動コピー＋共有シートでコピー確認が出ない。どちらも「コピーされたこと」を明示する 1 文を入れる。
- **ユーザー価値**: 「招待が壊れている」のか「まだ同期が終わっているだけ」なのかをユーザーが判別でき、サポート問い合わせが減る。
- **実装規模**: 1 は M（両 OS のグループ画面＋同期ステータス ViewModel）、2 は M〜L（RPC 追加の有無で変動）、3 は S。
- **DESIGN.md スコープ制約との関係**: 正準仕様「Shared Tags, Groups, Cloud Sync」の Adopted に「同期失敗時は失敗表示と再同期ボタンを出す」「同期中は小さく状態表示する」と既に記載があり、これを満たす方向の改善。WebView・新依存関係・認可の拡大は不要。RPC 追加時は「DB schema 変更では実機データを消さない migration を優先」（正準仕様 DB And Migration）を遵守。

### 1-2. 招待導線の一本化（オーナー発行リンクのみ）の設計明文化 [制約内]

- **狙い**: 「いろいろな方法で招待できてしまう」への対応として、仕様として許される入口を明示し、UI から意図しない招待経路を消す。
- **現状の実測**:
  - 正準仕様は「同一端末向けローカルリンクは `urlsaver://tag/{tagId}`、cross-device は `urlsaver://invite/{token}`、招待リンク発行はオーナーだけ」と明記（README Shared Tag Invite Sync MVP / `DefaultTagRepository.kt:1743`）。
  - 深リンク受信は Android では `urlsaver://tag` / `urlsaver://invite` / `urlsaver://promo` と正典 HTTPS ホスト（`rinbam-app.miyamibu.chatgpt.site` と legacy `miyamibu.xyz`）をホスト検証付きで受ける（`AndroidManifest.xml`、`ShareReceiverEntrypointRouter.kt`）。iOS も `IncomingURLRoute` で同等のホスト検証を持つ（`URLSaverAppModel.swift:2643-2762`）。
  - タグ単体招待の受理時には自動グループ作成が走る（`20261013090000_auto_group_for_shared_tag_invite_accept.sql`）。同一タグ・同一オーナーの自動グループは unique index で 1 本に収束する設計になっており、メンバー同一性の「別グループ化」問題への対策は既に入り始めている。**この migration より前に作られたデータで不整合が残るかは要確認**。
- **具体案**: 招待発行 UI を「グループ詳細（オーナー）」と「共有タグ詳細（オーナー）」に限定して棚卸しし、その他の画面から招待語の導線が出ないよう監査する。詳細は実装セッションの棚卸し結果待ちとし、本書では「残す経路を報告書に明記して残す」という依頼条件（`muse-help-20261115-request.md` 課題2）を支持する。
- **ユーザー価値**: 「どのリンクを作ればいいか」が一意になり、失効・再発行の判断もオーナーに集約される。
- **実装規模**: 監査と UI 絞り込みは M。経路削除がデータ互換に触れない範囲（UI 導線のみ）なら低リスク。
- **DESIGN.md スコープ制約との関係**: 現行機能の整理でありスコープ拡大なし。正準仕様「Rejected: 未運用の連携欄を通常 UI に出さない」の精神にも合致。

### 1-3. AI 共有 ZIP の受け手体験改善（ファイル名固定＋README/manifest の読みやすさ） [契約更新]

- **狙い**: `muse-help-20261115-request.md` 課題3（`rinbam.zip` 固定＋AI 側の読みやすさ）を、契約を壊さずに実現するための設計方針を先に固める。
- **現状の実測**:
  - 現行ファイル名: Android `rinbam-chatgpt-<timestamp>.zip`（`ExportRepository.kt:625-630`）、iOS 同名（`ExportArchiveBuilder.swift:337-338`）。通常エクスポートは `urlsaver-export-<timestamp>.zip`。
  - `docs/ai/ai-safe-export-contract.md` は「出力は `rinbam-chatgpt-YYYYMMDD-HHmmss.zip` 形式のZIPだけとする」と契約固定している。
  - `README_FOR_AI.md` は日本語の引き渡しルール＋活用例 1〜34（契約テストで全項目照合）を含む（`ExportRepository.kt:1386-1472`）。manifest は `generatedAt / appVersion / entryCount` 等を既に持つ。
  - `entries/*.md` は `- Public Safe ID:` 等の英語ラベル行の単純な箇条書き（`ExportRepository.kt:1121-1171`）。
- **具体案**:
  1. ファイル名を `rinbam.zip` に固定する場合、**`docs/ai/ai-safe-export-contract.md` の該当契約行と関連テストを同じ差分で更新する**。タイムスタンプ廃止は再取得時の上書き・混在を招くため、受け手側での区別は manifest の `generatedAt` に寄せる設計を推奨。
  2. `README_FOR_AI.md` の先頭に「読む順序（manifest → entries.jsonl → entries/*.md）」を 3〜5 行で追加。既存の安全節（信頼できない参考データ扱い、質問は ZIP 外）は維持。
  3. `manifest.json` に「件数・範囲（タグ名/状態）・生成日時・redaction 適用状況」の要約ブロックを追加（契約上の必須フィールドは減らさない）。
  4. `entries/*.md` の見出しを「タイトル / URL / タグ / 保存日 / 要点」の固定順に整理（raw `fetchedBody` は出さない、`bodyExcerpt` 上限 1000 字の契約は維持）。
- **ユーザー価値**: ChatGPT 等への添付時に「どのファイルか分からない」「AI が構造を読み違える」問題が減る。
- **実装規模**: M（両 OS のリポジトリ層＋契約 docs＋既存テスト更新）。
- **DESIGN.md スコープ制約との関係**: AI-safe 契約（raw body 非出力・redaction・`aiEligible=false` 既定）は変更しない。ファイル名は契約変更なので **[契約更新]** 区分。オーナーが 2026-11-15 依頼で明示指示済みのため実施可能だが、docs/ai との同時更新が条件。

### 1-4. エクスポート範囲「現在の検索・タグ絞り込み結果」の実装状況確認 [制約内・要確認]

- **狙い**: 正準仕様「Export And Backup Boundary」の Adopted に「範囲選択を用意する。全件、保存中のみ、アーカイブのみ、**現在の検索・タグ絞り込み結果のみ**」とある。一方、現行 `ExportScope` は `ALL / SINGLE_TAG / MULTIPLE_TAGS / SHARED_TAGS_ONLY` に追加フィルタ（状態・サービス・メモ・日付）という構成で、**検索結果スコープは確認できなかった**。
- **具体案**: まず実装セッションに「採用済み仕様に対する実装差分か」を確認させる。未実装なら、検索条件オブジェクトを Export リクエストへ渡す拡張として実装する（検索ロジック自体は既存）。
- **ユーザー価値**: 「いま見ている一覧をそのまま AI に渡したい」という直感操作が成立する。
- **実装規模**: 確認のみなら S。未実装だった場合の実装は M〜L（検索条件の直列化＋両 OS 同期）。
- **DESIGN.md スコープ制約との関係**: 正準仕様採用済み項目の取りこぼし確認であり、新規スコープではない。README 側の記載追加が不要かは実装結果後に判断。

### 1-5. 削除予約（pending delete）の可視化改善 [制約内・要確認]

- **狙い**: 削除猶予＋Undo は実装済みだが、猶予期限内にユーザーが「削除予約した項目はどこで見られるか」を追いにくい可能性がある。
- **具体案**: 詳細画面に「削除予約中（あと◯時間で完全削除）」の状態行と「取り消し」導線を出す（一覧レイアウトは契約で固定のため触らない）。**現状の詳細表示が既にこれを示すかは要確認**。
- **ユーザー価値**: 誤って左スワイプした URL が「消えた」ように見える恐怖を減らす。
- **実装規模**: S〜M。
- **DESIGN.md スコープ制約との関係**: 削除猶予・Undo は Phase 1a のコア機能であり、文言・状態の明示化は DESIGN.md「Silent failure is forbidden / 状態を明示」に直結。一覧カードの表示ルール契約（自作タグ優先表示等）は変更しない。

### 1-6. 問い合わせ導線への非機密診断情報添付（任意・OFF 既定） [要承認の拡張案]

- **狙い**: クラッシュレポート未導入（README に「未導入で公開可」と運用判断を文書化済み）の中で、再現手順が書けないユーザーからの問い合わせ品質を上げる。
- **具体案**: `contact-support` Edge Function 導線（実装済み）に、ユーザーが明示オンにしたときだけ「アプリバージョン / OS バージョン / 端末種別」程度の非機密情報を本文に追記する。トークン・URL 履歴・保存内容は含めない。
- **実装規模**: S〜M。
- **DESIGN.md スコープ制約との関係**: 外部サービス追加は不要（既存 Edge Function の payload 拡張）だが、プライバシー説明（`README.md` Privacy / Local Storage Policy、web の privacy ページ）との整合確認が必要なため拡張案扱い。Zero-Cost Infrastructure Policy 上も新コストなし。

### 1-7.（参考）拡張案として整理すべき Deferred 項目 [要承認の拡張案]

正準仕様の Deferred List / P2 に明示的に置かれているため、現時点では実装しない。将来的に着手するならこの順で承認を取るのが望ましい:

| 案 | 正準仕様上の位置づけ | 承認時に必要な検討 |
|---|---|---|
| AI によるタイトル/タグ候補/日付候補 | Deferred（テキストカード節・P2） | AI-safe 契約との境界、オフライン動作、外部 API の zero-cost 制約 |
| 本物のバックアップ/復元 | Deferred（Export はバックアップでないと明示） | `allowBackup=false` ポリシーとの整合、暗号化・復元先の設計 |
| 写真アプリへの保存 | Deferred（メディアビューアに将来スペースあり） | 権限ダイアログとプライバシー説明の追加 |
| クラッシュレポート導入 | README で「未導入で公開可」と運用判断済み | プライバシー/Data safety の更新、zero-cost 対象サービスの選定 |
| ホーム画面ウィジェット / 多言語対応 | 正準仕様に記載なし（= 未承認の新スコープ） | Phase 1c 相当の扱いとして明示承認を得る |

注意: DESIGN.md の Avoid にある「WebView、未承認の高度検索/タグ、Hilt/Koin、Phase 1c の先行実装」はどの案でも維持する。

---

## 2. デザイン改善の提案

### 2-1. ホーム画面の iOS / Android 統一の方向性

**方向性の提案**: 「視覚の完全コピー」ではなく、**情報階層・操作順・状態文言を 1 つの仕様に固定し、外観は各 OS の作法に任せる**（DESIGN.md Visual Direction: "iOS should follow ... platform conventions rather than copying Android visuals exactly"）。実装前に両 OS の差分一覧を docs に作ることを推奨（`muse-help-20261115-request.md` 課題1の指示どおり）。

実読みで確認できた差分（統一の候補）:

| 項目 | Android（`UrlSaverRoot.kt`） | iOS（`RootView.swift`） | 統一の提案 |
|---|---|---|---|
| 下部バー背景色 | ウォーム系固定トークン `MainBottomBarColor=#E9E1D7` 等 | `HomeMenuPalette.gradient(for:)` で選択中ホーム背景から生成 | どちらか一方へ寄せる。背景色4色（ベージュ/さくら/ラベンダー/ミント）と共鳴させるなら iOS 方式が自然。固定に寄せるなら契約文書に理由を残す |
| 中央 ＋ ボタン | 76dp・下部バー Box 内 offset y=61dp | 76pt・`ScaledMetric` で拡縮、バー上端より上に出る（AGENTS.md が iOS の突出を要求） | 直径・突出量・押下領域を共通の「ジオメトリ仕様」として docs 化し、両 OS で同じ見え味に。iOS の突出要件は維持 |
| AI チップの位置 | 下部バー Box 内 top-end（padding top 8 / end 14、min 高さ 48dp） | バー背景の上端より上に offset（`y: -(barBackgroundHeight - 24)`） | 「バー右上・バー背景から半分浮く」など基準を 1 つ決めて両 OS 適用。押下領域 48dp/44pt 以上を確保 |
| AI 選択 UI | `AlertDialog` のアイコン付きリスト | `.medium` デテントのシート（公式アイコン 42pt＋chevron＋閉じる） | Android を ModalBottomSheet 化してシートに統一（新依存なし）。プロバイダ順 ChatGPT→Gemini→Claude→DeepSeek は両 OS 実装済みで維持 |
| ＋ボタンの読み上げ | `contentDescription = "追加"` | `accessibilityLabel = "URLを追加"` | 文言を 1 つに統一（例: 「URLを追加」）。`mobile-ui-regression-contract.md` の静的ガード対象に追加すると巻き戻り防止になる |
| ラベル拡縮の論理 | 幅＋フォントスケールで `shouldUseExpandedMainBottomBar` | `dynamicTypeSize.isAccessibilitySize` で上限変更 | 閾値の考え方を docs に 1 行ずつ明記（挙動統一より、意図の文書化を優先） |
| タイトル押下で全解除 | 実装あり（`returnToMainHome`、canonical Adopted） | iOS 側の同挙動は今回の実読みでは確認できず（**要確認**） | 確認のう両 OS で同挙動に。これは canonical「Adopted: `りんばむ` タイトルを押すとホームへ戻る」の履行確認 |

統一時に守るべき既存契約（変更禁止）:
- 下部バー 5 アクション固定（グループ/エクスポート/中央＋/タグ/アーカイブ）、AI は 6 個目に追加しない。
- カードのタップは詳細遷移のみ、自作タグ付きカードの表示ルール、選択バーの項目順。
- Info 系アイコンの非表示、使い方と初回オンボーディングの分離。
- 変更後は `python3 scripts/verify_mobile_ui_contract.py` を変更前後に実行（回帰契約の必須手順）。大きな変更は `artifacts/ui-review/2026-11-15/` への証跡保存。

### 2-2. グループ設定画面の使い勝手

実読みで確認できた改善点（どれも正準仕様の Adopted をよりよく満たす方向）:

1. **招待ボタン文言の不一致**: Android「編集者招待 / 閲覧者招待」、iOS「編集者招待 / 閲覧招待」。どちらかに統一（推奨: 「閲覧者招待」）。
2. **同期状態の伝達**: 上記 1-1 のとおり。グループ画面内に「同期中（小さく）/ 失敗＋再同期 / クラウド無効・未サインイン時の案内」を揃える。未サインイン時の案内は正準仕様 Adopted（「共有タグ入口は表示し、サインインしていなければ押下時にサインイン案内」）と整合。
3. **メンバー行の操作の大きさ**: iOS のメンバー管理は 14pt のテキストボタンが横並び（`RootView.swift:2936-2949`）。Apple の推奨 44pt タップ領域を確保するため、Android 側と同じくボタン形状＋最小高さを付ける。
4. **メンバー名のフォールバック表示**: 両 OS とも「表示名が無ければ `メンバー + ID先頭8文字`」。同一人物が別表示になる問題（オーナー報告）に対し、表示は「Supabase Auth の user_id を唯一の同一性キーにする」ことを UI 文言レベルでも明示（例: 同じユーザーの重複行は見せない）。根拠修正は実装セッションの調査待ち。
5. **危険な操作の見え方**: 両 OS とも「危険な操作 + グループを削除」を画面下部に置く構成は揃っている。iOS は赤系の全面ボタン、Android は errorContainer 内の OutlinedButton。色以外にも「削除後の挙動説明」（配下タグ自体は消えない等）が両方あるので、この文面だけ差分チェックして同一化する。
6. **招待リンク作成の確認導線**: 現状はボタン押下→即発行→共有。誤ロール発行の取り消しコストを下げるため、「編集者/閲覧者」選択→確認→発行の 2 段階も候補（M）。ただし操作を増やしすぎないよう、1 タップ維持＋作成後ダイアログにロール明記の軽い案も併記してオーナー選択に委ねる。

### 2-3. その他の画面の一貫性・アクセシビリティ

1. **タッチターゲット監査**: DESIGN.md Accessibility「Touch targets should follow native platform expectations」。Android は 48dp、iOS は 44pt を基準に、グループ画面・選択バー・詳細アクションを一覧化して不足箇所を潰す（S〜M）。
2. **色だけに依存しない状態表示**: metadata 状態はカード上では「ドット」で示される箇所がある。タグなしカードではドット非表示が契約（回帰契約「Local Tags On Cards」）。タグ付きカードでドットだけが状態を伝える場合、TalkBack/VoiceOver のラベルに状態文言が含まれるかを実査する（S）。`phase1b-ux-checklist.md` の UX-101〜112 の文言契約は Android で unit test 済み。iOS 側の同文言一致を確認する。
3. **動的タイプサイズ**: Android は `OrbitCappedFontScale` でフォントスケールに上限を設けている箇所がある（例: 下部バー 1.3 倍上限）。iOS は `ScaledMetric`。上限は実装判断として妥当だが、「どこで上限を掛け、何を読み飛ばさない保証にするか」を docs に記録する提案（S）。
4. **スワイプ操作の代替経路**: DESIGN.md「Swipe actions need visible alternative paths when possible」。アーカイブ/削除は詳細画面からも可能（正準仕様 Adopted）だが、一覧上の初見ユーザー向けに「右へスワイプでアーカイブ」の軽い案内は iOS アーカイブ一覧に実装済み（`RootView.swift` "右へスワイプでアーカイブ"）。Android のアーカイブ一覧にも同等の軽い案内があるか確認し、無ければ足す（S）。
5. **文言パリティ監査**: 「保存しました / 3件中2件保存しました / すでに保存済みです / アーカイブから戻しました / 削除を取り消しました」等の通知文は正準仕様で固定済み。両 OS の差分を表にして、差異があれば契約側に合わせる（S〜M）。
6. **アイコンの意味統一**: 下部バーのアイコンは Android Material / iOS SF Symbols で別物だが役割は同じ。意味（accessibilityLabel）の一致表を docs に置くと回帰レビューが速くなる（S）。

---

## 3. 優先度順ロードマップ案

> 前提: 実装セッションは `muse-help-20261115-request.md` の課題1〜3を進行中。本ロードマップはそれと重複しない形で補完する。全変更に共通: `verify_mobile_ui_contract.py`、`./gradlew assembleDebug/testDebugUnitTest/lintDebug`、iOS ビルド検証を検証ゲートに含める。

### すぐやる（現行サイクル、S〜M）

| # | 内容 | 規模 | 区分 | 根拠 |
|---|---|---|---|---|
| 1 | ホーム両 OS の差分一覧を docs 化し、ラベル（追加/URLを追加）・AIチップ位置・＋ジオメトリなど低リスク差分を統一 | M | 制約内 | §2-1、課題1 |
| 2 | AI 共有 ZIP の `rinbam.zip` 固定＋README_FOR_AI 先頭の読む順序＋manifest 要約 | M | 契約更新（オーナー指示済み） | §1-3、課題3 |
| 3 | グループ招待・メンバー同一性の不具合修正（実装セッション）に合わせ、招待文言統一（閲覧者招待）と作成後フィードバック統一 | S | 制約内 | §2-2、課題2 |
| 4 | 通知・エラー文言の両 OS パリティ監査（正準仕様の固定文言に合わせる） | S | 制約内 | §2-3-5 |

### 次にやる（次の 1〜2 サイクル、M）

| # | 内容 | 規模 | 区分 | 根拠 |
|---|---|---|---|---|
| 5 | グループ画面への同期状態・再同期・未サインイン案内の常設化（両 OS） | M | 制約内 | §1-1、正準仕様 Adopted |
| 6 | 発行済み招待の状況表示（期限/失効）※RPC 要確認 | M〜L | 制約内（migration 時は非破壊） | §1-1 |
| 7 | アクセシビリティパス: タッチターゲット、読み上げラベル、色非依存状態、大文字サイズでの検証記録（`artifacts/ui-review/`） | M | 制約内 | §2-3、DESIGN.md Accessibility |
| 8 | エクスポート範囲「現在の検索・絞り込み結果」の実装有無確認と、未実装なら実装 | S→M | 制約内（正準仕様採用済み） | §1-4 |
| 9 | 詳細画面の削除予約状態表示＋取り消し導線（要確認のうえ実装） | S〜M | 制約内 | §1-5 |
| 10 | PARTIAL 残 gate の解消（US-013/021/025 の実機確認、US-028 署名）を QA トラッカーで進める | M | 運用 | `rinbam_canonical_story_status.csv` |

### 将来（オーナー承認を取ってから）

| # | 内容 | 規模 | 区分 | 備考 |
|---|---|---|---|---|
| 11 | AI タイトル/タグ/日付候補（テキストカード中心の軽量版から） | L | 要承認の拡張案 | Deferred 解除の判断を先に。zero-cost（オフライン/クライアント側処理）で始めるのが安全 |
| 12 | 本物のバックアップ/復元 | L | 要承認の拡張案 | `allowBackup=false` ポリシーの見直しと暗号化設計が必要 |
| 13 | 写真アプリへのメディア保存 | M | 要承認の拡張案 | Deferred。権限とプライバシー説明の追加が前提 |
| 14 | クラッシュレポート導入 | M | 要承認の拡張案 | 現行運用判断（未導入で公開可）を変える決定が必要。zero-cost 対象のみ |
| 15 | ホームウィジェット / 多言語対応 | L | 要承認の拡張案 | Phase 1c 相当。正準仕様の更新（Adopted/Rejected の追記）を先に |

### 見送り推奨（現時点で着手しない）

- リアルタイム同期 push（README が「必須にしていない」と明記。WorkManager 方式で要件を満たしている）。
- Collection / 保存先 / UserLabel の復活（正準仕様が互換殻として退役を固定）。
- 未承認の高度検索・タグ拡張、WebView、Hilt/Koin（AGENTS.md Out of Scope）。

---

## 付録: 提案の依拠箇所（実読みした主要コード）

- Android 下部バー＋AI チップ: `ui/UrlSaverRoot.kt`（`MainBottomNavBar`、`AiProviderChooserDialog`、`MainMainMenu`）
- Android グループ画面: `ui/UrlSaverRoot.kt`（`SharedTagGroupListContent` / `SharedTagGroupDetailContent` / `GroupManagePanel` / `SharedTagGroupMemberRow`）
- Android エクスポート/AI: `ui/ExportScreen.kt`（`shareChatGptArchive` / `buildArchiveShareIntent` / サイズ上限）、`data/ExportRepository.kt`（ファイル名、`buildReadmeForAi`、`toMarkdown`、redaction）
- iOS ホーム/グループ: `ios/URLSaveriOS/UI/RootView.swift`（`BottomHomeActionBar` / `AIProviderChooserSheet` / `SharedTagGroupScreen` / `ArchiveScreen`）
- iOS エクスポート/AI: `ios/URLSaveriOS/UI/ExportSheet.swift`（`AIHandoffProvider` / `ExportMode`）、`URLSaverShared/Data/ExportArchiveBuilder.swift`（ファイル名・ZIP 構成）
- 招待・深リンク: `ShareReceiverEntrypointRouter.kt`、`AndroidManifest.xml`、`URLSaverAppModel.swift`（`IncomingURLRoute`）、`web/invite-link/invite/invite.js`（`urlsaver://invite/` への橋渡し）
- バックエンド: `supabase/migrations/20260624130000_shared_tag_groups.sql`、`20261013090000_auto_group_for_shared_tag_invite_accept.sql`
- QA 現状: `docs/qa/rinbam_canonical_story_status.csv`（59 stories の status_code 集計）

※ 本書は提案のみであり、リポジトリへの変更は本ファイルの作成だけである。
