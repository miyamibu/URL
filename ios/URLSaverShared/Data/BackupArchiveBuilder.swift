import Foundation

/// 項目A: 本物のバックアップ／復元（iOS側）。
///
/// バックアップは単一ZIP（`rinbam-backup-<yyyyMMdd-HHmmss>.zip`）に
/// `backup.json` を1件含む形式。既存のエクスポート（AI共有・移行用）とは
/// 異なり、保存済みURL・タイトル・メモ・自作タグ・状態（アーカイブ含む）を
/// 個人データとして丸ごと保存する。そのためUIは書き出し時に必ず
/// `RinbamBackup.personalDataWarning` を表示する。
///
/// 形式はAndroid実装（`BackupRepository.kt`）と完全互換:
/// - `format` = "rinbam-backup", `version` = 1
/// - 列挙子はAndroid `.name`（大文字形）が正準。iOSは ServiceType / ContentContext を
///   uppercaseして書き出し、読み込みは大文字小文字・`_` を区別せず許容する。
/// - 時刻はエポックmilli秒（iOS内部は秒のため milli↔秒変換を行う）。
enum RinbamBackup {
    static let format = "rinbam-backup"
    static let version = 1
    static let entryName = "backup.json"
    static let fileNamePrefix = "rinbam-backup-"
    static let fileExtension = "zip"
    static let mimeType = "application/zip"

    /// 復元で一度に受け付けるエントリ数の上限（異常なファイルからの保護）。
    static let maxEntryCount = 100_000

    /// バックアップ書き出しのサイズ上限（圧縮後）。Androidと同じ256 MiB。
    static let maxArchiveBytes: Int64 = 256 * 1024 * 1024

    /// 復元時に許容する backup.json の展開サイズ上限。Androidと同じ512 MiB。
    static let maxDecompressedBytes: Int64 = 512 * 1024 * 1024

    /// UIが書き出し時に必ず表示する個人データに関する注意文言。
    static let personalDataWarning =
        "バックアップには、保存したURL・タイトル・メモ・タグなどの個人データがすべて含まれます。大切に保管し、共有の範囲には十分注意してください。"

    static let invalidFormatMessage =
        "バックアップファイルを読み込めませんでした。このファイルはりんばむのバックアップ形式ではありません。"

    static let unsupportedVersionMessage =
        "このバックアップファイルの形式バージョンは対応していません。アプリを最新版に更新してからもう一度お試しください。"

    static let tooLargeMessage =
        "バックアップファイルが大きすぎて読み込めませんでした。"

    /// Android実装と同一のファイル名形式。
    static func archiveFileName(now: Date) -> String {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone.current
        formatter.dateFormat = "yyyyMMdd-HHmmss"
        return "\(fileNamePrefix)\(formatter.string(from: now)).\(fileExtension)"
    }
}

enum RinbamBackupError: Error, Equatable {
    case invalidFormat
    case unsupportedVersion
    case tooLarge

    var userMessage: String {
        switch self {
        case .invalidFormat: return RinbamBackup.invalidFormatMessage
        case .unsupportedVersion: return RinbamBackup.unsupportedVersionMessage
        case .tooLarge: return RinbamBackup.tooLargeMessage
        }
    }
}

/// `backup.json` の manifest 部分。JSONキーはAndroidと同じ camelCase。
struct RinbamBackupManifest: Codable, Equatable, Sendable {
    var format: String
    var version: Int
    var generatedAt: String
    var appVersion: String
    var entryCount: Int
    var tagCount: Int
}

/// `backup.json` の entries 1件分。
struct RinbamBackupEntry: Codable, Equatable, Sendable {
    var originalUrl: String
    var normalizedUrl: String
    var displayUrl: String
    var openUrl: String
    var normalizedHost: String
    var rawSourceHost: String
    var serviceType: String
    var contentContext: String
    var userTitle: String?
    var fetchedTitle: String?
    var fetchedAuthorName: String?
    var fetchedBody: String?
    var fetchedBodyKind: String?
    var bodySummary: String?
    var description: String?
    var memo: String
    var thumbnailUrl: String?
    var badgeImageUrl: String?
    var canonicalId: String?
    var localProvenanceCount: Int
    var metadataState: String
    var metadataError: String?
    var metadataRequestedAt: Int64?
    var metadataFetchedAt: Int64?
    var recordState: String
    var createdAt: Int64
    var updatedAt: Int64
    var archivedAt: Int64?
    var tagNames: [String]

