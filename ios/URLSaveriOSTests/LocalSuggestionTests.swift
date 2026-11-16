import XCTest

final class LocalSuggestionTests: XCTestCase {

    private func tag(_ id: Int64, _ name: String) -> LocalTagSummary {
        LocalTagSummary(
            id: id,
            name: name,
            activeURLCount: 1,
            createdAt: Date(timeIntervalSince1970: 0),
            updatedAt: Date(timeIntervalSince1970: 0)
        )
    }

    // MARK: - タイトル候補

    func testTitleSuggestionPresentWhenBothTitlesMissing() {
        let suggestion = LocalSuggestion.titleSuggestion(
            userTitle: nil,
            fetchedTitle: nil,
            fetchedBody: "羽田空港のラウンジが改装されました。詳しくは現地レポートへ。 https://example.com/report",
            bodySummary: nil,
            description: nil
        )
        XCTAssertEqual(suggestion, "羽田空港のラウンジが改装されました。")
    }

    func testTitleSuggestionUsesSummaryBeforeDescription() {
        let suggestion = LocalSuggestion.titleSuggestion(
            userTitle: nil,
            fetchedTitle: nil,
            fetchedBody: nil,
            bodySummary: "決算短信の要点をまとめました。数値は速報値です。",
            description: "IR資料の説明文です。"
        )
        XCTAssertEqual(suggestion, "決算短信の要点をまとめました。")
    }

    func testTitleSuggestionAbsentWhenUserTitleExists() {
        let suggestion = LocalSuggestion.titleSuggestion(
            userTitle: "手入力タイトル",
            fetchedTitle: nil,
            fetchedBody: "本文があります。二文目。",
            bodySummary: nil,
            description: nil
        )
        XCTAssertNil(suggestion)
    }

    func testTitleSuggestionAbsentWhenFetchedTitleExists() {
        let suggestion = LocalSuggestion.titleSuggestion(
            userTitle: nil,
            fetchedTitle: "取得済みタイトル",
            fetchedBody: "本文があります。二文目。",
            bodySummary: nil,
            description: nil
        )
        XCTAssertNil(suggestion)
    }

    func testTitleSuggestionAbsentWhenNoUsableText() {
        let suggestion = LocalSuggestion.titleSuggestion(
            userTitle: nil,
            fetchedTitle: nil,
            fetchedBody: nil,
            bodySummary: nil,
            description: nil
        )
        XCTAssertNil(suggestion)
    }

    // MARK: - タグ候補

    func testSameDomainTagsComeFirstAndAssignedTagsAreExcluded() {
        let suggestions = LocalSuggestion.tagSuggestions(
            candidateTags: [tag(11, "キーワードタグ"), tag(5, "ニュース"), tag(7, "レシピ")],
            assignedTagIDs: [5],
            sameDomainTagIDs: [7, 5],
            titleText: "今日のキーワードタグに関するニュースです",
            bodyText: nil
        )
        XCTAssertEqual(suggestions.map(\.tagID), [7, 11])
        XCTAssertEqual(suggestions.first?.reason, .sameDomain)
        XCTAssertEqual(suggestions.last?.reason, .keywordMatch)
    }

    func testKeywordMatchRequiresWholeWordOverlapForLatinNames() {
        let suggestions = LocalSuggestion.tagSuggestions(
            candidateTags: [tag(1, "travel"), tag(2, "trav")],
            assignedTagIDs: [],
            sameDomainTagIDs: [],
            titleText: "Travel plans for the summer festival",
            bodyText: nil
        )
        XCTAssertEqual(suggestions.map(\.tagID), [1])
    }

    func testJapaneseNamesMatchByContainment() {
        let suggestions = LocalSuggestion.tagSuggestions(
            candidateTags: [tag(1, "旅行計画"), tag(2, "夏休み")],
            assignedTagIDs: [],
            sameDomainTagIDs: [],
            titleText: "夏休みの旅行計画を立てるコツを紹介します",
            bodyText: nil
        )
        // 日本語は語境界を判定できないため部分一致。同一理由内はタグ名昇順（夏休み < 旅行計画）
        XCTAssertEqual(suggestions.map(\.tagID), [2, 1])
    }

    func testShortNamesBelowMinimumLengthAreIgnored() {
        let suggestions = LocalSuggestion.tagSuggestions(
            candidateTags: [tag(1, "旅"), tag(2, "A")],
            assignedTagIDs: [],
            sameDomainTagIDs: [],
            titleText: "旅行のヒント",
            bodyText: nil
        )
        XCTAssertTrue(suggestions.isEmpty)
    }

    func testNoMatchReturnsEmpty() {
        let suggestions = LocalSuggestion.tagSuggestions(
            candidateTags: [tag(3, "料理")],
            assignedTagIDs: [],
            sameDomainTagIDs: [],
            titleText: "まったく関係ない話題",
            bodyText: nil
        )
        XCTAssertTrue(suggestions.isEmpty)
    }

    func testEmptyCandidatesReturnsEmpty() {
        let suggestions = LocalSuggestion.tagSuggestions(
            candidateTags: [],
            assignedTagIDs: [1],
            sameDomainTagIDs: [2],
            titleText: "何かの本文",
            bodyText: "本文"
        )
        XCTAssertTrue(suggestions.isEmpty)
    }

    func testCappedAtThreeWithStableOrdering() {
        let suggestions = LocalSuggestion.tagSuggestions(
            candidateTags: [
                tag(1, "カード"), tag(2, "エース"), tag(3, "ジャック"),
                tag(4, "クイーン"), tag(5, "キング"), tag(6, "ジョーカー"),
            ],
            assignedTagIDs: [],
            sameDomainTagIDs: [2, 3, 6],
            titleText: nil,
            bodyText: nil
        )
        XCTAssertEqual(suggestions.map(\.tagName), ["エース", "ジャック", "ジョーカー"])
        XCTAssertEqual(suggestions.count, 3)
    }

    func testSameDomainAndKeywordCombinedOrder() {
        let suggestions = LocalSuggestion.tagSuggestions(
            candidateTags: [tag(1, "美味しい"), tag(2, "お店"), tag(3, "カフェ")],
            assignedTagIDs: [],
            sameDomainTagIDs: [3, 2],
            titleText: "美味しいランチのお店を見つけた",
            bodyText: nil
        )
        XCTAssertEqual(suggestions.map(\.tagID), [2, 3, 1])
    }

    func testReasonLabelsAreStable() {
        XCTAssertEqual(
            LocalSuggestion.tagSuggestionReasonLabel(.sameDomain),
            "同じサイトで使っています"
        )
        XCTAssertEqual(
            LocalSuggestion.tagSuggestionReasonLabel(.keywordMatch),
            "内容と語が重なります"
        )
    }
}
