# Mobile UI Regression Contract

## Goal
Android/iPhone のホーム、カード一覧、タグ管理、詳細タグ欄を、過去に戻したはずの表示へ巻き戻さない。

## Context
2026-06-30 の復元作業で、保存修正計画後に以下の戻りが混ざった。

- ホーム上部に不要な Info 系アイコンが復活した。
- 一覧カードへ自作タグの割当が渡らず、サービス名/保存時刻表示へ戻った。
- 自作タグ行と共有タグ上の `+` 導線が消えた。
- タグ管理に `リンク` / `JSON` / 文字付き `削除` が出た。
- 詳細画面のローカルタグ見出しが `自作タグ` ではなく `タグ` に戻った。
- Android 実機DBが schema 19 のまま、復元コードが古い schema へ戻り、起動時に migration missing で落ちた。

## Canonical Route
この領域を触る変更は、次の一本道を通す。

1. `AGENTS.md` を読む。
2. この文書の「Rinbam Single Route」を読む。
3. この契約を読む。
4. 変更前に `python3 scripts/verify_mobile_ui_contract.py` を実行し、既存の崩れを先に把握する。
5. Android/iOS の片側だけを直す場合も、対応する反対側の契約を壊していないか確認する。
6. Room/SQLite schema を触る、または過去コミットへ復元する場合は、実機DBの `user_version` と migration 経路を確認する。
7. 変更後に `python3 scripts/verify_mobile_ui_contract.py`、Android build/test/lint、iOS build/test のうち影響範囲に最も近いものを実行する。
8. 実機確認は、Android adb 証跡、iPhone install/launch、iPhone Appium/WDA UI 証跡を混ぜずに報告する。

## UI Contract

### Home / Main
- Android の canonical app id は `jp.miyamibu.urlalbum`。
- iOS の canonical bundle id は `com.mibu.codebridge.ios`。
- ホーム上部に不要な Info/データ取り扱いアイコンを復活させない。
- ホーム上部にハンバーガーメニューを置き、メニュー内からプロフィール/共有タグクラウド画面を開けるようにする。
- 選択、プロフィール、使い方はホーム上部のハンバーガーメニューに維持する。「データの取り扱い」と画像表示切替はメニューに表示しない。
- ホームでは共有タグ行の直下に、1行のコントロール列を置く。左から「表示方法（セグメント）」「並び替え（ピル＋メニュー）」「表示／非表示（ピルトグル）」の順に配置する。左右マージンは16dp/pt、列の上下マージンは各8、見た目高さは34、ボタン間ギャップは8とする。セグメントは薄グレーのトラックに白い浮きピルで現在の一覧／2列選択を示し、ピルはカプセル型で薄枠＋控えめな色を基本とする。並び替えピルはデフォルト（新しい順／追加日）のとき通常色、非デフォルト適用中はアクセント色で示す。表示／非表示ピルはON時（非表示を含む／情報を表示する状態）だけ淡いブランド色の面＋濃いアクセント色とし、OFF時は透明＋薄枠で控えめにする。表示／非表示アイコンはeye ⇔ eye.slashを切り替え、ラベルは「表示」／「非表示」とする。並び替え内で項目と順序を選べる。表示方法は一覧／正方形サムネイルの2列を直接切り替えるセグメントとし、並び替えピルの右側に下矢印を付ける。一覧の目は画像の表示を切り替える。2列の目は、閉じるとサムネイルのみ、開くと画像の下にタイトル等を表示し、どちらも画像と2列配置を維持する。ホームの表示方法と2列の情報表示は保存し、アーカイブ・詳細の既存設定は維持する。未設定時は画像／情報表示ありで、保存済みの選択は維持する。2列でもタップ詳細・長押し選択・左右スワイプとUndo・画像欠損時の項目表示・読上げタイトルを維持する。タップ領域は見た目34でもAndroid 48dp / iOS 44ptを透明領域で拡張し、列の総高さ（≒50）を現行と揃えてカード位置をずらさない。
- 検索は再発見性のため上部に直接表示し、ハンバーガーメニューとは分ける。
- タグ詳細/共有タグ詳細の上段にも Info/ビックリマーク系の説明アイコンを復活させない。
- 使い方は book/bookmark 系の既存導線を使う。
- 下部バーは `グループ` / `エクスポート` / 中央 `+` / `タグ` / `アーカイブ` を維持する。
- `AI` は下部5アクションへ追加せず、ホーム右下の `タグ` / `アーカイブ` より上に独立した導線として置く。押下後は `ChatGPT` / `Gemini` / `Claude` / `DeepSeek` / `Muse` の順で選択する。