    init(
        originalUrl: String,
        normalizedUrl: String,
        displayUrl: String,
        openUrl: String,
        normalizedHost: String,
        rawSourceHost: String,
        serviceType: String,
        contentContext: String,
        userTitle: String? = nil,
        fetchedTitle: String? = nil,
        fetchedAuthorName: String? = nil,
        fetchedBody: String? = nil,
        fetchedBodyKind: String? = nil,
        bodySummary: String? = nil,
        description: String? = nil,
        memo: String = "",
        thumbnailUrl: String? = nil,
        badgeImageUrl: String? = nil,
        canonicalId: String? = nil,
        localProvenanceCount: Int = 1,
        metadataState: String,
        metadataError: String? = nil,
        metadataRequestedAt: Int64? = nil,
        metadataFetchedAt: Int64? = nil,
        recordState: String,
        createdAt: Int64,
        updatedAt: Int64,
        archivedAt: Int64? = nil,
        tagNames: [String] = []
    ) {
        self.originalUrl = originalUrl
        self.normalizedUrl = normalizedUrl
        self.displayUrl = displayUrl
        self.openUrl = openUrl
        self.normalizedHost = normalizedHost
        self.rawSourceHost = rawSourceHost
        self.serviceType = serviceType
        self.contentContext = contentContext
        self.userTitle = userTitle
        self.fetchedTitle = fetchedTitle
        self.fetchedAuthorName = fetchedAuthorName
        self.fetchedBody = fetchedBody
        self.fetchedBodyKind = fetchedBodyKind
        self.bodySummary = bodySummary
        self.description = description
        self.memo = memo
        self.thumbnailUrl = thumbnailUrl
        self.badgeImageUrl = badgeImageUrl
        self.canonicalId = canonicalId
        self.localProvenanceCount = localProvenanceCount
        self.metadataState = metadataState
        self.metadataError = metadataError
        self.metadataRequestedAt = metadataRequestedAt
        self.metadataFetchedAt = metadataFetchedAt
        self.recordState = recordState
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.archivedAt = archivedAt
        self.tagNames = tagNames
    }
}

/// `backup.json` 全体。
struct RinbamBackupDocument: Codable, Equatable, Sendable {
    var manifest: RinbamBackupManifest
    var tags: [String]
    var entries: [RinbamBackupEntry]
}

/// 復元結果の件数集計。Androidの BackupRestoreResult と同じ4枠。
struct RinbamBackupRestoreResult: Equatable, Sendable {
    var added: Int
    var merged: Int
    var skipped: Int
    var failed: Int
}

/// 項目A: バックアップZIPの読み書きと backup.json の符号化。
enum BackupArchiveBuilder {

    /// スナップショットから backup.json 用のドキュメントを組み立てる。
    /// エクスポート（1000字クリップ）と違い、メモ・本文は全文をそのまま含める。
    static func encodeDocument(
        entries: [URLRecord],
        localTags: [LocalTagSummary],
        localTagAssignments: [Int64: Set<Int64>],
        appVersion: String,
        now: Date
    ) -> RinbamBackupDocument {
        let localTagsByID = Dictionary(uniqueKeysWithValues: localTags.map { ($0.id, $0.name) })
        let backupEntries = entries
            .filter { $0.localProvenanceCount > 0 }
            .map { entry -> RinbamBackupEntry in
                let tagNames = (localTagAssignments[entry.id] ?? [])
                    .compactMap { localTagsByID[$0] }
                    .sorted()
                return RinbamBackupEntry(
                    originalUrl: entry.originalURL,
                    normalizedUrl: entry.normalizedURL,
                    displayUrl: entry.displayURL,
                    openUrl: entry.openURL,
                    normalizedHost: entry.normalizedHost,
                    rawSourceHost: entry.rawSourceHost,
                    serviceType: canonicalEnumName(entry.serviceType.rawValue),
                    contentContext: canonicalEnumName(entry.contentContext.rawValue),
                    userTitle: entry.userTitle,
                    fetchedTitle: entry.fetchedTitle,
                    fetchedAuthorName: entry.fetchedAuthorName,
                    fetchedBody: entry.fetchedBody,
                    fetchedBodyKind: entry.fetchedBodyKind.map { canonicalEnumName($0.rawValue) },
                    bodySummary: entry.bodySummary,
                    description: entry.description,
                    memo: entry.memo,
                    thumbnailUrl: entry.thumbnailURL,
                    badgeImageUrl: entry.badgeImageURL,
                    canonicalId: entry.canonicalID,
                    localProvenanceCount: entry.localProvenanceCount,
                    metadataState: canonicalEnumName(entry.metadataState.rawValue),
                    metadataError: entry.metadataError.map { canonicalEnumName($0.rawValue) },
                    metadataRequestedAt: entry.metadataRequestedAt.map(milliseconds(of:)),
                    metadataFetchedAt: entry.metadataFetchedAt.map(milliseconds(of:)),
                    recordState: canonicalEnumName(entry.recordState.rawValue),
                    createdAt: milliseconds(of: entry.createdAt),
                    updatedAt: milliseconds(of: entry.updatedAt),
                    archivedAt: entry.archivedAt.map(milliseconds(of:)),
                    tagNames: tagNames
                )
            }
        // 紐づきのない自作タグもバックアップ対象。
        let tagNames = Array(Set(localTags.map(\.name))).sorted()
        return RinbamBackupDocument(
            manifest: RinbamBackupManifest(
                format: RinbamBackup.format,
                version: RinbamBackup.version,
                generatedAt: ISO8601DateFormatter().string(from: now),
                appVersion: appVersion,
                entryCount: backupEntries.count,
                tagCount: tagNames.count
            ),
            tags: tagNames,
            entries: backupEntries
        )
    }

