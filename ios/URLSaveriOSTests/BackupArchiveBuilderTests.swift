import Foundation
import XCTest
import Compression
import zlib
@testable import URLSaveriOS

/// 項目A: iOSバックアップZIP/backup.json コーデックのテスト。
/// Android BackupRepositoryTest.kt と同じ形式契約（format/version/entry名/上限）を検証する。
final class BackupArchiveBuilderTests: XCTestCase {

    // MARK: - ラウンドトリップ（メモ・本文全文・タグ・ARCHIVED状態の保全）

    func testRoundTripPreservesMemoBodyTagsAndArchivedState() throws {
        let tagA = makeLocalTag(id: 1, name: "仕事")
        let tagB = makeLocalTag(id: 2, name: "あとで読む")
        let entry = makeRecord(
            id: 10,
            host: "roundtrip.example",
            memo: "めも全文そのまま",
            userTitle: "ユーザータイトル",
            fetchedTitle: "フェッチ済みタイトル",
            fetchedBody: "本文全文",
            fetchedAuthorName: "著者名",
            bodySummary: "要約",
            recordState: .archived,
            serviceType: .youtube
        )
        let document = BackupArchiveBuilder.encodeDocument(
            entries: [entry],
            localTags: [tagA, tagB],
            localTagAssignments: [10: [1, 2]],
            appVersion: "test",
            now: Date(timeIntervalSince1970: 1_700_000_000)
        )

        XCTAssertEqual(document.manifest.format, "rinbam-backup")
        XCTAssertEqual(document.manifest.version, 1)
        XCTAssertEqual(document.manifest.tagCount, 2)
        XCTAssertEqual(document.entries.count, 1)
        XCTAssertEqual(document.tags.sorted(), ["あとで読む", "仕事"])
        let encoded = document.entries[0]
        XCTAssertEqual(encoded.memo, "めも全文そのまま")
        XCTAssertEqual(encoded.userTitle, "ユーザータイトル")
        XCTAssertEqual(encoded.fetchedBody, "本文全文")
        XCTAssertEqual(encoded.fetchedAuthorName, "著者名")
        XCTAssertEqual(encoded.bodySummary, "要約")
        XCTAssertEqual(encoded.recordState, "ARCHIVED")
        XCTAssertEqual(encoded.serviceType, "YOUTUBE")
        XCTAssertEqual(encoded.tagNames, ["あとで読む", "仕事"])

        let data = try JSONEncoder().encode(document)
        let restored = try BackupArchiveBuilder.decodeDocument(data)
        XCTAssertEqual(restored, document)
    }

    func testLocalProvenanceFilterExcludesSharedOnlyEntries() throws {
        let sharedOnly = makeRecord(id: 1, host: "shared.example", localProvenanceCount: 0)
        let personal = makeRecord(id: 2, host: "personal.example", localProvenanceCount: 1)
        let document = BackupArchiveBuilder.encodeDocument(
            entries: [sharedOnly, personal],
            localTags: [],
            localTagAssignments: [:],
            appVersion: "test",
            now: Date()
        )
        XCTAssertEqual(document.entries.map(\.normalizedUrl), ["https://personal.example/"])
    }

    // MARK: - ZIP 書き込み → 読み込み