### Local Tags On Cards
- 次の見出し・チップ表示は、通常の一覧と2列の情報表示ONに適用する。2列の情報表示OFFでは画像だけを表示し、自作タグ・タイトルは読み上げラベルに保持する。
- 一覧カードは自作タグ割当をカードへ渡す。
- 自作タグが1件以上あるカードは、自作タグチップを表示する。
- 自作タグがある時は、サービス名、ショート種別、保存時刻をカード見出しとして出さない。
- 自作タグがないカードはサービス名/ショート種別のみへフォールバックし、保存時刻と右側のメタデータ状態ドットは表示しない。

### Tag Rows
- ホーム上段のサービスフィルタと自作タグは、iPhone と同じ 1 本の横スクロール行に並べる。
- 自作タグの `+` 作成導線も同じ上段行の先頭に置き、`+` のみを表示する。
- 共有タグ行は自作タグ/サービスフィルタ行とは別に維持する。
- 共有タグ行と `+` 導線は、クラウド未設定・未サインイン・0件の状態でもホームに表示する。
- 共有タグ見出しの上、または共有タグ行の先頭に `+` 導線を維持する。
- タグチップは文字幅に応じた可変幅表示を基本にする。
- iPhone の上段行は、自作タグと既定サービスフィルター（YouTube / X / Instagram / TikTok / Web）を長押しドラッグで並べ替えでき、並び順を保持する。
- iPhone の上段行のドラッグ操作は追加/コピーではなく移動として扱い、コピーを示す `+` バッジを表示しない。

### Tag Management
- 自作タグ管理に `リンク` / `JSON` の共有導線を戻さない。
- 自作タグ管理一覧には共有導線を追加しない。
- 自作タグ詳細には、ユーザー向けの技術語を使わない `自作タグを共有` の導線を1つだけ置いてよい。
- `自作タグを共有` は共有前にタグ名、対象URL件数、含まれない情報を確認し、OS標準の共有先選択を開く。
- 新規共有データはタグ名とURLだけを出力し、タイトル、メモ、共有タグ情報、取得本文を含めない。旧データのタイトル/メモは受信互換としてのみ扱う。
- このタグ詳細からの共有は、ホームから開く `AI` とは別機能。AI向けZIPには AI-safe Export Contract を適用する。
- `リンク` / `JSON` / `payload` はユーザー向けラベルとして表示しない。
- 削除操作はアイコン中心にし、管理リストへ大きな文字付き `削除` ラベルを復活させない。
- 自作タグ名の編集導線を壊さない。ダブルタップ/編集操作の既存導線がある場合は維持する。
- 自作タグ・共有タグのダブルタップから名前と色の編集画面を開く。共有タグの名前変更は既存の役割権限に従い、閲覧専用の権限を広げない。並び替えの長押しドラッグと、アクセシビリティの編集操作を維持する。

### ChatGPT Personal Link Sync
- 外部接続の操作ゲートが開いている場合だけ、プロフィールに `ChatGPTに保存リンクを同期` の状態カードを置く。ホームや下部バーへ新しい導線を追加しない。
- 外部接続の確認が完了していないビルドでは、ChatGPT連携の行・カードを非表示にし、同期操作も無効のまま維持する。プロフィールに利用不可・外部接続確認待ちの説明文は表示しない。
- 同期対象は、端末で保存した ACTIVE のURLのうち、共有参照がなく、削除待ちでないものだけとする。
- 取得本文、raw prompt、token、secret、local path を同期データ、Receipt、永続ログへ含めない。本文取得の設定UIを追加しない。
- 同期を有効にする前と手動同期前に、対象件数と除外件数を示して確認を取る。