    /// JSONバイト列を検証付きでデコードする（format/version/entryCount/上限）。
    static func decodeDocument(_ data: Data) throws -> RinbamBackupDocument {
        guard Int64(data.count) <= RinbamBackup.maxDecompressedBytes else {
            throw RinbamBackupError.tooLarge
        }
        let document: RinbamBackupDocument
        do {
            document = try JSONDecoder().decode(RinbamBackupDocument.self, from: data)
        } catch {
            throw RinbamBackupError.invalidFormat
        }
        guard document.manifest.format == RinbamBackup.format else {
            throw RinbamBackupError.invalidFormat
        }
        guard document.manifest.version == RinbamBackup.version else {
            throw RinbamBackupError.unsupportedVersion
        }
        guard document.entries.count <= RinbamBackup.maxEntryCount,
              document.manifest.entryCount == document.entries.count else {
            throw RinbamBackupError.invalidFormat
        }
        return document
    }

    /// バックアップZIP（backup.json 1件）を1エントリZIPとして書き出す。
    /// エクスポートと同じ所有マーカー慣行（rinbam-backup-task-<uuid>/）の操作ディレクトリに置く。
    static func prepareBackupArchive(
        document: RinbamBackupDocument,
        now: Date,
        appVersion: String,
        outputDirectory: URL = FileManager.default.temporaryDirectory,
        maximumArchiveBytes: Int64 = RinbamBackup.maxArchiveBytes
    ) throws -> PreparedExportArchive {
        let fileName = RinbamBackup.archiveFileName(now: now)
        let operationDirectory = outputDirectory.appendingPathComponent(
            "rinbam-backup-task-\(UUID().uuidString)",
            isDirectory: true
        )
        try FileManager.default.createDirectory(at: operationDirectory, withIntermediateDirectories: true)
        let fileURL = operationDirectory.appendingPathComponent(fileName, isDirectory: false)
        let writer = try LimitedFileWriter(fileURL: fileURL, maximumBytes: maximumArchiveBytes)
        do {
            let jsonEncoder = JSONEncoder()
            jsonEncoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
            let payload = try jsonEncoder.encode(document)
            let zip = BackupZipWriter(output: writer)
            try zip.addFile(path: RinbamBackup.entryName, data: payload)
            try zip.finalize()
            try writer.close()
            return PreparedExportArchive(
                fileName: fileName,
                fileURL: fileURL,
                byteCount: writer.byteCount,
                entryCount: document.entries.count,
                mimeType: RinbamBackup.mimeType
            )
        } catch {
            try? writer.close()
            try? FileManager.default.removeItem(at: operationDirectory)
            throw error
        }
    }

    /// バックアップZIPのバイト列から検証済みドキュメントを取り出す。
    static func parseBackupArchive(data: Data) throws -> RinbamBackupDocument {
        let matches: [BackupZipReader.Entry]
        do {
            matches = try BackupZipReader.entries(in: data)
        } catch let error as BackupZipReader.ReaderError {
            switch error {
            case .malformed, .unsupportedCompression:
                throw RinbamBackupError.invalidFormat
            case .limitExceeded:
                throw RinbamBackupError.tooLarge
            }
        }
        let backupEntries = matches.filter { $0.path == RinbamBackup.entryName }
        guard backupEntries.count == 1, let payload = backupEntries.first?.data else {
            throw RinbamBackupError.invalidFormat
        }
        return try decodeDocument(payload)
    }

    /// 正準の列挙子名（Android `.name` = 大文字形）へ変換する。
    static func canonicalEnumName(_ rawValue: String) -> String {
        rawValue.uppercased()
    }

