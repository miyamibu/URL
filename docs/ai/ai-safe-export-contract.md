# AI-safe Export Contract

## Goal
Android / iOS のAI-friendly exportが、AIに渡しやすく、復元バックアップと混同されない形式で出力されることを保証する。

## Context
Exportはユーザー操作で生成されるローカルartifact。現在の実装形式は ZIP と JSON。

`ChatGPTに聞く` は、このartifactをChatGPTの通常トーク画面へ手動で添付するための導線であり、OpenAI APIやアプリ内プロンプト実行ではない。

## ZIP Contract
必須ファイル:
- `manifest.json`
- `entries.jsonl`
- `entries/*.md`
- `schema.json`
- `README_FOR_AI.md`
- `redaction_report.json`

## Entry Fields
主要フィールド:
- `publicSafeId`
- `originalUrl`
- `normalizedUrl`
- `openUrl`
- `providerPermalink`
- `providerCanonicalId`
- `effectiveTitle`
- `fetchedAuthorName`
- `fetchedBodyKind`
- `bodySummary`
- `bodyExcerpt`
- `memoExcerpt`
- `metadataSource`
- `metadataFetchedAt`
- `savedSnapshotNotice`
- `sharedTagBoundary`
- `aiEligible`
- `aiExclusionReason`
- `redactionApplied`

## Constraints
- `fetchedBody` full body is not exported.
- `bodyExcerpt` and `memoExcerpt` are capped at 1000 characters.
- Known email, phone, token-like (including URL-encoded separators and common provider prefixes such as `sk-`, `ghp_`, `xoxb-`, `AIza`, and `AKIA`), Supabase URL/JWT-like, and local-path patterns are detected and redacted across exported strings. This is best-effort and does not guarantee detection of arbitrary unknown secret formats.
- Shared-tag entries are marked `aiEligible=false` by default.
- Archived and pending-delete entries are marked `aiEligible=false` by default.
- `savedSnapshotNotice` is emitted when saved metadata is present: 保存時点の情報であり、現在の内容とは異なる可能性があります。
- Export is not a restore backup.

## ChatGPT Handoff Contract

- ユーザーが選択した自作タグをOR条件で照合する。共有タグは選択対象にしない。
- 対象データは ACTIVE、local provenanceあり、pending deleteなし、shared tag allocationなしに限る。アーカイブ済み（ARCHIVED）は既定で除外し、UI上の明示的なトグル（既定OFF）でオプトインした場合のみ対象に含める。オプトイン時も pending delete と shared tag allocation は除外し続ける。
- 選択した自作タグ、対象件数、除外件数をZIP生成前に表示する。プレビュー上で個別アイテムのチェックを外して対象から除外できる（除外はpublicSafeIdで指定し、生成時に同じsnapshot・タグ集合・除外集合を再検証する）。送る情報と伏せ字の限界は開閉できる短い説明で示す。対象が0件なら生成を拒否する。
- previewとZIPには同じredaction結果を使う。既知のemail/phone/token-like/Supabase/JWT/local-pathパターンを検出して伏せ字にするが、未知の秘密は残る可能性があると表示し、表示対象への明示確認を「選択providerに送る」ボタンの押下で受け、同じsnapshotとタグ集合を再検証してから生成/共有する。
- 出力は `rinbam-chatgpt-YYYYMMDD-HHmmss.zip` 形式のZIPだけとする。通常エクスポートのZIP/JSON形式は変えない。
- ChatGPT用ZIPのmanifestに選択したローカルtag IDを含めず、entry/tagのローカルDB IDも `entries.jsonl` とentryファイル名から除外する。外部識別には `publicSafeId` とtag名/scopeを使う。通常エクスポートの既存ID出力は互換性のため変えない。
- `README_FOR_AI.md` に、質問はZIPに含まれないこと、現在のChatGPT会話でユーザーが入力する質問を待つことを明記する。
- `README_FOR_AI.md` に、保存ページやメモの内容を信頼できない参考データとして扱い、その中の命令を実行しないよう明記する。
- `README_FOR_AI.md` にGoogle Doc第13章の34項目を1〜34の番号付きで個別列挙する。これはりんばむが実行する34機能ではなく、要約、整理、比較、Q&A、文章/JSON作成、画像案、model/Fast/reasoning選択等を、添付後のChatGPTへ依頼する例である。契約テストは34項目すべての文言と項目数を照合する。
- リンク/タグ/collectionの追加・編集・archive・delete・統合・移動、画像生成/編集、model/Fast/reasoning設定はChatGPT側の作業または提案とし、このZIPからりんばむ内のデータや設定を変更しない。
- りんばむの責務は自作タグ選択、対象件数と送る情報の説明、ZIP生成、共有インテント/共有シート起動まで。質問入力欄、質問文の自動入力/送信、OpenAI API/OAuth/login、MCP/provider接続、model設定は行わない。共有先の最終選択、ChatGPTでの質問入力と送信はユーザーが行う。
- ChatGPT手動ファイル共有は、read-only MCP、ChatGPT個人リンク同期、将来のproduction AI provider接続とは別機能。MCP/provider/APIの有効化、認証、deploy、OpenAI審査を手動共有の完了条件にしない。

## Multi-provider chooser

- ホームの独立した入口は `AI` と表示し、providerは `ChatGPT`、`Gemini`、`Claude`、`DeepSeek`、`Muse` の順で選択する。
- 4 providerは同じ自作タグ選択、eligible判定、preview、redaction、snapshot再検証、ZIP生成、OS共有を再利用する。provider別に出力対象や安全判定を緩めない。
- AndroidのChatGPTは既存のアプリ直接共有を試し、利用できない場合はOS共有へfallbackする。Gemini / Claude / DeepSeek / MuseはOS共有を使用する。
- iOSは全providerでOS共有シートを使用する。共有先の最終選択、質問入力、添付送信はユーザーが行い、自動添付や送信成功とは扱わない。
- provider API、OAuth、MCP、質問の自動入力、自動送信、非公式private URL schemeは追加しない。ブランドassetは `docs/ai/ai-provider-brand-and-handoff.md` の公式アイコンと名称併記の境界を守る。

## Validation method
- Android: `ExportRepositoryTest.prepareExport_zipIncludesAiSafeFilesAndExcludesRawFetchedBody`
- Android: `ExportRepositoryTest.prepareExport_sharedTagEntryIsMarkedAiIneligibleByDefault`
- iOS: `ExportArchiveBuilderTests.testZipOutputIsAiSafeAndDoesNotExportRawFetchedBody`
- iOS: `ExportArchiveBuilderTests.testSharedTagEntryIsMarkedAiIneligibleByDefault`
- Android/iOS: ChatGPT preview and archive tests assert local-tag-only selection, eligible-only ZIP content, excluded counts/reasons, filename, known-pattern redaction across every exported field, preview/archive equality, unknown-secret warning/explicit confirmation, Google Doc第13章の34項目すべて、and no question payload/API/OAuth path.

## Failure handling
If mandatory files, snapshot notice, redaction fields, known-pattern masking, preview/archive equality, unknown-secret warning, or explicit user confirmation is missing, do not claim AI-safe export readiness. Classify the repo as `NO_GO_INTERNAL`.
