import Foundation

/// 項目C: 端末内で完結するタイトル／タグ候補（ローカル提案）。
///
/// - 外部AI APIは使わない。取得済みメタデータ（ページタイトル、description、本文、URL）だけから作る。
/// - 提案は必ずユーザーが確認・採用するまで反映しない（ここは候補の生成だけを担う）。
/// - オフラインで動作する（DBに保存済みのデータのみを使う）。
enum LocalSuggestion {
    private static let maxTagSuggestions = 3
    private static let minTagKeywordLength = 2
    private static let shortTitleMaxLength = 100
    private static let cjkScriptStart: UInt32 = 0x2E80

    struct TagSuggestion: Equatable, Sendable {
        let tagID: Int64
        let tagName: String
        let reason: TagSuggestionReason

        init(tagID: Int64, tagName: String, reason: TagSuggestionReason) {
            self.tagID = tagID
            self.tagName = tagName
            self.reason = reason
        }
    }

    enum TagSuggestionReason: Equatable, Sendable {
        /// 同じドメインのエントリに付いているタグ。
        case sameDomain
        /// タイトル/本文にタグ名と同じ語が含まれる。
        case keywordMatch
    }

    /// タイトル候補。userTitle と fetchedTitle が両方空のときだけ、
    /// 取得済み本文/概要/description から短い文を候補として返す。
    /// 候補は userTitle の検証（120字以内）を通るものだけ。
    static func titleSuggestion(
        userTitle: String?,
        fetchedTitle: String?,
        fetchedBody: String?,
        bodySummary: String?,
        description: String?
    ) -> String? {
        if nonBlank(userTitle) != nil { return nil }
        if nonBlank(fetchedTitle) != nil { return nil }
        guard let candidate = shortContentTitle(
            fetchedBody: fetchedBody,
            bodySummary: bodySummary,
            description: description
        ) else { return nil }
        guard URLRules.normalizeUserTitle(candidate) != nil else { return nil }
        return candidate
    }

    /// タグ候補。sameDomainTagIDs は同じ正規化ホストのエントリに付いている自作タグのID集合、
    /// candidateTags は採用可能な自作タグ一覧（ここから名前とIDを解決する）。
    /// すでに付いているタグ（assignedTagIDs）は除外する。
    /// 同一ドメイン由来を KEYWORD_MATCH より優先し、同じ理由内ではタグ名の昇順で安定させる。
    static func tagSuggestions(
        candidateTags: [LocalTagSummary],
        assignedTagIDs: Set<Int64>,
        sameDomainTagIDs: Set<Int64>,
        titleText: String?,
        bodyText: String?
    ) -> [TagSuggestion] {
        if candidateTags.isEmpty { return [] }
        let searchableText = buildSearchableText(titleText: titleText, bodyText: bodyText)
        let sameDomain = candidateTags
            .filter { !assignedTagIDs.contains($0.id) && sameDomainTagIDs.contains($0.id) }
            .sorted { $0.name < $1.name }
            .map { TagSuggestion(tagID: $0.id, tagName: $0.name, reason: .sameDomain) }
        let keywordMatched = candidateTags
            .filter { !assignedTagIDs.contains($0.id) && !sameDomainTagIDs.contains($0.id) }
            .filter { tag in tagMatchesText(name: tag.name, searchableText: searchableText) }
            .sorted { $0.name < $1.name }
            .map { TagSuggestion(tagID: $0.id, tagName: $0.name, reason: .keywordMatch) }
        return Array((sameDomain + keywordMatched).prefix(maxTagSuggestions))
    }

    /// タグ候補の理由を表示文言にする。採用までは文言を変えない。
    static func tagSuggestionReasonLabel(_ reason: TagSuggestionReason) -> String {
        switch reason {
        case .sameDomain:
            return "同じサイトで使っています"
        case .keywordMatch:
            return "内容と語が重なります"
        }
    }

    // MARK: - 見出し抽出（Android MetadataTitleRules.shortContentTitle と同じ契約）