    /// Android実装と同じ復号: まず完全一致、次に `_` を除いた大文字小文字区別なし比較。
    static func decodeEnumValue<T: RawRepresentable & CaseIterable>(
        _ type: T.Type,
        _ raw: String
    ) -> T? where T.RawValue == String {
        if let exact = type.init(rawValue: raw) { return exact }
        let normalizedKey = raw.replacingOccurrences(of: "_", with: "").lowercased()
        return type.allCases.first {
            $0.rawValue.replacingOccurrences(of: "_", with: "").lowercased() == normalizedKey
        }
    }

    static func milliseconds(of date: Date) -> Int64 {
        Int64((date.timeIntervalSince1970 * 1000).rounded())
    }

    static func date(fromMilliseconds value: Int64) -> Date {
        Date(timeIntervalSince1970: TimeInterval(value) / 1000)
    }
}

// MARK: - ZIP 書き込み（backup.json 1件用の最小ライタ）

/// 項目A: バックアップZIP書き込み。CRC32は ExportArchiveBuilder と同じ実装方針。
/// （ExportArchiveBuilder.StreamingZipWriter は fileprivate のため独立性を優先し
/// バックアップ用に最小構成を用意する。STORED形式で書くためどのプラットフォームの
/// ZIP読み取りでも展開できる。）
final class BackupZipWriter {
    private struct CentralDirectoryEntry {
        let path: String
        let crc32: UInt32
        let size: UInt32
        let localHeaderOffset: UInt32
    }

    private let output: LimitedFileWriter
    private var entries: [CentralDirectoryEntry] = []

    init(output: LimitedFileWriter) {
        self.output = output
    }

    func addFile(path: String, data: Data) throws {
        let pathData = Data(path.utf8)
        guard pathData.count <= Int(UInt16.max), output.byteCount <= Int64(UInt32.max) else {
            throw StreamingArchiveError.zipFormatLimitExceeded
        }
        let crc = BackupCRC32.compute(data)
        guard UInt64(data.count) <= UInt64(UInt32.max) else {
            throw StreamingArchiveError.zipFormatLimitExceeded
        }
        let size = UInt32(data.count)
        let offset = UInt32(output.byteCount)

        var localHeader = Data()
        localHeader.appendUInt32LE(0x04034b50)
        localHeader.appendUInt16LE(20)        // version needed
        localHeader.appendUInt16LE(0x0800)    // UTF-8 filename flag
        localHeader.appendUInt16LE(0)         // method = STORED
        localHeader.appendUInt16LE(0)         // mod time
        localHeader.appendUInt16LE(0)         // mod date
        localHeader.appendUInt32LE(crc)
        localHeader.appendUInt32LE(size)      // compressed
        localHeader.appendUInt32LE(size)      // uncompressed
        localHeader.appendUInt16LE(UInt16(pathData.count))
        localHeader.appendUInt16LE(0)         // extra length
        localHeader.append(pathData)
        try output.write(localHeader)
        try output.write(data)
        entries.append(
            CentralDirectoryEntry(path: path, crc32: crc, size: size, localHeaderOffset: offset)
        )
    }

    func finalize() throws {
        guard entries.count <= Int(UInt16.max), output.byteCount <= Int64(UInt32.max) else {
            throw StreamingArchiveError.zipFormatLimitExceeded
        }
        let centralDirectoryOffset = UInt32(output.byteCount)
        for entry in entries {
            let pathData = Data(entry.path.utf8)
            var centralHeader = Data()
            centralHeader.appendUInt32LE(0x02014b50)
            centralHeader.appendUInt16LE(20)     // version made by
            centralHeader.appendUInt16LE(20)     // version needed
            centralHeader.appendUInt16LE(0x0800) // UTF-8 flag
            centralHeader.appendUInt16LE(0)      // method STORED
            centralHeader.appendUInt16LE(0)      // mod time
            centralHeader.appendUInt16LE(0)      // mod date
            centralHeader.appendUInt32LE(entry.crc32)
            centralHeader.appendUInt32LE(entry.size)
            centralHeader.appendUInt32LE(entry.size)
            centralHeader.appendUInt16LE(UInt16(pathData.count))
            centralHeader.appendUInt16LE(0)      // extra
            centralHeader.appendUInt16LE(0)      // comment
            centralHeader.appendUInt16LE(0)      // disk number
            centralHeader.appendUInt16LE(0)      // internal attrs
            centralHeader.appendUInt32LE(0)      // external attrs
            centralHeader.appendUInt32LE(entry.localHeaderOffset)
            centralHeader.append(pathData)
            try output.write(centralHeader)
        }
        guard output.byteCount <= Int64(UInt32.max) else {
            throw StreamingArchiveError.zipFormatLimitExceeded
        }
        let centralDirectorySize = UInt32(output.byteCount) - centralDirectoryOffset
        var endRecord = Data()
        endRecord.appendUInt32LE(0x06054b50)
        endRecord.appendUInt16LE(0)
        endRecord.appendUInt16LE(0)
        endRecord.appendUInt16LE(UInt16(entries.count))
        endRecord.appendUInt16LE(UInt16(entries.count))
        endRecord.appendUInt32LE(centralDirectorySize)
        endRecord.appendUInt32LE(centralDirectoryOffset)
        endRecord.appendUInt16LE(0)
        try output.write(endRecord)
    }
}