### Profile / Display Color
- 利用状況は見出し左に装飾アイコンを置かず、色付きの縁を外し、保存リンク・共有タグ・グループの実件数を維持する。
- 利用状況は初期状態を閉じ、見出し右の矢印で保存リンク/共有タグ/グループ/現在のプランの4行を展開・折り畳みする。現在のプランは表示専用とし右の矢印/操作を置かない。既存プラン・優待の操作は独立した項目で維持する。
- 写真追加/変更のラベルはプロフィールのアバター直下に置く。名前編集と写真draftの保存/取消を保持する。
- 表示設定、アカウント・共有、サポートは白系パネルと設定行へ整理する。本人情報の保存と表示カラーの即時反映を分ける。承認済みの実画面寄せ案②に合わせ、現在の角丸カード・大きい文字・既存パレットを維持し、薄い中立色の区切りと余白整理で各行を整える。プラン・優待は同じプロフィールカード内で展開する。
- システム/ライト/ダークの画面モード選択を廃止し、既存のベージュ（保存値current）/さくら/ラベンダー/ミントをカラー設定として一本化する。
- 選択したカラーはホームと各画面の背景へ反映し、旧画面モード保存値・OSのダーク設定で上書きしない。既存カラー保存値を維持する。
- 表示設定に「この端末にだけ反映」の説明を置かない。
- サインイン、通知、プラン、優待、問い合わせ、保留招待、削除条件と端末内消去待ちの機能・状態を保持する。
- アカウントではGoogle・Apple・ChatGPTの認証導線を縦に整理し、メールとパスワードは展開してログイン・登録を選べるようにする。ChatGPTが未設定・未提供なら「準備中」で無効にし、他providerを代用しない。
- 「メールでログイン・登録」の入口は、開く前から用途が分かる名称とし、既存の登録・確認メール・ログイン・再送・回復操作を維持する。
- 「ログイン方法を追加」は黒い外枠や長い説明文を置かず、再タップで閉じる。アカウント管理を「ログイン方法を追加」の展開内へまとめ、閉じたときは管理行も隠す。プロバイダーの名前と右端の状態を分けて「準備中」「連携済み」を揃える。
- ログイン済みの同じアカウントへGoogle・Appleのログイン方法を追加できる導線を設ける。別アカウントの応答、途中のアカウント切替、キャンセル・失敗で元のログイン状態や保存データを消さない。
- 年払いの購入ボタン名は1行を維持できる幅で表示する。Standard・Proの利用者にはアップグレード案内を隠し、契約管理・復元・優待の既存機能を維持する。
- 無料プラン向けの4コースはStandard／Proの2列、月額／年払いの2行でコンパクトに表示する。Standardは淡い中性色、Proは淡い青を使い、「有料コース」直下の説明文と内側の黒い囲みは置かない。通常と大きめの文字で年払いの全文を確認し、購入対象・プラン条件・処理中の無効化を維持する。

### Shared Intake / Groups
- 他アプリからの共有保存で、自作タグと共有タグを別セクションで選択できる。共有タグへのURL追加はowner/editorの役割に従う。URL保存と未完了タグ追加を分けて保持し、再試行で完了済みを繰り返さない。
- タグ招待の受理時に共有グループを自動作成・関連付けする。未受理の相手をメンバーにしない。同じ招待の再処理でグループを増やさない。
- グループ参加者はviewerを含め、本人が所有する共有タグを追加できる。タグ追加とグループ管理の可否は分け、名前変更・削除・メンバー管理の権限は広げない。

### ChatGPT Manual Handoff