    private static func shortContentTitle(
        fetchedBody: String?,
        bodySummary: String?,
        description: String?
    ) -> String? {
        let source = [fetchedBody, bodySummary, description]
            .compactMap { nonBlank($0) }
            .first
        guard let source else { return nil }
        let withoutURLs = source
            .replacingOccurrences(
                of: "https?://\\S+",
                with: " ",
                options: [.regularExpression, .caseInsensitive]
            )
            .replacingOccurrences(of: "\\s+", with: " ", options: [.regularExpression])
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let text = withoutURLs.isEmpty ? source : withoutURLs
        let sentence = firstSentence(of: text)
        guard let sentence, !sentence.isEmpty else { return nil }
        if sentence.count <= shortTitleMaxLength {
            return sentence
        }
        let prefix = String(sentence.prefix(shortTitleMaxLength - 1))
        return prefix.trimmingCharacters(in: .whitespaces) + "…"
    }

    private static func firstSentence(of text: String) -> String? {
        let boundaries: Set<Character> = ["。", "！", "!", "？", "?", "．", "\n"]
        var current = ""
        for char in text {
            current.append(char)
            if boundaries.contains(char) {
                let trimmed = current.trimmingCharacters(in: .whitespacesAndNewlines)
                if !trimmed.isEmpty { return trimmed }
                current = ""
            }
        }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    // MARK: - キーワード一致

    private static func buildSearchableText(titleText: String?, bodyText: String?) -> String {
        [titleText, bodyText]
            .compactMap { $0 }
            .joined(separator: " ")
            .lowercased()
    }

    private static func tagMatchesText(name: String, searchableText: String) -> Bool {
        guard !searchableText.isEmpty else { return false }
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
        guard trimmed.count >= minTagKeywordLength else { return false }
        if hasSpaceDelimitedScript(trimmed) {
            return hasWholeWordMatch(text: searchableText, name: trimmed)
        }
        // 日本語等の分かち書きしないテキストは語境界を判定できないため、
        // 部分文字列一致を語の重なりとみなす。提案は採用時のみ反映されるため、
        // 過大な候補は無害（ユーザーが確認して採用する）。
        return searchableText.contains(trimmed)
    }

    /// ラテン文字等、空白で語を区切るスクリプトの名前か（CJK以降を除外）。
    private static func hasSpaceDelimitedScript(_ name: String) -> Bool {
        name.unicodeScalars.allSatisfy { $0.value < cjkScriptStart }
    }

    private static func hasWholeWordMatch(text: String, name: String) -> Bool {
        var searchRange = text.startIndex..<text.endIndex
        while let found = text.range(of: name, range: searchRange) {
            let beforeIsBoundary: Bool
            if found.lowerBound == text.startIndex {
                beforeIsBoundary = true
            } else {
                let before = text.index(before: found.lowerBound)
                beforeIsBoundary = !isWordCharForBoundary(text[before])
            }
            // found.upperBound は一致末尾の次の文字位置。それがテキスト末尾なら境界。
            let afterIsBoundary: Bool
            if found.upperBound == text.endIndex {
                afterIsBoundary = true
            } else {
                afterIsBoundary = !isWordCharForBoundary(text[found.upperBound])
            }
            if beforeIsBoundary && afterIsBoundary { return true }
            searchRange = found.upperBound..<text.endIndex
        }
        return false
    }

    /// 語境界判定用の語構成文字。CJK以降の文字は空白を入れずに語が連なるため
    /// 境界として扱う（例: 「AIとDX」の「AI」は語境界一致とする）。
    private static func isWordCharForBoundary(_ char: Character) -> Bool {
        for scalar in char.unicodeScalars {
            if scalar.value >= cjkScriptStart { return false }
        }
        return char.isLetter || char.isNumber
    }

    private static func nonBlank(_ value: String?) -> String? {
        guard let trimmed = value?.trimmingCharacters(in: .whitespacesAndNewlines),
              !trimmed.isEmpty else {
            return nil
        }
        return trimmed
    }
}