/// 項目A: バックアップZIP読み取り。中央ディレクトリを辿り backup.json を取り出す。
/// STORED + DEFLATED（Androidの java.util.zip はDEFLATEで書く）両対応。
enum BackupZipReader {

    struct Entry {
        let path: String
        let data: Data
    }

    enum ReaderError: Error {
        case malformed
        case unsupportedCompression
        case limitExceeded
    }

    static func entries(in data: Data) throws -> [Entry] {
        let centralStart = try locateCentralDirectoryStart(in: data)
        var result: [Entry] = []
        var offset = centralStart
        let total = data.count
        var processedCount = 0
        while offset + 4 <= total, data[offset ..< offset + 4] == Data([0x50, 0x4B, 0x01, 0x02]) {
            processedCount += 1
            guard processedCount <= RinbamBackup.maxEntryCount else { throw ReaderError.limitExceeded }
            guard offset + 46 <= total else { throw ReaderError.malformed }
            let method = readUInt16(data, at: offset + 10)
            let compressedSize = Int(readUInt32(data, at: offset + 20))
            let uncompressedSize = Int(readUInt32(data, at: offset + 24))
            let nameLength = Int(readUInt16(data, at: offset + 28))
            let extraLength = Int(readUInt16(data, at: offset + 30))
            let commentLength = Int(readUInt16(data, at: offset + 32))
            let localHeaderOffset = Int(readUInt32(data, at: offset + 42))
            guard offset + 46 + nameLength + extraLength + commentLength <= total else {
                throw ReaderError.malformed
            }
            let path = String(data: data[offset + 46 ..< offset + 46 + nameLength], encoding: .utf8) ?? ""

            guard localHeaderOffset + 30 <= total,
                  data[localHeaderOffset ..< localHeaderOffset + 4] == Data([0x50, 0x4B, 0x03, 0x04]) else {
                throw ReaderError.malformed
            }
            let localNameLength = Int(readUInt16(data, at: localHeaderOffset + 26))
            let localExtraLength = Int(readUInt16(data, at: localHeaderOffset + 28))
            let dataStart = localHeaderOffset + 30 + localNameLength + localExtraLength
            guard dataStart + compressedSize <= total else { throw ReaderError.malformed }
            guard Int64(uncompressedSize) <= RinbamBackup.maxDecompressedBytes else {
                throw ReaderError.limitExceeded
            }
            let compressed = data[dataStart ..< dataStart + compressedSize]
            let content: Data
            switch method {
            case 0:
                content = compressed
                guard content.count == uncompressedSize else { throw ReaderError.malformed }
            case 8:
                guard let inflated = RawDeflate.inflate(compressed, maximumSize: Int(RinbamBackup.maxDecompressedBytes)) else {
                    throw ReaderError.malformed
                }
                guard inflated.count == uncompressedSize else { throw ReaderError.malformed }
                content = inflated
            default:
                throw ReaderError.unsupportedCompression
            }
            result.append(Entry(path: path, data: content))
            offset = offset + 46 + nameLength + extraLength + commentLength
        }
        return result
    }

    /// EOCD（End of Central Directory）から中央ディレクトリの先頭オフセットを求める。
    private static func locateCentralDirectoryStart(in data: Data) throws -> Int {
        let total = data.count
        let minimumSize = 22
        guard total >= minimumSize else { throw ReaderError.malformed }
        let searchStart = max(0, total - minimumSize - 65_535)
        var eocdOffset: Int?
        var index = total - minimumSize
        while index >= searchStart {
            if data[index ..< index + 4] == Data([0x50, 0x4B, 0x05, 0x06]) {
                eocdOffset = index
                break
            }
            index -= 1
        }
        guard let eocd = eocdOffset else { throw ReaderError.malformed }
        let entryCount = Int(readUInt16(data, at: eocd + 10))
        guard entryCount <= RinbamBackup.maxEntryCount else { throw ReaderError.limitExceeded }
        let centralDirectorySize = Int(readUInt32(data, at: eocd + 12))
        let centralDirectoryOffset = Int(readUInt32(data, at: eocd + 16))
        guard centralDirectoryOffset >= 0,
              centralDirectoryOffset + centralDirectorySize <= total else {
            throw ReaderError.malformed
        }
        return centralDirectoryOffset
    }