- 正式な入口はホーム右下の `タグ` / `アーカイブ` より上に置く独立した `AI`。エクスポート画面内のモード切替と下部バーの6個目は追加しない。`ChatGPT` / `Gemini` / `Claude` / `DeepSeek` / `Muse` をこの順で選べる。
- provider一覧は各行の左先頭に公式アイコンを置き、名称と行全体のタップ領域を維持する。画像生成でブランドアイコンを代用しない。
- ユーザーは自作タグを1件以上選び、複数選択時はいずれかのタグに該当するURLを対象とする。共有タグは選択肢に出さない。
- 専用ページは自作タグ選択、対象件数、除外件数、選択したproviderへの送信を中心にし、全URL一覧や長い説明、別のZIP作成ボタン、確認チェックを常設しない。既知のemail/phone/token-like/Supabase/JWT/local-pathパターンは生成時に伏せ字にする。
- ChatGPT用ZIPに含めるのは、端末で保存した ACTIVE のURLのうち、削除待ちでなく、共有参照を持たないものだけ。対象が0件ならZIPを生成しない。
- `ChatGPTに送る` の押下を、画面に表示した対象件数に対する明示確認として扱う。押下後も直前のsnapshotを再検証し、選択や対象が変わった場合は共有せず再確認する。
- Google Doc第13章の34項目は、添付後にChatGPTへ依頼できる活用例であり、りんばむ内の34機能ではない。ChatGPT用ZIPのREADMEには1〜34を個別列挙し、契約テストで全項目を照合する。りんばむの責務は自作タグ選択、対象/出力内容確認、ZIP生成、OS共有までとする。
- りんばむに質問入力欄を作らない。質問文の自動入力やChatGPT内の最終送信、OpenAI API/OAuth/login、MCP/provider接続も行わない。ChatGPT個人リンク同期/read-only MCPとは別機能として扱う。
- Androidの `ChatGPTに送る` はChatGPTアプリへの直接共有を試し、利用できない場合はOS標準の共有先選択へフォールバックする。
- iPhoneの `ChatGPTに送る` はOS標準の共有シートを開く。共有先の選択、ChatGPTでの質問入力、送信はユーザーが行う。
- 通常のZIP/JSONエクスポートの範囲、保存先選択、共有導線は維持する。

### AI Transparency
- AI Preview / Receipt / Draft / Diff は Debug かつ明示flag有効時だけプロフィールから開ける。
- Releaseでは入口を表示せず、外部AI providerへ接続しない。
- Debug画面は端末内Mockであることを明示し、Receiptにはmetadataとサイズ区分だけを残す。
- Diff適用はbefore/afterを表示して確認を取り、適用直前の状態・適格性・文字数・before一致を再検証する。再検証に失敗した場合は1件も更新しない。

### Detail Tag Sections
- 詳細内容（投稿内容・本文）と `開く` の間に、左 `共有タグ`・右 `自作タグ` の2列を置く。通常の文字サイズでは横並びを維持し、見出し・編集ボタン・割当タグを読みやすくする。
- 詳細画面のローカルタグ見出しは `自作タグ`。
- 詳細画面の共有タグ見出しは `共有タグ`。
- 両方の見出し右側に編集ボタンを置く。見出しの下に編集ボタンを縦積みしない。
- Android の詳細タグ見出し `自作タグ` / `共有タグ` は、文字サイズを調整して 1 行で表示する。

### Media Viewer
- メディア表示シートのタイトルは 1 行で表示し、入りきらない文字は横スクロールで確認できるようにする。
- メディア本体の下に、保存ファイル名、`image` / `video` / MIME type / provider id などの英語由来の内部文字列を表示しない。
- Android の複数メディア点インジケータは、写真/動画ページごとの高さに追従させず、同じカルーセル内で見える位置に縦固定する。
- Android のメディア枠は、写真から動画へ横スワイプした瞬間に点インジケータや外側レイアウトが再配置されないよう、カルーセル内で安定した枠を使う。

## Data / Schema Contract
- Android の実機データはユーザーデータとして扱う。`pm clear`、uninstall、destructive migration で消さない。
- 過去状態へコードを戻す場合でも、実機DBの schema が進んでいたら、保存済みデータを残す forward migration を先に用意する。
- schema 差分を吸収する必要がある場合は、追加列を落とすだけで済むかを確認し、URL/タグ本体を削除しない。
- 退役する Collection / 保存先 / Android UserLabel の既存テーブル、列、過去migrationはDB互換殻として保持する。
- Collection / UserLabel の作成、改名、並べ替え、削除、割当、保存先選択、ローカルタグ連携をactive UI/業務経路へ戻さない。
- 退役コードは `.repo-trash/20260713/collections-userlabels/` に元パスと復元手順を記録し、DBの既存行は書き換えたり削除したりしない。

## Verification
必須の静的ガード:

```bash
python3 scripts/verify_mobile_ui_contract.py
```