    func testPrepareBackupArchiveCreatesValidSingleEntryZip() throws {
        let outputDirectory = try makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: outputDirectory) }

        let entry = makeRecord(id: 1, host: "zip-roundtrip.example", memo: "ZIP往復")
        let document = BackupArchiveBuilder.encodeDocument(
            entries: [entry],
            localTags: [makeLocalTag(id: 1, name: "タグ")],
            localTagAssignments: [1: [1]],
            appVersion: "test",
            now: Date(timeIntervalSince1970: 1_700_000_000)
        )
        let archive = try BackupArchiveBuilder.prepareBackupArchive(
            document: document,
            now: Date(timeIntervalSince1970: 1_700_000_000),
            appVersion: "test",
            outputDirectory: outputDirectory
        )

        XCTAssertTrue(archive.fileName.hasPrefix("rinbam-backup-"))
        XCTAssertTrue(archive.fileName.hasSuffix(".zip"))
        XCTAssertEqual(archive.mimeType, "application/zip")
        XCTAssertGreaterThan(archive.byteCount, 0)

        let zipBytes = try Data(contentsOf: archive.fileURL)
        let parsedEntries = try BackupZipReader.entries(in: zipBytes)
        XCTAssertEqual(parsedEntries.map(\.path), ["backup.json"])

        let reparsed = try BackupArchiveBuilder.parseBackupArchive(data: zipBytes)
        XCTAssertEqual(reparsed.entries.count, 1)
        XCTAssertEqual(reparsed.entries[0].memo, "ZIP往復")
        XCTAssertEqual(reparsed.tags, ["タグ"])
    }

    func testArchiveFileNameMatchesAndroidFormat() {
        let knownDate = Date(timeIntervalSince1970: 1_700_000_000) // 2023-11-14 (UTC)
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "Asia/Tokyo")
        formatter.dateFormat = "yyyyMMdd-HHmmss"
        let expected = "rinbam-backup-\(formatter.string(from: knownDate)).zip"
        XCTAssertEqual(RinbamBackup.archiveFileName(now: knownDate), expected)
    }

    // MARK: - DEFLATE（Android書き出しZIP）読み取り

    func testParsesDeflatedEntryProducedByAndroidStyleZip() throws {
        // 圧縮効率のため反復データを使う（実際のAndroid ZipOutputStreamはDEFLATEで書く）。
        let payload = try JSONEncoder().encode(makeDocument(entryCount: 1, memo: "Android書き出し分"))
        let deflated = try deflateForTest(payload)
        XCTAssertLessThan(deflated.count, payload.count, "テストデータは圧縮されていなければならない")

        let zipBytes = try makeZip(entryName: "backup.json", method: 8, compressed: deflated, uncompressedSize: payload.count)
        let parsed = try BackupArchiveBuilder.parseBackupArchive(data: zipBytes)
        XCTAssertEqual(parsed.entries.count, 1)
        XCTAssertEqual(parsed.entries[0].memo, "Android書き出し分")
    }

    func testRejectsInvalidZipBytes() throws {
        XCTAssertThrowsError(try BackupArchiveBuilder.parseBackupArchive(data: Data([0x00, 0x01, 0x02, 0x03]))) { error in
            guard case RinbamBackupError.invalidFormat = error else {
                return XCTFail("invalidFormat であるべき: \(error)")
            }
        }
    }

    func testRejectsArchiveWithoutBackupJsonEntry() throws {
        let otherBytes = try JSONEncoder().encode(makeDocument(entryCount: 1, memo: "x"))
        let zipBytes = try makeZip(entryName: "other.json", method: 0, compressed: otherBytes, uncompressedSize: otherBytes.count)
        XCTAssertThrowsError(try BackupArchiveBuilder.parseBackupArchive(data: zipBytes)) { error in
            guard case RinbamBackupError.invalidFormat = error else {
                return XCTFail("invalidFormat であるべき: \(error)")
            }
        }
    }

    // MARK: - JSON 検証

    func testDecodeRejectsWrongFormatField() throws {
        var document = makeDocument(entryCount: 1, memo: "x")
        document.manifest.format = "other-format"
        XCTAssertThrowsError(try BackupArchiveBuilder.decodeDocument(try JSONEncoder().encode(document))) { error in
            XCTAssertEqual(error as? RinbamBackupError, .invalidFormat)
        }
    }

    func testDecodeRejectsUnsupportedVersion() throws {
        var document = makeDocument(entryCount: 1, memo: "x")
        document.manifest.version = 2
        XCTAssertThrowsError(try BackupArchiveBuilder.decodeDocument(try JSONEncoder().encode(document))) { error in
            XCTAssertEqual(error as? RinbamBackupError, .unsupportedVersion)
        }
    }

    func testDecodeRejectsEntryCountMismatch() throws {
        var document = makeDocument(entryCount: 1, memo: "x")
        document.manifest.entryCount = 2
        XCTAssertThrowsError(try BackupArchiveBuilder.decodeDocument(try JSONEncoder().encode(document))) { error in
            XCTAssertEqual(error as? RinbamBackupError, .invalidFormat)
        }
    }

    // MARK: - 列挙子互換

    func testDecodeEnumValueAcceptsCanonicalUppercaseAndLowercaseTwins() {
        XCTAssertEqual(BackupArchiveBuilder.decodeEnumValue(ServiceType.self, "YOUTUBE"), .youtube)
        XCTAssertEqual(BackupArchiveBuilder.decodeEnumValue(ServiceType.self, "youtube"), .youtube)
        XCTAssertEqual(
            BackupArchiveBuilder.decodeEnumValue(ContentContext.self, "SHORT_URL"),
            .shortURL
        )
        XCTAssertEqual(
            BackupArchiveBuilder.decodeEnumValue(ContentContext.self, "shorturl"),
            .shortURL
        )
        XCTAssertEqual(BackupArchiveBuilder.decodeEnumValue(MetadataError.self, "HTTP_404"), .http404)
        XCTAssertEqual(BackupArchiveBuilder.decodeEnumValue(MetadataError.self, "http404"), .http404)
        XCTAssertNil(BackupArchiveBuilder.decodeEnumValue(ServiceType.self, "UNKNOWN"))
    }

    func testCanonicalEnumNameUsesAndroidUppercaseForm() {
        XCTAssertEqual(BackupArchiveBuilder.canonicalEnumName("youtube"), "YOUTUBE")
        XCTAssertEqual(BackupArchiveBuilder.canonicalEnumName("shortURL"), "SHORTURL")
        XCTAssertEqual(BackupArchiveBuilder.canonicalEnumName("http404"), "HTTP404")
    }

    // MARK: - 定数契約（Androidと同一）

    func testBackupConstantsMatchAndroidContract() {
        XCTAssertEqual(RinbamBackup.format, "rinbam-backup")
        XCTAssertEqual(RinbamBackup.version, 1)
        XCTAssertEqual(RinbamBackup.entryName, "backup.json")
        XCTAssertEqual(RinbamBackup.fileNamePrefix, "rinbam-backup-")
        XCTAssertEqual(RinbamBackup.fileExtension, "zip")
        XCTAssertEqual(RinbamBackup.mimeType, "application/zip")
        XCTAssertEqual(RinbamBackup.maxEntryCount, 100_000)
        XCTAssertEqual(RinbamBackup.maxArchiveBytes, 256 * 1024 * 1024)
        XCTAssertEqual(RinbamBackup.maxDecompressedBytes, 512 * 1024 * 1024)
        XCTAssertEqual(
            RinbamBackup.personalDataWarning,
            "バックアップには、保存したURL・タイトル・メモ・タグなどの個人データがすべて含まれます。大切に保管し、共有の範囲には十分注意してください。"
        )
    }

    // MARK: - エラーメッセージ

    func testErrorMessageConstants() {
        XCTAssertEqual(
            RinbamBackupError.invalidFormat.userMessage,
            "バックアップファイルを読み込めませんでした。このファイルはりんばむのバックアップ形式ではありません。"
        )
        XCTAssertEqual(
            RinbamBackupError.unsupportedVersion.userMessage,
            "このバックアップファイルの形式バージョンは対応していません。アプリを最新版に更新してからもう一度お試しください。"
        )
        XCTAssertEqual(RinbamBackupError.tooLarge.userMessage, "バックアップファイルが大きすぎて読み込めませんでした。")
    }

    // MARK: - タイムスタンプ変換

    func testMillisecondDateConversionsRoundTrip() {
        let date = Date(timeIntervalSince1970: 1_700_000_123.456)
        let millis = BackupArchiveBuilder.milliseconds(of: date)
        XCTAssertEqual(millis, 1_700_000_123_456)
        let restored = BackupArchiveBuilder.date(fromMilliseconds: millis)
        XCTAssertEqual(restored.timeIntervalSince1970, 1_700_000_123.456, accuracy: 0.001)
    }

    // MARK: - RawDeflate 直接テスト

    func testRawDeflateInflatesBzipStyleDeflateStream() throws {
        let payload = Data(String(repeating: "りんばむテスト", count: 200).utf8)
        let deflated = try deflateForTest(payload)
        let inflated = try XCTUnwrap(RawDeflate.inflate(deflated, maximumSize: 1024 * 1024))
        XCTAssertEqual(inflated, payload)
    }

    func testRawDeflateRejectsGarbage() {
        XCTAssertNil(RawDeflate.inflate(Data([0xff, 0xff, 0xff, 0xff]), maximumSize: 1024))
    }

    // MARK: - Helpers

    private func makeTempDirectory() throws -> URL {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("rinbam-ios-backup-codec-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    private func makeRecord(
        id: Int64,
        host: String,
        memo: String = "",
        userTitle: String? = nil,
        fetchedTitle: String? = nil,
        fetchedBody: String? = nil,
        fetchedAuthorName: String? = nil,
        bodySummary: String? = nil,
        recordState: RecordState = .active,
        serviceType: ServiceType = .web,
        localProvenanceCount: Int = 1
    ) -> URLRecord {
        URLRecord(
            id: id,
            originalURL: "https://\(host)/",
            normalizedURL: "https://\(host)/",
            displayURL: "\(host)/",
            openURL: "https://\(host)/",
            normalizedHost: host,
            rawSourceHost: host,
            collectionID: 1,
            serviceType: serviceType,
            contentContext: .standard,
            userTitle: userTitle,
            fetchedTitle: fetchedTitle,
            fetchedAuthorName: fetchedAuthorName,
            fetchedBody: fetchedBody,
            fetchedBodyKind: nil,
            bodySummary: bodySummary,
            description: nil,
            memo: memo,
            thumbnailURL: nil,
            badgeImageURL: nil,
            canonicalID: nil,
            metadataState: .ready,
            metadataError: nil,
            metadataRequestedAt: nil,
            metadataFetchedAt: nil,
            recordState: recordState,
            localProvenanceCount: localProvenanceCount,
            sharedReferenceCount: 0,
            createdAt: Date(timeIntervalSince1970: 1_700_000_000),
            updatedAt: Date(timeIntervalSince1970: 1_700_000_500),
            archivedAt: recordState == .archived ? Date(timeIntervalSince1970: 1_700_000_600) : nil,
            pendingDeletionUntil: nil
        )
    }

    private func makeLocalTag(id: Int64, name: String) -> LocalTagSummary {
        LocalTagSummary(
            id: id,
            name: name,
            activeURLCount: 0,
            createdAt: .distantPast,
            updatedAt: .distantPast
        )
    }

    private func makeDocument(entryCount: Int, memo: String) -> RinbamBackupDocument {
        let entries = (0..<entryCount).map { index in
            RinbamBackupEntry(
                originalUrl: "https://gen-\(index).example/",
                normalizedUrl: "https://gen-\(index).example/",
                displayUrl: "gen-\(index).example/",
                openUrl: "https://gen-\(index).example/",
                normalizedHost: "gen-\(index).example",
                rawSourceHost: "gen-\(index).example",
                serviceType: "WEB",
                contentContext: "STANDARD",
                memo: memo,
                metadataState: "READY",
                recordState: "ACTIVE",
                createdAt: 1_700_000_000_000,
                updatedAt: 1_700_000_000_000,
                tagNames: []
            )
        }
        return RinbamBackupDocument(
            manifest: RinbamBackupManifest(
                format: RinbamBackup.format,
                version: RinbamBackup.version,
                generatedAt: "2023-11-14T00:00:00Z",
                appVersion: "test",
                entryCount: entryCount,
                tagCount: 0
            ),
            tags: [],
            entries: entries
        )
    }

    /// テスト用の生DEFLATE圧縮（zlib RFC1950）。先頭2バイトのzlibヘッダと
    /// 末尾4バイトのAdler-32を除くことでZIPのraw DEFLATEが得られる。
    private func deflateForTest(_ data: Data) throws -> Data {
        var stream = z_stream()
        try inflateZlibInit(&stream)
        defer { deflateEnd(&stream) }

        var input = [UInt8](data)
        var output = Data()
        let chunkSize = 64 * 1024
        var chunk = [UInt8](repeating: 0, count: chunkSize)
        var finished = false
        try input.withUnsafeMutableBufferPointer { inputPointer in
            stream.next_in = inputPointer.baseAddress
            stream.avail_in = uInt(inputPointer.count)
            while !finished {
                let produced = try chunk.withUnsafeMutableBufferPointer { pointer -> Int in
                    stream.next_out = pointer.baseAddress
                    stream.avail_out = uInt(pointer.count)
                    let status = deflate(&stream, Z_FINISH)
                    guard status == Z_OK || status == Z_STREAM_END else {
                        return -1
                    }
                    let written = pointer.count - Int(stream.avail_out)
                    if written > 0, let base = pointer.baseAddress {
                        output.append(base, count: written)
                    }
                    if status == Z_STREAM_END { return written | (1 << 30) }
                    return written
                }
                if produced < 0 {
                    throw NSError(domain: "deflate", code: -1)
                }
                if produced & (1 << 30) != 0 {
                    finished = true
                } else if stream.avail_out != 0 {
                    // 出力バッファが消費されていないのに終了していないことは異常。
                    throw NSError(domain: "deflate", code: -2)
                }
            }
        }
        // zlibヘッダ（2バイト）を除き、Adler-32（4バイト）も除く。
        guard output.count >= 6 else {
            throw NSError(domain: "deflate", code: -1)
        }
        output.removeFirst(2)
        output.removeLast(4)
        return output
    }

    private func inflateZlibInit(_ stream: inout z_stream) throws {
        memset(&stream, 0, MemoryLayout<z_stream>.size)
        let status = deflateInit_(&stream, 6, ZLIB_VERSION, Int32(MemoryLayout<z_stream>.size))
        guard status == Z_OK else {
            throw NSError(domain: "zlib", code: Int(status))
        }
    }

    /// 最小限のZIPバイト列を手組みする（STORED/DEFLATE両対応）。
    private func makeZip(
        entryName: String,
        method: UInt16,
        compressed: Data,
        uncompressedSize: Int,
        crc: UInt32 = 0
    ) throws -> Data {
        let nameBytes = Array(entryName.utf8)
        var zip = Data()
        // Local file header
        zip.appendUInt16LETest(0x4b50)
        zip.appendUInt16LETest(0x0403)
        zip.appendUInt16LETest(20)
        zip.appendUInt16LETest(0)
        zip.appendUInt16LETest(method)
        zip.appendUInt16LETest(0)
        zip.appendUInt16LETest(0)
        zip.appendUInt32LETest(crc)
        zip.appendUInt32LETest(UInt32(compressed.count))
        zip.appendUInt32LETest(UInt32(uncompressedSize))
        zip.appendUInt16LETest(UInt16(nameBytes.count))
        zip.appendUInt16LETest(0)
        zip.append(contentsOf: nameBytes)
        let localHeaderOffset = 0
        zip.append(compressed)
        // Central directory
        let centralDirectoryOffset = zip.count
        zip.appendUInt16LETest(0x4b50)
        zip.appendUInt16LETest(0x0201)
        zip.appendUInt16LETest(20)
        zip.appendUInt16LETest(20)
        zip.appendUInt16LETest(0)
        zip.appendUInt16LETest(method)
        zip.appendUInt16LETest(0)
        zip.appendUInt16LETest(0)
        zip.appendUInt32LETest(crc)
        zip.appendUInt32LETest(UInt32(compressed.count))
        zip.appendUInt32LETest(UInt32(uncompressedSize))
        zip.appendUInt16LETest(UInt16(nameBytes.count))
        zip.appendUInt16LETest(0)
        zip.appendUInt16LETest(0)
        zip.appendUInt16LETest(0)
        zip.appendUInt16LETest(0)
        zip.appendUInt32LETest(0)
        zip.appendUInt32LETest(UInt32(localHeaderOffset))
        zip.append(contentsOf: nameBytes)
        let centralDirectorySize = zip.count - centralDirectoryOffset
        // End of central directory
        zip.appendUInt16LETest(0x4b50)
        zip.appendUInt16LETest(0x0605)
        zip.appendUInt16LETest(0)
        zip.appendUInt16LETest(0)
        zip.appendUInt16LETest(1)
        zip.appendUInt16LETest(1)
        zip.appendUInt32LETest(UInt32(centralDirectorySize))
        zip.appendUInt32LETest(UInt32(centralDirectoryOffset))
        zip.appendUInt16LETest(0)
        return zip
    }
}

private extension Data {
    mutating func appendUInt16LETest(_ value: UInt16) {
        append(contentsOf: [UInt8(value & 0xff), UInt8((value >> 8) & 0xff)])
    }

    mutating func appendUInt32LETest(_ value: UInt32) {
        append(contentsOf: [
            UInt8(value & 0xff),
            UInt8((value >> 8) & 0xff),
            UInt8((value >> 16) & 0xff),
            UInt8((value >> 24) & 0xff),
        ])
    }
}