    private static func readUInt16(_ data: Data, at offset: Int) -> Int {
        Int(data[offset]) | (Int(data[offset + 1]) << 8)
    }

    private static func readUInt32(_ data: Data, at offset: Int) -> Int {
        Int(data[offset])
            | (Int(data[offset + 1]) << 8)
            | (Int(data[offset + 2]) << 16)
            | (Int(data[offset + 3]) << 24)
    }
}

/// 項目A: RFC1951 raw DEFLATE 展開。Androidの java.util.zip はバックアップZIPを
/// DEFLATEで書き込むため、iOSでの復元には生DEFLATE展開が必要。
/// Appleの Compression フレームワーク（COMPRESSION_ZLIB）はRFC1950ラップ形式で
/// ZIP内の生DEFLATEには使えないため、依存追加なしの自前実装とする。
enum RawDeflate {
    enum InflateError: Error {
        case malformed
        case limitExceeded
    }

    /// 生DEFLATEバイト列を展開する。破損時・上限超過時はnilを返す。
    static func inflate(_ input: Data, maximumSize: Int) -> Data? {
        var output = Data()
        output.reserveCapacity(min(maximumSize, 1 << 20))
        var reader = BitReader(bytes: [UInt8](input))
        do {
            while true {
                let isFinal = try reader.readBit() == 1
                let typeBits = try reader.readBits(2)
                switch typeBits {
                case 0:
                    try inflateStoredBlock(reader: &reader, output: &output, maximumSize: maximumSize)
                case 1:
                    try inflateHuffmanBlock(
                        reader: &reader,
                        output: &output,
                        maximumSize: maximumSize,
                        literalTree: fixedLiteralTree,
                        distanceTree: fixedDistanceTree
                    )
                case 2:
                    let (literalTree, distanceTree) = try readDynamicTrees(reader: &reader)
                    try inflateHuffmanBlock(
                        reader: &reader,
                        output: &output,
                        maximumSize: maximumSize,
                        literalTree: literalTree,
                        distanceTree: distanceTree
                    )
                default:
                    return nil
                }
                if isFinal { break }
            }
        } catch {
            return nil
        }
        return output
    }

    private static func inflateStoredBlock(
        reader: inout BitReader,
        output: inout Data,
        maximumSize: Int
    ) throws {
        try reader.alignToByte()
        let length = try reader.readUInt16LE()
        let inverseLength = try reader.readUInt16LE()
        guard length == (~inverseLength & 0xFFFF) else { throw InflateError.malformed }
        guard output.count + Int(length) <= maximumSize else { throw InflateError.limitExceeded }
        try reader.copyBytes(Int(length), into: &output)
    }

    private static func inflateHuffmanBlock(
        reader: inout BitReader,
        output: inout Data,
        maximumSize: Int,
        literalTree: HuffmanTree,
        distanceTree: HuffmanTree
    ) throws {
        while true {
            let symbol = try literalTree.readSymbol(&reader)
            if symbol < 256 {
                guard output.count + 1 <= maximumSize else { throw InflateError.limitExceeded }
                output.append(UInt8(symbol))
            } else if symbol == 256 {
                return
            } else {
                let length = try decodeLength(symbol: symbol, reader: &reader)
                let distanceSymbol = try distanceTree.readSymbol(&reader)
                let distance = try decodeDistance(symbol: distanceSymbol, reader: &reader)
                guard distance <= output.count else { throw InflateError.malformed }
                guard output.count + length <= maximumSize else { throw InflateError.limitExceeded }
                var copied = 0
                while copied < length {
                    let source = output.count - distance
                    output.append(output[source])
                    copied += 1
                }
            }
        }
    }

    /// 固定ハフマン木（RFC1951 3.2.6）。
    private static let fixedLiteralTree: HuffmanTree = {
        var lengths = [Int](repeating: 0, count: 288)
        for symbol in 0...143 { lengths[symbol] = 8 }
        for symbol in 144...255 { lengths[symbol] = 9 }
        for symbol in 256...279 { lengths[symbol] = 7 }
        for symbol in 280...287 { lengths[symbol] = 8 }
        return HuffmanTree(codeLengths: lengths)
    }()

    private static let fixedDistanceTree: HuffmanTree = {
        HuffmanTree(codeLengths: [Int](repeating: 5, count: 30))
    }()