Android 変更時:

```bash
./gradlew assembleDebug
./gradlew testDebugUnitTest
./gradlew lintDebug
```

iOS 変更時:

```bash
xcodebuild -workspace ios/URLSaveriOS.xcworkspace -scheme URLSaveriOS -destination 'platform=iOS Simulator,name=iPhone 17,OS=26.5' build
```

実機確認をした場合は、端末、package/bundle id、インストール時刻、前面Activity/画面証跡、未検証事項を分けて報告する。

## Failure Handling
- 静的ガードが落ちたら、先に契約違反を直す。
- ユーザーの新しい明示指示がこの契約と衝突する場合は、コードを変える前にこの契約も同じ差分で更新する。
- 古いコミットへ戻す作業では、`git checkout --` / broad restore で進めず、対象ファイルと戻す理由を明示し、DB/schema差分を確認する。

## Rinbam Single Route

Use before changing りんばむ Android/iOS mobile UI, tag/card/detail screens, device verification, or any rollback/restoration work that could reintroduce old UI regressions.

### Goal
Keep Android/iPhone changes on one consistent route so old UI and schema regressions do not return.

### Context
This repo has Android Compose and iOS SwiftUI implementations for the same URL-saving product. Recent regressions came from restoring code without a single UI contract, wiring only one layer of tag behavior, and mixing build/install proof with real UI proof.

### Constraints
- User-facing explanations and reports must be in Japanese.
- Do not delete app data, reset databases, uninstall real-device apps, or use destructive migrations without explicit approval.
- Do not use broad git restore/checkout to "fix" UI drift. Read the current files and patch only the intended hunks.
- Do not treat iPhone `devicectl` install/launch as physical UI proof.
- Keep artifacts and implementation/source changes separate in reports and commit decisions.

### Canonical Sources
Read these before editing affected files:

1. `AGENTS.md`
2. `DESIGN.md` for UI/UX changes
3. `docs/mobile-ui-regression-contract.md`
4. Current Android/iOS source files for the exact surfaces being changed

### Required Baseline Check
Run this before and after touching the affected mobile UI/tag/card/detail route:

```bash
python3 scripts/verify_mobile_ui_contract.py
```

If it fails before editing, report that the baseline is already dirty and fix the contract violation first unless the user explicitly asked for read-only investigation.

### Work Route
1. Classify the change lane: UI display, tag/card wiring, data/schema, device proof, backend/media, or docs only.
2. Read both platform surfaces when the user-visible behavior exists on both Android and iPhone.
3. For card/tag changes, preserve the path from repository/model assignment -> screen map -> card props -> card rendering.
4. For restored older code, check Android Room `version`, available migrations, and any connected real-device `PRAGMA user_version` before installing.
5. Patch the smallest coherent set of files.
6. Run `python3 scripts/verify_mobile_ui_contract.py`.
7. Run the closest build/test/lint checks for the changed platforms.
8. If installing on devices, use canonical IDs only and keep proof categories separate:
   - Android real-device foreground/screenshot proof
   - iPhone install/launch proof
   - iPhone Appium/WDA UI operation proof

### Must Preserve
- Home should not regain the removed Info/privacy top-bar icon.
- Home must keep local tag chips and the local `+` in the same top horizontal row as service filters, while keeping the shared-tag `+` route separate.
- Entry cards must receive local tag names and show them instead of service/time when present.
- Detail local-tag heading must be `自作タグ`; shared-tag heading must be `共有タグ`.
- Local tag management must not show `リンク` / `JSON` share controls or the old large text `削除` label.
- Real-device DB data must not be cleared to bypass Room migration issues.

### Done When
- Contract check passes.
- Relevant Android/iOS build/test/lint checks have been run or clearly marked not run.
- Device verification, if requested, reports the exact package/bundle, device, backend, artifact paths, and any `NOT VERIFIED` boundary.
- Final report names the changed files and explains any remaining risk.

### Failure Handling
- If old UI returns, stop adding features and restore the contract first.
- If code and contract disagree, update the contract only when the user's current instruction explicitly changes the desired behavior.
- If schema drift is found, add a preserving forward migration or stop and report why it cannot be made safe.