    private static func readDynamicTrees(reader: inout BitReader) throws -> (HuffmanTree, HuffmanTree) {
        let literalCount = try reader.readBits(5) + 257
        let distanceCount = try reader.readBits(5) + 1
        let codeLengthCount = try reader.readBits(4) + 4
        let codeLengthOrder = [16, 17, 18, 0, 8, 7, 9, 6, 10, 5, 11, 4, 12, 3, 13, 2, 14, 1, 15]
        var codeLengthLengths = [Int](repeating: 0, count: 19)
        for index in 0..<codeLengthCount {
            codeLengthLengths[codeLengthOrder[index]] = try reader.readBits(3)
        }
        let codeLengthTree = HuffmanTree(codeLengths: codeLengthLengths)

        var lengths = [Int]()
        lengths.reserveCapacity(literalCount + distanceCount)
        while lengths.count < literalCount + distanceCount {
            let symbol = try codeLengthTree.readSymbol(&reader)
            switch symbol {
            case 0...15:
                lengths.append(symbol)
            case 16:
                guard let previous = lengths.last else { throw InflateError.malformed }
                let repeatCount = try reader.readBits(2) + 3
                lengths.append(contentsOf: [Int](repeating: previous, count: repeatCount))
            case 17:
                let repeatCount = try reader.readBits(3) + 3
                lengths.append(contentsOf: [Int](repeating: 0, count: repeatCount))
            case 18:
                let repeatCount = try reader.readBits(7) + 11
                lengths.append(contentsOf: [Int](repeating: 0, count: repeatCount))
            default:
                throw InflateError.malformed
            }
        }
        guard lengths.count == literalCount + distanceCount else { throw InflateError.malformed }
        return (
            HuffmanTree(codeLengths: Array(lengths[0..<literalCount])),
            HuffmanTree(codeLengths: Array(lengths[literalCount...]))
        )
    }

    private static let lengthBase = [3, 4, 5, 6, 7, 8, 9, 10, 11, 13, 15, 17, 19, 23, 27,
                                    31, 35, 43, 51, 59, 67, 83, 99, 115, 131, 163, 195, 227, 258]
    private static let lengthExtra = [0, 0, 0, 0, 0, 0, 0, 0, 1, 1, 1, 1, 2, 2, 2,
                                      2, 3, 3, 3, 3, 4, 4, 4, 4, 5, 5, 5, 5, 0]

    private static func decodeLength(symbol: Int, reader: inout BitReader) throws -> Int {
        let index = symbol - 257
        guard index >= 0, index < lengthBase.count else { throw InflateError.malformed }
        return lengthBase[index] + (try reader.readBits(lengthExtra[index]))
    }

    private static let distanceBase = [1, 2, 3, 4, 5, 7, 9, 13, 17, 25, 33, 49, 65, 97,
                                      129, 193, 257, 385, 513, 769, 1025, 1537, 2049,
                                      3073, 4097, 6145, 8193, 12289, 16385, 24577]
    private static let distanceExtra = [0, 0, 0, 0, 1, 1, 2, 2, 3, 3, 4, 4, 5, 5, 6,
                                        6, 7, 7, 8, 8, 9, 9, 10, 10, 11, 11, 12, 12, 13, 13]

    private static func decodeDistance(symbol: Int, reader: inout BitReader) throws -> Int {
        guard symbol >= 0, symbol < distanceBase.count else { throw InflateError.malformed }
        return distanceBase[symbol] + (try reader.readBits(distanceExtra[symbol]))
    }

    /// ビット単位のDEFLATE読み取り器。
    private struct BitReader {
        let bytes: [UInt8]
        private var byteIndex = 0
        private var bitBuffer = 0
        private var bitCount = 0

        init(bytes: [UInt8]) {
            self.bytes = bytes
        }

        mutating func readBit() throws -> Int {
            try readBits(1)
        }

        mutating func readBits(_ count: Int) throws -> Int {
            guard count >= 0, count <= 16 else { throw InflateError.malformed }
            while bitCount < count {
                guard byteIndex < bytes.count else { throw InflateError.malformed }
                bitBuffer |= Int(bytes[byteIndex]) << bitCount
                byteIndex += 1
                bitCount += 8
            }
            let value = bitBuffer & ((1 << count) - 1)
            bitBuffer >>= count
            bitCount -= count
            return value
        }

        mutating func alignToByte() throws {
            bitBuffer = 0
            bitCount = 0
        }

        mutating func readUInt16LE() throws -> Int {
            guard byteIndex + 1 < bytes.count + 1, byteIndex + 2 <= bytes.count else {
                throw InflateError.malformed
            }
            let low = Int(bytes[byteIndex])
            let high = Int(bytes[byteIndex + 1])
            byteIndex += 2
            return low | (high << 8)
        }

        mutating func copyBytes(_ count: Int, into output: inout Data) throws {
            guard byteIndex + count <= bytes.count else { throw InflateError.malformed }
            output.append(contentsOf: bytes[byteIndex ..< byteIndex + count])
            byteIndex += count
        }
    }

    /// 不変な値型ハフマン木（Swift 6 strict concurrency でも安全）。
    private struct HuffmanTree: Sendable {
        private enum Kind {
            case leaf(symbol: Int?)
            case branch(zero: Node, one: Node)
        }

        private final class Node: Sendable {
            let kind: Kind

            init(kind: Kind) {
                self.kind = kind
            }

            var symbolValue: Int? {
                if case .leaf(let symbol) = kind {
                    return symbol
                }
                return nil
            }

            func child(_ bit: Int) -> Node? {
                guard case .branch(let zero, let one) = kind else { return nil }
                return bit == 0 ? zero : one
            }
        }

        func readSymbol(_ reader: inout BitReader) throws -> Int {
            var node = root
            // 根自体が葉（コード長1の木）の場合も正しく返す。
            if let symbol = node.symbolValue {
                return symbol
            }
            while true {
                let bit = try reader.readBit()
                guard let next = node.child(bit) else { throw InflateError.malformed }
                if let symbol = next.symbolValue {
                    return symbol
                }
                node = next
            }
        }

        private let root: Node

        init(codeLengths: [Int]) {
            // 各長さの出現数を数え、開始コードを割り当てる（RFC1951 3.2.2）。
            var counts = [Int](repeating: 0, count: 16)
            for length in codeLengths where length > 0 {
                counts[length] += 1
            }
            var nextCode = [Int](repeating: 0, count: 16)
            var code = 0
            for length in 1...15 {
                code = (code + counts[length - 1]) << 1
                nextCode[length] = code
            }
            // 一度 可変ノード で構築し、完成後に不変ツリーへ変換する。
            final class BuildNode {
                var zero: BuildNode?
                var one: BuildNode?
                var symbol: Int?
            }
            let buildRoot = BuildNode()
            for (symbol, length) in codeLengths.enumerated() where length > 0 {
                let canonical = nextCode[length]
                nextCode[length] += 1
                var node = buildRoot
                // canonical codeはMSB firstでビット列に現れる。
                for bitIndex in stride(from: length - 1, through: 0, by: -1) {
                    let bit = (canonical >> bitIndex) & 1
                    if bit == 0 {
                        if node.zero == nil { node.zero = BuildNode() }
                        node = node.zero!
                    } else {
                        if node.one == nil { node.one = BuildNode() }
                        node = node.one!
                    }
                }
                node.symbol = symbol
            }
            func freeze(_ node: BuildNode) -> Node {
                let zero = node.zero.map(freeze)
                let one = node.one.map(freeze)
                if node.symbol != nil, zero == nil, one == nil {
                    return Node(kind: .leaf(symbol: node.symbol))
                }
                // 中間ノードにシンボルが混ざる（不完全な木）ことは仕様上ないが、
                // その場合は先に子を辿れないため malformed として扱われる。
                let emptyLeaf = Node(kind: .leaf(symbol: nil))
                guard let zero, let one else {
                    // 片側だけ欠ける木は読み取り時に必ず malformed になるため、
                    // 欠けた側に空の葉を置いて構築を完了させる。
                    return Node(kind: .branch(zero: zero ?? emptyLeaf, one: one ?? emptyLeaf))
                }
                return Node(kind: .branch(zero: zero, one: one))
            }
            root = freeze(buildRoot)
        }
    }
}

/// 項目A: バックアップZIP用CRC32（RFC1951 Annex B相当の計算、ExportArchiveBuilderの
/// CRC32計算方針と同じ多項式 0xEDB88320）。
enum BackupCRC32 {
    private static let table: [UInt32] = {
        (0..<256).map { value in
            var crc = UInt32(value)
            for _ in 0..<8 {
                if crc & 1 == 1 {
                    crc = 0xedb88320 ^ (crc >> 1)
                } else {
                    crc >>= 1
                }
            }
            return crc
        }
    }()

    static func compute(_ data: Data) -> UInt32 {
        var crc: UInt32 = 0xffffffff
        for byte in data {
            crc = table[Int((crc ^ UInt32(byte)) & 0xff)] ^ (crc >> 8)
        }
        return crc ^ 0xffffffff
    }
}

private extension Data {
    mutating func appendUInt16LE(_ value: UInt16) {
        append(contentsOf: [UInt8(value & 0xff), UInt8((value >> 8) & 0xff)])
    }

    mutating func appendUInt32LE(_ value: UInt32) {
        append(contentsOf: [
            UInt8(value & 0xff),
            UInt8((value >> 8) & 0xff),
            UInt8((value >> 16) & 0xff),
            UInt8((value >> 24) & 0xff),
        ])
    }
}
