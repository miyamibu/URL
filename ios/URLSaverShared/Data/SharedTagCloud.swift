import CryptoKit
import Foundation
import Security
import SQLite3

struct SharedTagCloudConfig: Sendable {
    let enabled: Bool
    let supabaseURL: String
    let anonKey: String
    let inviteLinkBaseURL: String
    var personalLinkSyncEnabled: Bool = false

    init(
        enabled: Bool,
        supabaseURL: String,
        anonKey: String,
        inviteLinkBaseURL: String = "",
        personalLinkSyncEnabled: Bool = false
    ) {
        self.enabled = enabled
        self.supabaseURL = supabaseURL
        self.anonKey = anonKey
        self.inviteLinkBaseURL = Self.normalizedInviteLinkBaseURL(inviteLinkBaseURL)
        self.personalLinkSyncEnabled = personalLinkSyncEnabled
    }

    init(
        bundle: Bundle = .main,
        environment: [String: String] = ProcessInfo.processInfo.environment
    ) {
        let envEnabled = environment["URLSAVER_SHARED_TAG_CLOUD_ENABLED"]?.trimmingCharacters(in: .whitespacesAndNewlines)
        let envURL = environment["URLSAVER_SUPABASE_URL"]?.trimmingCharacters(in: .whitespacesAndNewlines)
        let envAnonKey = environment["URLSAVER_SUPABASE_ANON_KEY"]?.trimmingCharacters(in: .whitespacesAndNewlines)
        let envInviteLinkBaseURL = environment["URLSAVER_INVITE_LINK_BASE_URL"]?.trimmingCharacters(in: .whitespacesAndNewlines)
        let envPersonalLinkSyncEnabled = environment["URLSAVER_CHATGPT_PERSONAL_LINK_SYNC_ENABLED"]?.trimmingCharacters(in: .whitespacesAndNewlines)
        let bundleEnabled = bundle.object(forInfoDictionaryKey: "SharedTagCloudEnabled") as? Bool
        let bundleEnabledString = bundle.object(forInfoDictionaryKey: "SharedTagCloudEnabled") as? String
        let bundleURL = bundle.object(forInfoDictionaryKey: "SupabaseURL") as? String
        let bundleAnonKey = bundle.object(forInfoDictionaryKey: "SupabaseAnonKey") as? String
        let bundleInviteLinkBaseURL = bundle.object(forInfoDictionaryKey: "InviteLinkBaseURL") as? String
        let bundlePersonalLinkSyncEnabled = bundle.object(forInfoDictionaryKey: "ChatGptPersonalLinkSyncEnabled")

        enabled = envEnabled.map(Self.parseEnabledFlag)
            ?? bundleEnabled
            ?? bundleEnabledString.map(Self.parseEnabledFlag)
            ?? false
        supabaseURL = envURL ?? bundleURL?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        anonKey = envAnonKey ?? bundleAnonKey?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        inviteLinkBaseURL = Self.normalizedInviteLinkBaseURL(envInviteLinkBaseURL ?? bundleInviteLinkBaseURL)
        personalLinkSyncEnabled = envPersonalLinkSyncEnabled.map(Self.parseEnabledFlag)
            ?? Self.parseEnabledFlag(bundlePersonalLinkSyncEnabled)
            ?? false
    }

    var isConfigured: Bool {
        enabled && !supabaseURL.isEmpty && !anonKey.isEmpty
    }

    var isPersonalLinkSyncConfigured: Bool {
        isConfigured && personalLinkSyncEnabled
    }

    private static func parseEnabledFlag(_ raw: String) -> Bool {
        switch raw.lowercased() {
        case "1", "true", "yes", "on":
            return true
        default:
            return false
        }
    }

    private static func parseEnabledFlag(_ value: Any?) -> Bool? {
        if let value = value as? Bool {
            return value
        }
        guard let value = value as? String else { return nil }
        return parseEnabledFlag(value)
    }

    private static func normalizedInviteLinkBaseURL(_ raw: String?) -> String {
        let trimmed = raw?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let value = trimmed.isEmpty ? "https://miyamibu.xyz" : trimmed
        return value.trimmingTrailingSlashes()
    }
}

struct ContactSupportConfig: Sendable {
    let endpointURL: String

    init(
        bundle: Bundle = .main,
        environment: [String: String] = ProcessInfo.processInfo.environment
    ) {
        let envURL = environment["URLSAVER_CONTACT_SUPPORT_ENDPOINT_URL"]?.trimmingCharacters(in: .whitespacesAndNewlines)
        let bundleURL = bundle.object(forInfoDictionaryKey: "ContactSupportEndpointURL") as? String
        endpointURL = envURL ?? bundleURL?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    }

    var isConfigured: Bool {
        !endpointURL.isEmpty
    }
}

struct ContactSupportRequest: Codable, Equatable {
    let email: String
    let name: String
    let message: String
    let platform: String
    let appVersion: String
    let buildType: String
    var isSignedIn: Bool = false
    var authUserId: String? = nil
    var idempotencyKey: String = UUID().uuidString

    private enum CodingKeys: String, CodingKey {
        case email
        case name
        case message
        case platform
        case appVersion
        case buildType
        case idempotencyKey
    }

    init(
        email: String,
        name: String,
        message: String,
        platform: String,
        appVersion: String,
        buildType: String,
        isSignedIn: Bool = false,
        authUserId: String? = nil,
        idempotencyKey: String = UUID().uuidString
    ) {
        self.email = email
        self.name = name
        self.message = message
        self.platform = platform
        self.appVersion = appVersion
        self.buildType = buildType
        self.isSignedIn = isSignedIn
        self.authUserId = authUserId
        self.idempotencyKey = idempotencyKey
    }
}

enum ContactSupportResult: Equatable {
    case success(String?)
    case failure(String)
}

final class ContactSupportClient: @unchecked Sendable {
    private let config: ContactSupportConfig
    private let session: URLSession

    init(
        config: ContactSupportConfig,
        session: URLSession = .shared
    ) {
        self.config = config
        self.session = session
    }

    func send(_ payload: ContactSupportRequest, accessToken: String? = nil) async -> ContactSupportResult {
        guard config.isConfigured,
              let url = URL(string: config.endpointURL) else {
            return .failure("問い合わせ送信先が設定されていません")
        }

        do {
            var request = URLRequest(url: url)
            request.httpMethod = "POST"
            request.timeoutInterval = 30
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.setValue(payload.idempotencyKey, forHTTPHeaderField: "Idempotency-Key")
            if let accessToken = accessToken?.trimmingCharacters(in: .whitespacesAndNewlines), !accessToken.isEmpty {
                request.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
            }
            request.httpBody = try JSONEncoder().encode(payload)

            let (data, response) = try await session.data(for: request)
            guard let httpResponse = response as? HTTPURLResponse else {
                return .failure("問い合わせを送信できませんでした")
            }
            let parsed = try? JSONDecoder().decode(ContactSupportAcceptedResponse.self, from: data)
            if httpResponse.statusCode == 202,
               let accepted = parsed,
               accepted.status == "accepted",
               let requestId = accepted.requestId,
               UUID(uuidString: requestId) != nil {
                return .success(requestId)
            }
            if httpResponse.statusCode == 202 {
                return .failure("問い合わせを送信できませんでした。時間をおいて再度お試しください。")
            }
            if httpResponse.statusCode == 200, parsed?.status == "sent" {
                // Older deployed handlers returned 200/status=sent. Keep the
                // client compatible during the one-shot outbox cutover.
                return .success(parsed.flatMap { response in
                    guard let requestId = response.requestId,
                          UUID(uuidString: requestId) != nil else {
                        return nil
                    }
                    return requestId
                })
            }
            let serverError = (try? JSONDecoder().decode(ContactSupportErrorResponse.self, from: data))?.error
            return .failure(Self.normalizeErrorMessage(statusCode: httpResponse.statusCode, serverError: serverError))
        } catch {
            return .failure("通信に失敗しました。接続を確認して再度お試しください。")
        }
    }

    private static func normalizeErrorMessage(statusCode: Int, serverError: String?) -> String {
        let normalized = serverError?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if statusCode == 429 || normalized.caseInsensitiveCompare("rate_limited") == .orderedSame {
            return "短時間に問い合わせが多すぎます。少し時間をおいて再度お試しください。"
        }
        if normalized.caseInsensitiveCompare("missing_required_fields") == .orderedSame {
            return "メールアドレス、氏名、問い合わせ内容を入力してください。"
        }
        if normalized.caseInsensitiveCompare("invalid_email") == .orderedSame {
            return "メールアドレスの形式を確認してください。"
        }
        if normalized.caseInsensitiveCompare("message_too_long") == .orderedSame {
            return "問い合わせ内容が長すぎます。短くして再度お試しください。"
        }
        if normalized.caseInsensitiveCompare("idempotency_key_reused") == .orderedSame {
            return "問い合わせフォームを閉じて、もう一度お試しください。"
        }
        if normalized.range(of: "resend", options: .caseInsensitive) != nil {
            return "問い合わせを送信できませんでした。時間をおいて再度お試しください。"
        }
        if !normalized.isEmpty && normalized.contains(where: { !$0.isASCII }) {
            return normalized
        }
        switch statusCode {
        case 400:
            return "入力内容を確認してください。"
        case 502:
            return "問い合わせを送信できませんでした。時間をおいて再度お試しください。"
        default:
            return "問い合わせを送信できませんでした。時間をおいて再度お試しください。"
        }
    }
}

private extension Character {
    var isASCII: Bool {
        unicodeScalars.allSatisfy(\.isASCII)
    }
}

final class ContactSupportService: @unchecked Sendable {
    private let client: ContactSupportClient
    private let sessionStore: SharedTagAuthSessionStore

    init(
        config: ContactSupportConfig,
        sessionStore: SharedTagAuthSessionStore,
        client: ContactSupportClient? = nil
    ) {
        self.sessionStore = sessionStore
        self.client = client ?? ContactSupportClient(config: config)
    }

    func send(
        email: String,
        name: String,
        message: String,
        isSignedIn: Bool,
        idempotencyKey: String = UUID().uuidString
    ) async -> ContactSupportResult {
        let session = try? sessionStore.load()
        let appVersion = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "unknown"
        #if DEBUG
        let buildType = "debug"
        #else
        let buildType = "release"
        #endif
        return await client.send(
            ContactSupportRequest(
                email: email.trimmingCharacters(in: .whitespacesAndNewlines),
                name: name.trimmingCharacters(in: .whitespacesAndNewlines),
                message: message.trimmingCharacters(in: .whitespacesAndNewlines),
                platform: "ios",
                appVersion: appVersion,
                buildType: buildType,
                isSignedIn: isSignedIn,
                authUserId: session?.authUserID
            )
        )
    }
}

private struct ContactSupportAcceptedResponse: Decodable {
    let requestId: String?
    let status: String?
}

private struct ContactSupportErrorResponse: Decodable {
    let error: String
}

protocol SharedTagAuthSecureStorage: Sendable {
    func load() throws -> Data?
    func save(_ data: Data) throws
    func clear() throws
}

final class SharedTagAuthSessionStore: @unchecked Sendable {
    private let storage: any SharedTagAuthSecureStorage

    init(
        service: String = "jp.mimac.urlsaver.shared-tag-auth",
        account: String = "session"
    ) {
        self.storage = KeychainSharedTagAuthSecureStorage(service: service, account: account)
    }

    init(storage: any SharedTagAuthSecureStorage) {
        self.storage = storage
    }

    func load() throws -> SharedTagAuthSession? {
        guard let data = try storage.load() else { return nil }
        return try JSONDecoder().decode(SharedTagAuthSession.self, from: data)
    }

    func save(_ session: SharedTagAuthSession) throws {
        let payload = try JSONEncoder().encode(session)
        try storage.save(payload)
    }

    func clear() throws {
        try storage.clear()
    }
}

final class SharedTagExtensionAuthContextStore: @unchecked Sendable {
    private let userDefaults: UserDefaults?
    private let authUserIDKey = "shared_tag_extension_auth_user_id"

    init(suiteName: String = SharedContainer.appGroupIdentifier) {
        userDefaults = UserDefaults(suiteName: suiteName)
    }

    func loadAuthUserID() -> String? {
        guard let value = userDefaults?.string(forKey: authUserIDKey)?
            .trimmingCharacters(in: .whitespacesAndNewlines),
              !value.isEmpty else {
            return nil
        }
        return value
    }

    func update(authUserID: String?) {
        if let value = authUserID?.trimmingCharacters(in: .whitespacesAndNewlines), !value.isEmpty {
            userDefaults?.set(value, forKey: authUserIDKey)
        } else {
            userDefaults?.removeObject(forKey: authUserIDKey)
        }
    }
}

private struct KeychainSharedTagAuthSecureStorage: SharedTagAuthSecureStorage {
    private let service: String
    private let account: String

    init(service: String, account: String) {
        self.service = service
        self.account = account
    }

    func load() throws -> Data? {
        var item: CFTypeRef?
        let status = SecItemCopyMatching(baseQuery(returnData: true) as CFDictionary, &item)
        if status == errSecItemNotFound {
            return nil
        }
        guard status == errSecSuccess else {
            throw PendingInviteStoreError.keychainFailure(status)
        }
        guard let data = item as? Data else {
            throw PendingInviteStoreError.corruptPayload
        }
        return data
    }

    func save(_ data: Data) throws {
        let status = SecItemAdd(
            baseQuery(returnData: false).merging(
                [
                    kSecValueData as String: data,
                    kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
                ],
                uniquingKeysWith: { _, new in new }
            ) as CFDictionary,
            nil
        )
        if status == errSecDuplicateItem {
            let updateStatus = SecItemUpdate(
                baseQuery(returnData: false) as CFDictionary,
                [kSecValueData as String: data] as CFDictionary
            )
            guard updateStatus == errSecSuccess else {
                throw PendingInviteStoreError.keychainFailure(updateStatus)
            }
            return
        }
        guard status == errSecSuccess else {
            throw PendingInviteStoreError.keychainFailure(status)
        }
    }

    func clear() throws {
        let status = SecItemDelete(baseQuery(returnData: false) as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else {
            throw PendingInviteStoreError.keychainFailure(status)
        }
    }

    private func baseQuery(returnData: Bool) -> [String: Any] {
        var query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
        if returnData {
            query[kSecReturnData as String] = true
            query[kSecMatchLimit as String] = kSecMatchLimitOne
        }
        return query
    }
}

enum SharedTagOAuthFlow: String, Codable, Equatable, Sendable {
    case signIn
    case identityLink
}

struct SharedTagOAuthPendingState: Codable, Equatable, Sendable {
    let provider: String
    let codeVerifier: String
    let redirectTo: String
    let expiresAt: Date
    let flow: SharedTagOAuthFlow?
    let expectedAuthUserID: String?

    var isIdentityLink: Bool { flow == .identityLink }
}

final class SharedTagOAuthStateStore: @unchecked Sendable {
    private let storage: any SharedTagAuthSecureStorage
    private let nowProvider: @Sendable () -> Date

    init(
        service: String = "jp.mimac.urlsaver.shared-tag-auth",
        account: String = "oauth-pending",
        nowProvider: @Sendable @escaping () -> Date = Date.init
    ) {
        self.storage = KeychainSharedTagAuthSecureStorage(service: service, account: account)
        self.nowProvider = nowProvider
    }

    init(
        storage: any SharedTagAuthSecureStorage,
        nowProvider: @Sendable @escaping () -> Date = Date.init
    ) {
        self.storage = storage
        self.nowProvider = nowProvider
    }

    func save(_ pending: SharedTagOAuthPendingState) throws {
        if let existing = try loadPending() {
            let identityLinkIsPending = existing.isIdentityLink && existing.expiresAt > nowProvider()
            let newFlowIsIdentityLink = pending.isIdentityLink && existing.expiresAt > nowProvider()
            guard !identityLinkIsPending && !newFlowIsIdentityLink else {
                throw SharedTagCloudError.message("共有タグ認証を処理中です。先に開いている認証を完了またはキャンセルしてください。")
            }
            try storage.clear()
        }
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        try storage.save(try encoder.encode(pending))
    }

    func loadPending() throws -> SharedTagOAuthPendingState? {
        guard let data = try storage.load() else { return nil }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode(SharedTagOAuthPendingState.self, from: data)
    }

    func isExpired(_ pending: SharedTagOAuthPendingState) -> Bool {
        pending.expiresAt <= nowProvider()
    }

    func consume(provider: String, redirectTo: String) throws -> SharedTagOAuthPendingState {
        guard let pending = try loadPending() else {
            throw SharedTagCloudError.message("OAuth state is missing.")
        }
        try storage.clear()
        guard pending.provider == provider,
              pending.redirectTo == redirectTo else {
            throw SharedTagCloudError.message("OAuth state is invalid.")
        }
        guard pending.expiresAt > nowProvider() else {
            throw SharedTagCloudError.message("OAuth state expired.")
        }
        return pending
    }

    func clearIdentityLink(codeVerifier: String, expectedAuthUserID: String) throws {
        guard let pending = try loadPending(),
              pending.isIdentityLink,
              pending.codeVerifier == codeVerifier,
              pending.expectedAuthUserID == expectedAuthUserID else {
            return
        }
        try storage.clear()
    }

    func cancelIdentityLink() throws -> Bool {
        guard let pending = try loadPending(), pending.isIdentityLink else { return false }
        try storage.clear()
        return true
    }

    func clear() throws {
        try storage.clear()
    }
}

private enum SharedTagAuthRemoteResult {
    case signedIn(SharedTagAuthSession)
    case needsEmailConfirmation
}

private enum SharedTagOAuthRemoteResult {
    case signedIn(SharedTagAuthSession)
    case needsEmailConfirmation
    case identityLinked(SharedTagAuthSession, provider: String, expectedAuthUserID: String)
    case identityLinkFailure(provider: String, message: String)
}

enum SharedTagIdentityLinkResult: Equatable, Sendable {
    case success(provider: String)
    case failure(String)
}

enum SharedTagOAuthCallbackResult: Equatable, Sendable {
    case signIn(SharedTagAuthResult)
    case identityLink(SharedTagIdentityLinkResult)
}

private struct SharedTagAuthRemoteDataSource {
    private let config: SharedTagCloudConfig
    private let oauthStateStore: SharedTagOAuthStateStore
    private let urlSession: URLSession
    private static let authCallbackURL = "urlsaver://auth/callback"
    private static let oauthStateTTL: TimeInterval = 10 * 60

    init(
        config: SharedTagCloudConfig,
        oauthStateStore: SharedTagOAuthStateStore = SharedTagOAuthStateStore(),
        urlSession: URLSession = .shared
    ) {
        self.config = config
        self.oauthStateStore = oauthStateStore
        self.urlSession = urlSession
    }

    func oauthURL(provider: String, redirectTo: String) throws -> URL {
        guard config.isConfigured else {
            throw SharedTagCloudError.message("共有タグクラウドの設定がありません")
        }
        guard Self.isAllowedAuthCallback(URL(string: redirectTo)) else {
            throw SharedTagCloudError.message("OAuth redirect URL is invalid.")
        }
        let codeVerifier = Self.randomURLSafeString(byteCount: 48)
        let codeChallenge = Self.pkceCodeChallenge(for: codeVerifier)
        try oauthStateStore.save(
            SharedTagOAuthPendingState(
                provider: provider,
                codeVerifier: codeVerifier,
                redirectTo: redirectTo,
                expiresAt: Date().addingTimeInterval(Self.oauthStateTTL),
                flow: .signIn,
                expectedAuthUserID: nil
            )
        )
        let query = [
            "provider=\(Self.percentEncodedQueryValue(provider))",
            "redirect_to=\(Self.percentEncodedQueryValue(redirectTo))",
            "code_challenge=\(Self.percentEncodedQueryValue(codeChallenge))",
            "code_challenge_method=S256",
        ].joined(separator: "&")
        guard let url = URL(string: config.supabaseURL.trimmingTrailingSlashes() + "/auth/v1/authorize?\(query)") else {
            throw SharedTagCloudError.message("GoogleサインインURLを作成できませんでした")
        }
        return url
    }

    func identityLinkOAuthURL(
        provider: String,
        redirectTo: String,
        session: SharedTagAuthSession
    ) async throws -> URL {
        guard provider == "google" else {
            throw SharedTagCloudError.message("このOAuthリンク方式ではGoogleのみ利用できます")
        }
        guard config.isConfigured else {
            throw SharedTagCloudError.message("共有タグクラウドの設定がありません")
        }
        guard Self.isAllowedAuthCallback(URL(string: redirectTo)),
              !session.authUserID.isEmpty,
              !session.accessToken.isEmpty else {
            throw SharedTagCloudError.message("ログイン状態を確認できませんでした")
        }

        let codeVerifier = Self.randomURLSafeString(byteCount: 48)
        let codeChallenge = Self.pkceCodeChallenge(for: codeVerifier)
        let pending = SharedTagOAuthPendingState(
            provider: provider,
            codeVerifier: codeVerifier,
            redirectTo: redirectTo,
            expiresAt: Date().addingTimeInterval(Self.oauthStateTTL),
            flow: .identityLink,
            expectedAuthUserID: session.authUserID
        )
        try oauthStateStore.save(pending)

        do {
            let responseData = try await SharedTagRemoteRequestExecutor(
                config: config,
                urlSession: urlSession
            ).executeGET(
                path: "/auth/v1/user/identities/authorize",
                queryItems: [
                    URLQueryItem(name: "provider", value: provider),
                    URLQueryItem(name: "scopes", value: "openid email"),
                    URLQueryItem(name: "redirect_to", value: redirectTo),
                    URLQueryItem(name: "code_challenge", value: codeChallenge),
                    URLQueryItem(name: "code_challenge_method", value: "S256"),
                    URLQueryItem(name: "skip_http_redirect", value: "true"),
                ],
                bearerToken: session.accessToken
            )
            let response = try makeSharedTagCloudDecoder().decode(SupabaseOAuthLinkURLResponse.self, from: responseData)
            guard let url = URL(string: response.url),
                  url.scheme == "https",
                  url.host == "accounts.google.com" else {
                throw SharedTagCloudError.message("Googleの認証URLを確認できませんでした")
            }
            return url
        } catch {
            try? oauthStateStore.clearIdentityLink(
                codeVerifier: codeVerifier,
                expectedAuthUserID: session.authUserID
            )
            throw error
        }
    }

    func signInWithOAuthCallback(url: URL) async throws -> SharedTagOAuthRemoteResult {
        guard Self.isAllowedAuthCallback(url) else {
            throw SharedTagCloudError.message("OAuth callback URL is invalid.")
        }
        let params = callbackParameters(from: url)
        guard let storedPending = try oauthStateStore.loadPending() else {
            throw SharedTagCloudError.message("OAuth state is missing.")
        }
        let callbackProvider = params["provider"] ?? storedPending.provider
        guard callbackProvider == storedPending.provider,
              storedPending.redirectTo == Self.authCallbackURL else {
            if storedPending.isIdentityLink {
                return .identityLinkFailure(provider: storedPending.provider, message: "Google連携の認証状態を確認できませんでした")
            }
            throw SharedTagCloudError.message("OAuth state is invalid.")
        }
        guard !oauthStateStore.isExpired(storedPending) else {
            try? oauthStateStore.consume(provider: storedPending.provider, redirectTo: Self.authCallbackURL)
            if storedPending.isIdentityLink {
                return .identityLinkFailure(provider: storedPending.provider, message: "Google連携の有効期限が切れました。もう一度お試しください。")
            }
            throw SharedTagCloudError.message("OAuth state expired.")
        }
        if let error = params["error_description"] ?? params["error"], !error.isEmpty {
            try? oauthStateStore.consume(provider: storedPending.provider, redirectTo: Self.authCallbackURL)
            if storedPending.isIdentityLink {
                return .identityLinkFailure(provider: storedPending.provider, message: "Google連携がキャンセルまたは失敗しました")
            }
            throw SharedTagCloudError.message(error)
        }
        if params["access_token"]?.isEmpty == false || params["refresh_token"]?.isEmpty == false || url.fragment?.isEmpty == false {
            try? oauthStateStore.consume(provider: storedPending.provider, redirectTo: Self.authCallbackURL)
            if storedPending.isIdentityLink {
                return .identityLinkFailure(provider: storedPending.provider, message: "Google連携の応答形式を確認できませんでした")
            }
            throw SharedTagCloudError.message("OAuth token callback is not accepted.")
        }
        guard let code = params["code"], !code.isEmpty else {
            try? oauthStateStore.consume(provider: storedPending.provider, redirectTo: Self.authCallbackURL)
            if storedPending.isIdentityLink {
                return .identityLinkFailure(provider: storedPending.provider, message: "Google連携の認証コードがありません")
            }
            throw SharedTagCloudError.message("OAuth code callback is missing.")
        }
        let pending: SharedTagOAuthPendingState
        do {
            pending = try oauthStateStore.consume(
                provider: callbackProvider,
                redirectTo: Self.authCallbackURL
            )
        } catch let error as SharedTagCloudError {
            if storedPending.isIdentityLink {
                return .identityLinkFailure(provider: storedPending.provider, message: error.userMessage)
            }
            throw error
        }
        let session: SharedTagAuthSession
        do {
            let response = try await executeAuthRequest(
                path: "/auth/v1/token?grant_type=pkce",
                body: SupabasePKCEAuthRequest(authCode: code, codeVerifier: pending.codeVerifier)
            )
            session = try requireSession(from: response)
        } catch let error as SharedTagCloudError {
            if pending.isIdentityLink {
                return .identityLinkFailure(provider: pending.provider, message: error.userMessage)
            }
            throw error
        } catch {
            if pending.isIdentityLink {
                return .identityLinkFailure(provider: pending.provider, message: "Google連携に失敗しました。もう一度お試しください。")
            }
            throw error
        }
        if pending.isIdentityLink {
            guard let expectedAuthUserID = pending.expectedAuthUserID else {
                return .identityLinkFailure(provider: pending.provider, message: "連携先アカウントを確認できませんでした")
            }
            return .identityLinked(session, provider: pending.provider, expectedAuthUserID: expectedAuthUserID)
        }
        return .signedIn(session)
    }

    func signUp(email: String, password: String) async throws -> SharedTagAuthRemoteResult {
        let response = try await executeAuthRequest(
            path: authPathWithRedirect("/auth/v1/signup"),
            body: SupabasePasswordAuthRequest(email: email, password: password)
        )
        return try parseSessionResult(response)
    }

    func signIn(email: String, password: String) async throws -> SharedTagAuthRemoteResult {
        let response = try await executeAuthRequest(
            path: "/auth/v1/token?grant_type=password",
            body: SupabasePasswordAuthRequest(email: email, password: password)
        )
        return try parseSessionResult(response)
    }

    func refreshSession(refreshToken: String) async throws -> SharedTagAuthSession {
        let response = try await executeAuthRequest(
            path: "/auth/v1/token?grant_type=refresh_token",
            body: SupabaseRefreshTokenRequest(refreshToken: refreshToken)
        )
        return try requireSession(from: response)
    }

    func resendEmailConfirmation(email: String) async throws {
        _ = try await executeAuthRequest(
            path: "/auth/v1/resend",
            body: SupabaseResendRequest(
                type: "signup",
                email: email.trimmingCharacters(in: .whitespacesAndNewlines),
                options: SupabaseEmailRedirectOptions(emailRedirectTo: Self.authCallbackURL)
            )
        )
    }

    func sendPasswordRecovery(email: String) async throws {
        _ = try await executeAuthRequest(
            path: authPathWithRedirect("/auth/v1/recover"),
            body: SupabasePasswordRecoveryRequest(email: email.trimmingCharacters(in: .whitespacesAndNewlines))
        )
    }

    func signInWithAppleIDToken(idToken: String, nonce: String) async throws -> SharedTagAuthRemoteResult {
        let response = try await executeAuthRequest(
            path: "/auth/v1/token?grant_type=id_token",
            body: SupabaseIDTokenAuthRequest(provider: "apple", idToken: idToken, nonce: nonce)
        )
        return try parseSessionResult(response)
    }

    func linkAppleIdentity(idToken: String, nonce: String, session: SharedTagAuthSession) async throws -> SharedTagAuthSession {
        guard !idToken.isEmpty, !nonce.isEmpty, !session.accessToken.isEmpty else {
            throw SharedTagCloudError.message("Apple連携情報を確認できませんでした")
        }
        let response = try await executeAuthRequest(
            path: "/auth/v1/token?grant_type=id_token",
            body: SupabaseIDTokenLinkAuthRequest(
                provider: "apple",
                idToken: idToken,
                nonce: nonce,
                linkIdentity: true
            ),
            bearerToken: session.accessToken
        )
        return try requireSession(from: response)
    }

    func cancelPendingIdentityLink() throws -> Bool {
        try oauthStateStore.cancelIdentityLink()
    }

    func pendingIdentityLinkProvider() -> String? {
        guard let pending = try? oauthStateStore.loadPending(),
              pending.isIdentityLink,
              !oauthStateStore.isExpired(pending) else {
            return nil
        }
        return pending.provider
    }

    private func parseSessionResult(_ data: Data) throws -> SharedTagAuthRemoteResult {
        let response = try makeSharedTagCloudDecoder().decode(SupabaseAuthSessionResponse.self, from: data)
        if response.accessToken?.isEmpty != false || response.refreshToken?.isEmpty != false {
            return .needsEmailConfirmation
        }
        return .signedIn(try requireSession(from: data))
    }

    private func requireSession(from data: Data) throws -> SharedTagAuthSession {
        let response = try makeSharedTagCloudDecoder().decode(SupabaseAuthSessionResponse.self, from: data)
        guard
            let accessToken = response.accessToken,
            !accessToken.isEmpty,
            let user = response.user
        else {
            throw SharedTagCloudError.message("Supabase Auth response did not contain a session.")
        }
        return SharedTagAuthSession(
            authUserID: user.id,
            accessToken: accessToken,
            refreshToken: response.refreshToken,
            userEmail: user.email,
            verifiedLinkedProviders: user.verifiedLinkedProviders
        )
    }

    func fetchLinkedProviders(session: SharedTagAuthSession) async throws -> (userID: String, providers: [String]) {
        let data = try await SharedTagRemoteRequestExecutor(config: config, urlSession: urlSession)
            .executeGET(path: "/auth/v1/user", queryItems: [], bearerToken: session.accessToken)
        let user = try makeSharedTagCloudDecoder().decode(SupabaseAuthUser.self, from: data)
        guard let providers = user.verifiedLinkedProviders else {
            throw SharedTagCloudError.message("ログイン方法の確認情報がありません")
        }
        return (user.id, providers)
    }

    private func executeAuthRequest<T: Encodable>(
        path: String,
        body: T,
        bearerToken: String? = nil
    ) async throws -> Data {
        try await SharedTagRemoteRequestExecutor(config: config, urlSession: urlSession).execute(
            path: path,
            bearerToken: bearerToken,
            body: body
        )
    }

    private func authPathWithRedirect(_ path: String) -> String {
        let encodedRedirect = Self.percentEncodedQueryValue(Self.authCallbackURL)
        let separator = path.contains("?") ? "&" : "?"
        return "\(path)\(separator)redirect_to=\(encodedRedirect)"
    }

    private static func percentEncodedQueryValue(_ value: String) -> String {
        var allowed = CharacterSet.urlQueryAllowed
        allowed.remove(charactersIn: ":#[]@!$&'()*+,;=/?")
        return value.addingPercentEncoding(withAllowedCharacters: allowed) ?? value
    }

    static func isAllowedAuthCallback(_ url: URL?) -> Bool {
        guard let url else { return false }
        return url.scheme == "urlsaver" &&
            url.host == "auth" &&
            url.path == "/callback"
    }

    static func pkceCodeChallenge(for verifier: String) -> String {
        let data = Data(SHA256.hash(data: Data(verifier.utf8)))
        return data.base64URLEncodedString()
    }

    private static func randomURLSafeString(byteCount: Int) -> String {
        var bytes = [UInt8](repeating: 0, count: byteCount)
        let status = SecRandomCopyBytes(kSecRandomDefault, byteCount, &bytes)
        if status == errSecSuccess {
            return Data(bytes).base64URLEncodedString()
        }
        return UUID().uuidString.replacingOccurrences(of: "-", with: "").lowercased()
    }

    private func callbackParameters(from url: URL) -> [String: String] {
        let queryItems = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        var params = Dictionary(uniqueKeysWithValues: queryItems.map { ($0.name, $0.value ?? "") })
        if let fragment = url.fragment,
           let fragmentComponents = URLComponents(string: "urlsaver://auth/callback?\(fragment)") {
            for item in fragmentComponents.queryItems ?? [] {
                params[item.name] = item.value ?? ""
            }
        }
        return params
    }
}

private struct SharedTagSyncRemoteDataSource {
    private let config: SharedTagCloudConfig
    private let authRemoteDataSource: SharedTagAuthRemoteDataSource
    private let sessionStore: SharedTagAuthSessionStore

    init(
        config: SharedTagCloudConfig,
        authRemoteDataSource: SharedTagAuthRemoteDataSource,
        sessionStore: SharedTagAuthSessionStore
    ) {
        self.config = config
        self.authRemoteDataSource = authRemoteDataSource
        self.sessionStore = sessionStore
    }

    func pullSnapshot(session: SharedTagAuthSession) async throws -> PullSharedTagSnapshotResponse {
        let data = try await executeRPC(
            path: "/rest/v1/rpc/pull_shared_tag_snapshot",
            session: session,
            body: EmptyPayload()
        )
        let snapshot = try makeSharedTagCloudDecoder().decode(PullSharedTagSnapshotResponse.self, from: data)
        guard snapshot.normalizationVersion == sharedTagNormalizationVersion,
              snapshot.urls.allSatisfy({ $0.normalizationVersion == sharedTagNormalizationVersion }) else {
            throw SharedTagCloudError.message("Unsupported shared tag URL normalization version.")
        }
        return snapshot
    }

    func applyOperations(
        session: SharedTagAuthSession,
        operations: [SharedTagSyncOperation]
    ) async throws -> ApplySharedTagOpsResponse {
        let data = try await executeRPC(
            path: "/rest/v1/rpc/apply_shared_tag_ops",
            session: session,
            body: ApplySharedTagOpsPayload(payload: operations)
        )
        let response = try makeSharedTagCloudDecoder().decode(ApplySharedTagOpsResponse.self, from: data)
        try response.validate(expectedOperationIDs: operations.map(\.opID))
        return response
    }

    func createInvite(
        session: SharedTagAuthSession,
        remoteTagID: String,
        role: String
    ) async throws -> CreateSharedTagInviteResponse {
        let data = try await executeRPC(
            path: "/rest/v1/rpc/create_shared_tag_invite",
            session: session,
            body: CreateInvitePayload(tagID: remoteTagID, role: role)
        )
        return try makeSharedTagCloudDecoder().decode(CreateSharedTagInviteResponse.self, from: data)
    }

    func previewInvite(inviteToken: String) async throws -> PreviewSharedTagInviteResponse {
        let data = try await executeUnauthenticatedRPC(
            path: "/rest/v1/rpc/preview_shared_invite",
            body: AcceptInvitePayload(token: inviteToken)
        )
        return try makeSharedTagCloudDecoder().decode(PreviewSharedTagInviteResponse.self, from: data)
    }

    func acceptInvite(session: SharedTagAuthSession, inviteToken: String) async throws -> AcceptSharedTagInviteResponse {
        let data = try await executeRPC(
            path: "/rest/v1/rpc/accept_shared_invite",
            session: session,
            body: AcceptInvitePayload(token: inviteToken)
        )
        return try makeSharedTagCloudDecoder().decode(AcceptSharedTagInviteResponse.self, from: data)
    }

    func createGroup(session: SharedTagAuthSession, name: String) async throws -> CreateSharedTagGroupResponse {
        let data = try await executeRPC(
            path: "/rest/v1/rpc/create_shared_tag_group",
            session: session,
            body: CreateGroupPayload(name: name)
        )
        return try makeSharedTagCloudDecoder().decode(CreateSharedTagGroupResponse.self, from: data)
    }

    func createGroupInvite(
        session: SharedTagAuthSession,
        remoteGroupID: String,
        role: String
    ) async throws -> CreateSharedTagGroupInviteResponse {
        let data = try await executeRPC(
            path: "/rest/v1/rpc/create_shared_tag_group_invite",
            session: session,
            body: CreateGroupInvitePayload(groupID: remoteGroupID, role: role)
        )
        return try makeSharedTagCloudDecoder().decode(CreateSharedTagGroupInviteResponse.self, from: data)
    }

    func addTagToGroup(
        session: SharedTagAuthSession,
        remoteGroupID: String,
        remoteTagID: String
    ) async throws {
        _ = try await executeRPC(
            path: "/rest/v1/rpc/add_shared_tag_to_group",
            session: session,
            body: GroupTagPayload(groupID: remoteGroupID, tagID: remoteTagID)
        )
    }

    func removeTagFromGroup(
        session: SharedTagAuthSession,
        remoteGroupID: String,
        remoteTagID: String
    ) async throws {
        _ = try await executeRPC(
            path: "/rest/v1/rpc/remove_shared_tag_from_group",
            session: session,
            body: GroupTagPayload(groupID: remoteGroupID, tagID: remoteTagID)
        )
    }

    func renameGroup(session: SharedTagAuthSession, remoteGroupID: String, name: String) async throws {
        _ = try await executeRPC(
            path: "/rest/v1/rpc/rename_shared_tag_group",
            session: session,
            body: RenameGroupPayload(groupID: remoteGroupID, name: name)
        )
    }

    func deleteGroup(session: SharedTagAuthSession, remoteGroupID: String) async throws {
        _ = try await executeRPC(
            path: "/rest/v1/rpc/delete_shared_tag_group",
            session: session,
            body: GroupPayload(groupID: remoteGroupID)
        )
    }

    func changeGroupMemberRole(
        session: SharedTagAuthSession,
        remoteGroupID: String,
        userID: String,
        role: String
    ) async throws {
        _ = try await executeRPC(
            path: "/rest/v1/rpc/change_shared_tag_group_member_role",
            session: session,
            body: GroupMemberRolePayload(groupID: remoteGroupID, userID: userID, role: role)
        )
    }

    func transferGroupOwnership(
        session: SharedTagAuthSession,
        remoteGroupID: String,
        newOwnerUserID: String
    ) async throws {
        _ = try await executeRPC(
            path: "/rest/v1/rpc/transfer_shared_tag_group_ownership",
            session: session,
            body: GroupOwnershipPayload(groupID: remoteGroupID, newOwnerUserID: newOwnerUserID)
        )
    }

    func removeGroupMember(session: SharedTagAuthSession, remoteGroupID: String, userID: String) async throws {
        _ = try await executeRPC(
            path: "/rest/v1/rpc/remove_shared_tag_group_member",
            session: session,
            body: GroupMemberPayload(groupID: remoteGroupID, userID: userID)
        )
    }

    func listGroupInvites(
        session: SharedTagAuthSession,
        remoteGroupID: String
    ) async throws -> [RemoteSharedTagGroupInviteStatus] {
        let data = try await executeRPC(
            path: "/rest/v1/rpc/list_shared_tag_group_invites",
            session: session,
            body: GroupPayload(groupID: remoteGroupID)
        )
        return try makeSharedTagCloudDecoder().decode([RemoteSharedTagGroupInviteStatus].self, from: data)
    }

    func upsertSharedProfile(session: SharedTagAuthSession, displayName: String) async throws {
        _ = try await executeRPC(
            path: "/rest/v1/rpc/upsert_my_shared_profile",
            session: session,
            body: SharedProfilePayload(displayName: displayName)
        )
    }

    func transferOwnership(
        session: SharedTagAuthSession,
        remoteTagID: String,
        newOwnerUserID: String
    ) async throws -> TransferSharedTagOwnershipResponse {
        let data = try await executeRPC(
            path: "/rest/v1/rpc/transfer_shared_tag_ownership",
            session: session,
            body: TransferOwnershipPayload(tagID: remoteTagID, newOwnerUserID: newOwnerUserID)
        )
        return try makeSharedTagCloudDecoder().decode(TransferSharedTagOwnershipResponse.self, from: data)
    }

    func deleteAccount(session: SharedTagAuthSession) async throws {
        _ = try await executeRPC(
            path: "/rest/v1/rpc/delete_my_account",
            session: session,
            body: EmptyPayload()
        )
    }

    func deleteAccount(session: SharedTagAuthSession, requestID: String) async throws {
        _ = try await executeRPC(
            path: "/rest/v1/rpc/delete_my_account",
            session: session,
            body: AccountDeletionRequestBody(pRequestID: requestID)
        )
    }

    func createAccountDeletionRequest(
        session: SharedTagAuthSession
    ) async throws -> SharedTagAccountDeletionRequestGrant {
        let data = try await executeRPC(
            path: "/rest/v1/rpc/create_account_deletion_request",
            session: session,
            body: EmptyPayload()
        )
        return try makeSharedTagCloudDecoder().decode(SharedTagAccountDeletionRequestGrant.self, from: data)
    }

    func accountDeletionStatus(
        requestID: String,
        token: String
    ) async throws -> SharedTagAccountDeletionRemoteStatus {
        let data = try await executeUnauthenticatedRPC(
            path: "/rest/v1/rpc/get_account_deletion_status",
            body: AccountDeletionStatusBody(pRequestID: requestID, pToken: token)
        )
        return try makeSharedTagCloudDecoder().decode(SharedTagAccountDeletionRemoteStatus.self, from: data)
    }

    func setChatGptPersonalLinkSync(
        session: SharedTagAuthSession,
        enabled: Bool,
        contentFetchEnabled: Bool
    ) async throws {
        _ = try await executeRPC(
            path: "/rest/v1/rpc/set_personal_link_chatgpt_sync",
            session: session,
            body: SetPersonalLinkChatGptSyncPayload(
                enabled: enabled,
                contentFetchEnabled: contentFetchEnabled
            )
        )
    }

    func applyChatGptPersonalLinkOps(
        session: SharedTagAuthSession,
        operations: [ChatGptPersonalLinkOperation]
    ) async throws -> ChatGptPersonalLinkOpsResponse {
        let data = try await executeRPC(
            path: "/rest/v1/rpc/apply_personal_link_ops",
            session: session,
            body: ChatGptPersonalLinkOpsPayload(ops: operations)
        )
        return try makeSharedTagCloudDecoder().decode(ChatGptPersonalLinkOpsResponse.self, from: data)
    }

    private func executeUnauthenticatedRPC<T: Encodable>(
        path: String,
        body: T
    ) async throws -> Data {
        try await SharedTagRemoteRequestExecutor(config: config).execute(
            path: path,
            bearerToken: nil,
            body: body
        )
    }

    private func executeRPC<T: Encodable>(
        path: String,
        session: SharedTagAuthSession,
        body: T
    ) async throws -> Data {
        do {
            return try await SharedTagRemoteRequestExecutor(config: config).execute(
                path: path,
                bearerToken: session.accessToken,
                body: body
            )
        } catch SharedTagCloudError.httpStatus(let code, _) where code == 401 {
            guard let refreshToken = session.refreshToken, !refreshToken.isEmpty else {
                throw SharedTagCloudError.authRequired
            }
            let refreshed = try await authRemoteDataSource.refreshSession(refreshToken: refreshToken)
            try sessionStore.save(refreshed)
            return try await SharedTagRemoteRequestExecutor(config: config).execute(
                path: path,
                bearerToken: refreshed.accessToken,
                body: body
            )
        }
    }
}

private final class SharedTagNoRedirectURLSessionDelegate: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest,
        completionHandler: @escaping (URLRequest?) -> Void
    ) {
        completionHandler(nil)
    }
}

private struct SharedTagRemoteRequestExecutor {
    private let config: SharedTagCloudConfig
    private let urlSession: URLSession

    init(config: SharedTagCloudConfig, urlSession: URLSession = .shared) {
        self.config = config
        self.urlSession = urlSession
    }

    func execute<T: Encodable>(
        path: String,
        bearerToken: String?,
        body: T
    ) async throws -> Data {
        guard config.isConfigured else {
            throw SharedTagCloudError.message("Shared tag cloud is not configured.")
        }

        guard let url = URL(string: config.supabaseURL.trimmingCharacters(in: CharacterSet(charactersIn: "/")) + path) else {
            throw SharedTagCloudError.message("Supabase URL is invalid.")
        }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 30
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(config.anonKey, forHTTPHeaderField: "apikey")
        if let bearerToken {
            request.setValue("Bearer \(bearerToken)", forHTTPHeaderField: "Authorization")
        }
        request.httpBody = try makeSharedTagCloudEncoder().encode(body)

        return try await execute(request)
    }

    func executeGET(
        path: String,
        queryItems: [URLQueryItem],
        bearerToken: String
    ) async throws -> Data {
        guard config.isConfigured else {
            throw SharedTagCloudError.message("Shared tag cloud is not configured.")
        }

        let baseURL = config.supabaseURL.trimmingCharacters(in: CharacterSet(charactersIn: "/")) + path
        guard var components = URLComponents(string: baseURL) else {
            throw SharedTagCloudError.message("Supabase URL is invalid.")
        }
        components.queryItems = queryItems
        guard let url = components.url else {
            throw SharedTagCloudError.message("Supabase URL is invalid.")
        }

        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.timeoutInterval = 30
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue(config.anonKey, forHTTPHeaderField: "apikey")
        request.setValue("Bearer \(bearerToken)", forHTTPHeaderField: "Authorization")
        return try await execute(request, disallowRedirects: true)
    }

    private func execute(_ request: URLRequest, disallowRedirects: Bool = false) async throws -> Data {
        let data: Data
        let response: URLResponse
        if disallowRedirects {
            (data, response) = try await urlSession.data(
                for: request,
                delegate: SharedTagNoRedirectURLSessionDelegate()
            )
        } else {
            (data, response) = try await urlSession.data(for: request)
        }
        guard let httpResponse = response as? HTTPURLResponse else {
            throw SharedTagCloudError.message("Supabase response was invalid.")
        }
        guard (200...299).contains(httpResponse.statusCode) else {
            let message = SharedTagRemoteErrorParser.message(from: data) ?? String(data: data, encoding: .utf8) ?? ""
            throw SharedTagCloudError.httpStatus(httpResponse.statusCode, message)
        }
        return data
    }
}

private enum SharedTagRemoteErrorParser {
    static func message(from data: Data) -> String? {
        if let parsed = try? makeSharedTagCloudDecoder().decode(SupabaseAuthErrorResponse.self, from: data) {
            return parsed.message
        }
        if let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            if let message = object["message"] as? String, !message.isEmpty {
                return message
            }
            if let hint = object["hint"] as? String, !hint.isEmpty {
                return hint
            }
        }
        return nil
    }
}

enum SharedTagCloudError: Error {
    case authRequired
    case featureDisabled
    case invalidInvite
    case ownerTransferRequired
    case httpStatus(Int, String)
    case message(String)

    var userMessage: String {
        switch self {
        case .authRequired:
            return "共有タグクラウドにサインインしてください"
        case .featureDisabled:
            return "現在は利用できません"
        case .invalidInvite:
            return "招待リンクが無効か期限切れです"
        case .ownerTransferRequired:
            return "共有タグ詳細の参加者からオーナー権限を移譲してから削除してください"
        case .httpStatus(_, let message):
            return Self.normalizedUserMessage(message, fallback: "通信に失敗しました")
        case .message(let message):
            return Self.normalizedUserMessage(message, fallback: "通信に失敗しました")
        }
    }

    private static func normalizedUserMessage(_ message: String, fallback: String) -> String {
        let trimmed = message.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return fallback }
        let lowercased = trimmed.lowercased()
        if lowercased.contains("invalid_or_expired_invite")
            || lowercased.contains("invalid invite")
            || lowercased.contains("expired invite") {
            return "招待リンクが無効か期限切れです"
        }
        return trimmed
    }
}

final class EntitlementGrantCache: @unchecked Sendable {
    static let cacheTTL: TimeInterval = 7 * 24 * 60 * 60

    private let userDefaults: UserDefaults
    private let key: String
    private let invalidatedUsersKey: String
    private let encoder: JSONEncoder
    private let decoder: JSONDecoder
    private let cacheTTL: TimeInterval
    private var snapshot: Snapshot?
    private var invalidatedAuthUserIDs: Set<String> = []

    private static let processLock = NSLock()

    init(
        userDefaults: UserDefaults = .standard,
        key: String = "jp.mimac.urlsaver.entitlement_grants.last_known",
        cacheTTL: TimeInterval = EntitlementGrantCache.cacheTTL
    ) {
        self.userDefaults = userDefaults
        self.key = key
        invalidatedUsersKey = "\(key).invalidated_auth_user_ids"
        self.cacheTTL = cacheTTL
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        self.encoder = encoder
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        self.decoder = decoder
    }

    func load(authUserID: String, now: Date) -> [EntitlementGrant] {
        Self.processLock.lock()
        defer { Self.processLock.unlock() }
        refreshInvalidatedUsersLocked()
        guard !invalidatedAuthUserIDs.contains(authUserID) else { return [] }
        if let snapshot, snapshot.isValid(authUserID: authUserID, now: now, cacheTTL: cacheTTL) {
            return snapshot.grants
        }
        guard let data = userDefaults.data(forKey: key),
              let loaded = try? decoder.decode(Snapshot.self, from: data) else {
            snapshot = nil
            return []
        }
        snapshot = loaded
        return loaded.isValid(authUserID: authUserID, now: now, cacheTTL: cacheTTL) ? loaded.grants : []
    }

    @discardableResult
    func save(authUserID: String, grants: [EntitlementGrant], fetchedAt: Date) -> Bool {
        Self.processLock.lock()
        defer { Self.processLock.unlock() }
        refreshInvalidatedUsersLocked()
        guard !invalidatedAuthUserIDs.contains(authUserID) else { return false }
        let saved = Snapshot(authUserID: authUserID, fetchedAt: fetchedAt, grants: grants)
        guard let data = try? encoder.encode(saved) else { return false }
        userDefaults.set(data, forKey: key)
        snapshot = saved
        return true
    }

    func cachedSnapshot(authUserID: String?, now: Date) -> [EntitlementGrant] {
        guard let authUserID else { return [] }
        Self.processLock.lock()
        defer { Self.processLock.unlock() }
        refreshInvalidatedUsersLocked()
        guard !invalidatedAuthUserIDs.contains(authUserID) else { return [] }
        return snapshot?.isValid(authUserID: authUserID, now: now, cacheTTL: cacheTTL) == true
            ? snapshot?.grants ?? []
            : []
    }

    func clear(authUserID: String) {
        Self.processLock.lock()
        defer { Self.processLock.unlock() }
        refreshInvalidatedUsersLocked()
        invalidatedAuthUserIDs.insert(authUserID)
        if let data = try? encoder.encode(invalidatedAuthUserIDs.sorted()) {
            userDefaults.set(data, forKey: invalidatedUsersKey)
        }
        let persistedSnapshot = userDefaults.data(forKey: key)
            .flatMap { try? decoder.decode(Snapshot.self, from: $0) }
        if snapshot?.authUserID == authUserID || persistedSnapshot?.authUserID == authUserID {
            userDefaults.removeObject(forKey: key)
        }
        if snapshot?.authUserID == authUserID {
            snapshot = nil
        }
    }

    private func refreshInvalidatedUsersLocked() {
        let persisted = userDefaults.data(forKey: invalidatedUsersKey)
            .flatMap { try? decoder.decode([String].self, from: $0) }
            .map(Set.init)
            ?? []
        invalidatedAuthUserIDs.formUnion(persisted)
    }

    struct Snapshot: Codable, Equatable, Sendable {
        let authUserID: String
        let fetchedAt: Date
        let grants: [EntitlementGrant]

        func isValid(authUserID currentAuthUserID: String, now: Date, cacheTTL: TimeInterval) -> Bool {
            authUserID == currentAuthUserID && now.timeIntervalSince(fetchedAt) <= cacheTTL
        }
    }
}

private struct EntitlementGrantRemoteDataSource {
    private let config: SharedTagCloudConfig
    private let authRemoteDataSource: SharedTagAuthRemoteDataSource
    private let sessionStore: SharedTagAuthSessionStore

    init(
        config: SharedTagCloudConfig,
        authRemoteDataSource: SharedTagAuthRemoteDataSource,
        sessionStore: SharedTagAuthSessionStore
    ) {
        self.config = config
        self.authRemoteDataSource = authRemoteDataSource
        self.sessionStore = sessionStore
    }

    func fetchGrants(session: SharedTagAuthSession) async throws -> [EntitlementGrant] {
        let data = try await executeRPC(
            path: "/rest/v1/rpc/get_my_entitlement_grants",
            session: session,
            body: EmptyPayload()
        )
        return try makeSharedTagCloudDecoder()
            .decode([RemoteEntitlementGrant].self, from: data)
            .compactMap { $0.toDomain() }
    }

    func redeemPromoCode(session: SharedTagAuthSession, code: String) async throws -> [EntitlementGrant] {
        let data = try await executeRPC(
            path: "/rest/v1/rpc/redeem_promo_code",
            session: session,
            body: PromoCodeRequest(code: code)
        )
        return try decodeEntitlementGrantResponse(data)
    }

    private func decodeEntitlementGrantResponse(_ data: Data) throws -> [EntitlementGrant] {
        let decoder = makeSharedTagCloudDecoder()
        if let grants = try? decoder.decode([RemoteEntitlementGrant].self, from: data) {
            return grants.compactMap { $0.toDomain() }
        }
        return try [decoder.decode(RemoteEntitlementGrant.self, from: data)]
            .compactMap { $0.toDomain() }
    }

    private func executeRPC<T: Encodable>(
        path: String,
        session: SharedTagAuthSession,
        body: T
    ) async throws -> Data {
        do {
            return try await SharedTagRemoteRequestExecutor(config: config).execute(
                path: path,
                bearerToken: session.accessToken,
                body: body
            )
        } catch SharedTagCloudError.httpStatus(let code, _) where code == 401 {
            guard let refreshToken = session.refreshToken, !refreshToken.isEmpty else {
                throw SharedTagCloudError.authRequired
            }
            let refreshed = try await authRemoteDataSource.refreshSession(refreshToken: refreshToken)
            try sessionStore.save(refreshed)
            return try await SharedTagRemoteRequestExecutor(config: config).execute(
                path: path,
                bearerToken: refreshed.accessToken,
                body: body
            )
        }
    }
}

private struct PromoCodeRequest: Encodable {
    let code: String

    enum CodingKeys: String, CodingKey {
        case code = "p_code"
    }
}

private struct RemoteEntitlementGrant: Decodable {
    let id: String?
    let grantID: String?
    let plan: String
    let source: String
    let storePlatform: String?
    let storeTransactionID: String?
    let startsAt: String?
    let claimedAt: String?
    let expiresAt: String?
    let status: String

    enum CodingKeys: String, CodingKey {
        case id
        case grantID = "grant_id"
        case plan
        case source
        case storePlatform = "store_platform"
        case storeTransactionID = "store_transaction_id"
        case startsAt = "starts_at"
        case claimedAt = "claimed_at"
        case expiresAt = "expires_at"
        case status
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decodeIfPresent(String.self, forKey: .id)
        grantID = try container.decodeIfPresent(String.self, forKey: .grantID)
        plan = try container.decode(String.self, forKey: .plan)
        source = try container.decodeIfPresent(String.self, forKey: .source) ?? "admin_grant"
        storePlatform = try container.decodeIfPresent(String.self, forKey: .storePlatform)
        storeTransactionID = try container.decodeIfPresent(String.self, forKey: .storeTransactionID)
        startsAt = try container.decodeIfPresent(String.self, forKey: .startsAt)
        claimedAt = try container.decodeIfPresent(String.self, forKey: .claimedAt)
        expiresAt = try container.decodeIfPresent(String.self, forKey: .expiresAt)
        status = try container.decodeIfPresent(String.self, forKey: .status) ?? "active"
    }

    func toDomain() -> EntitlementGrant? {
        guard let planType = PlanType(rawValue: plan),
              let sourceType = EntitlementSource(rawValue: source),
              let grantStatus = EntitlementGrantStatus(rawValue: status),
              let sourceID = storeTransactionID ?? id ?? grantID else {
            return nil
        }
        let startDate = (startsAt ?? claimedAt).flatMap(parseSupabaseISO8601Date) ?? Date()
        let endDate = expiresAt.flatMap(parseSupabaseISO8601Date)
        return EntitlementGrant(
            planType: planType,
            source: sourceType,
            status: grantStatus,
            startsAt: startDate,
            endsAt: endDate,
            sourceID: sourceID,
            note: storePlatform
        )
    }
}

final class EntitlementService: @unchecked Sendable {
    private let sessionStore: SharedTagAuthSessionStore
    private let remoteDataSource: EntitlementGrantRemoteDataSource
    private let cache: EntitlementGrantCache
    private let accountOperationGate: SharedTagAccountOperationGate

    init(
        config: SharedTagCloudConfig,
        sessionStore: SharedTagAuthSessionStore,
        cache: EntitlementGrantCache = EntitlementGrantCache(),
        accountOperationGate: SharedTagAccountOperationGate = SharedTagAccountOperationGate()
    ) {
        self.sessionStore = sessionStore
        self.cache = cache
        self.accountOperationGate = accountOperationGate
        let authRemoteDataSource = SharedTagAuthRemoteDataSource(config: config)
        self.remoteDataSource = EntitlementGrantRemoteDataSource(
            config: config,
            authRemoteDataSource: authRemoteDataSource,
            sessionStore: sessionStore
        )
    }

    func currentEntitlements(now: Date = Date()) -> FeatureEntitlements {
        let authUserID = (try? sessionStore.load())?.authUserID
        let grants = cache.cachedSnapshot(authUserID: authUserID, now: now) +
            BuildVariantEntitlementOverrides.grants(at: now)
        return EntitlementResolver(grantsProvider: { grants }).resolve(at: now)
    }

    func clearCachedGrants(authUserID: String) {
        cache.clear(authUserID: authUserID)
    }

    @discardableResult
    func refreshForCurrentSession(now: Date = Date()) async -> FeatureEntitlements {
        guard let session = try? sessionStore.load() else {
            return EntitlementResolver(
                grantsProvider: { BuildVariantEntitlementOverrides.grants(at: now) }
            ).resolve(at: now)
        }
        let grants: [EntitlementGrant] = await accountOperationGate.withAccountOperation(
            authUserID: session.authUserID,
            blocked: []
        ) { [self] in
            await fetchOrLoadCachedGrants(session: session, now: now)
        }
        return EntitlementResolver(
            grantsProvider: { grants + BuildVariantEntitlementOverrides.grants(at: now) }
        ).resolve(at: now)
    }

    @discardableResult
    func redeemPromoCode(_ code: String, now: Date = Date()) async throws -> FeatureEntitlements {
        let trimmedCode = code.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedCode.isEmpty else {
            throw SharedTagCloudError.message("優待コードを入力してください")
        }
        guard let session = try? sessionStore.load() else {
            throw SharedTagCloudError.authRequired
        }
        return try await accountOperationGate.withThrowingAccountOperation(
            authUserID: session.authUserID
        ) { [self] in
            let remoteGrants = try await remoteDataSource.redeemPromoCode(session: session, code: trimmedCode)
            guard (try? sessionStore.load())?.authUserID == session.authUserID,
                  cache.save(authUserID: session.authUserID, grants: remoteGrants, fetchedAt: now) else {
                throw SharedTagCloudError.authRequired
            }
            return EntitlementResolver(
                grantsProvider: { remoteGrants + BuildVariantEntitlementOverrides.grants(at: now) }
            ).resolve(at: now)
        }
    }

    private func fetchOrLoadCachedGrants(session: SharedTagAuthSession, now: Date) async -> [EntitlementGrant] {
        do {
            let remoteGrants = try await remoteDataSource.fetchGrants(session: session)
            guard (try? sessionStore.load())?.authUserID == session.authUserID else {
                return []
            }
            guard cache.save(authUserID: session.authUserID, grants: remoteGrants, fetchedAt: now),
                  (try? sessionStore.load())?.authUserID == session.authUserID else {
                return []
            }
            return remoteGrants
        } catch {
            guard !(error is CancellationError),
                  (try? sessionStore.load())?.authUserID == session.authUserID else {
                return []
            }
            let cached = cache.load(authUserID: session.authUserID, now: now)
            return (try? sessionStore.load())?.authUserID == session.authUserID ? cached : []
        }
    }
}

final class SharedTagStore: @unchecked Sendable {
    private let database: SQLiteDatabase

    init(database: SQLiteDatabase) throws {
        self.database = database
        try migrateIfNeeded()
    }

    private init(unavailableDatabase: SQLiteDatabase) {
        self.database = unavailableDatabase
    }

    static func unavailable(database: SQLiteDatabase) -> SharedTagStore {
        SharedTagStore(unavailableDatabase: database)
    }

    func loadVisibleTags(authUserID: String) throws -> [SharedTagSummary] {
        try database.fetchMany(
            sql: """
            SELECT
                remote_tag_id,
                name,
                current_user_role,
                last_synced_at,
                (
                    SELECT COUNT(*)
                    FROM shared_tag_urls url
                    WHERE url.auth_user_id = shared_tags.auth_user_id
                      AND url.tag_remote_id = shared_tags.remote_tag_id
                      AND url.deleted_at IS NULL
                ) AS active_url_count
            FROM shared_tags
            WHERE auth_user_id = ?
              AND deleted_at IS NULL
            ORDER BY name COLLATE NOCASE ASC;
            """,
            binds: [sql(authUserID)]
        ) { statement in
            SharedTagSummary(
                remoteTagID: Self.textColumn(statement, index: 0) ?? "",
                name: Self.textColumn(statement, index: 1) ?? "",
                currentUserRole: Self.textColumn(statement, index: 2).flatMap(SharedTagMemberRole.init(rawValue:)),
                activeURLCount: Int(sqlite3_column_int(statement, 4)),
                lastSyncedAt: Self.dateColumn(statement, index: 3)
            )
        }
    }

    func loadVisibleGroups(authUserID: String) throws -> [SharedTagGroupSummary] {
        try database.fetchMany(
            sql: """
            SELECT
                group_row.remote_group_id,
                group_row.name,
                group_row.current_user_role,
                (
                    SELECT COUNT(*)
                    FROM shared_tag_group_tags AS group_tag
                    WHERE group_tag.auth_user_id = group_row.auth_user_id
                      AND group_tag.group_remote_id = group_row.remote_group_id
                ) AS tag_count,
                (
                    SELECT COUNT(*)
                    FROM shared_tag_group_members AS member
                    WHERE member.auth_user_id = group_row.auth_user_id
                      AND member.group_remote_id = group_row.remote_group_id
                      AND member.status = 'active'
                ) AS member_count,
                group_row.last_synced_at
            FROM shared_tag_groups
            AS group_row
            WHERE auth_user_id = ?
              AND deleted_at IS NULL
            ORDER BY name COLLATE NOCASE ASC;
            """,
            binds: [sql(authUserID)]
        ) { statement in
            SharedTagGroupSummary(
                remoteGroupID: Self.textColumn(statement, index: 0) ?? "",
                name: Self.textColumn(statement, index: 1) ?? "",
                currentUserRole: Self.textColumn(statement, index: 2).flatMap(SharedTagMemberRole.init(rawValue:)),
                tagCount: Int(sqlite3_column_int(statement, 3)),
                memberCount: Int(sqlite3_column_int(statement, 4)),
                lastSyncedAt: Self.dateColumn(statement, index: 5)
            )
        }
    }

    func loadGroupMembers(authUserID: String, remoteGroupID: String) throws -> [SharedTagGroupMemberSummary] {
        try database.fetchMany(
            sql: """
            SELECT group_remote_id, user_id, display_name, role
            FROM shared_tag_group_members
            WHERE auth_user_id = ?
              AND group_remote_id = ?
              AND status = 'active'
            ORDER BY
              CASE role
                WHEN 'owner' THEN 0
                WHEN 'editor' THEN 1
                ELSE 2
              END ASC,
              CASE WHEN user_id = ? THEN 0 ELSE 1 END ASC,
              user_id ASC;
            """,
            binds: [sql(authUserID), sql(remoteGroupID), sql(authUserID)]
        ) { statement in
            let userID = Self.textColumn(statement, index: 1) ?? ""
            return SharedTagGroupMemberSummary(
                groupID: Self.textColumn(statement, index: 0) ?? "",
                userID: userID,
                displayName: Self.textColumn(statement, index: 2),
                role: Self.textColumn(statement, index: 3).flatMap(SharedTagMemberRole.init(rawValue:)) ?? .viewer,
                isCurrentUser: userID == authUserID
            )
        }
    }

    func loadGroupTags(authUserID: String, remoteGroupID: String) throws -> [SharedTagGroupTagSummary] {
        try database.fetchMany(
            sql: """
            SELECT group_tag.group_remote_id, group_tag.tag_remote_id, tag.name, tag.current_user_role
            FROM shared_tag_group_tags AS group_tag
            INNER JOIN shared_tags AS tag
              ON tag.auth_user_id = group_tag.auth_user_id
             AND tag.remote_tag_id = group_tag.tag_remote_id
             AND tag.deleted_at IS NULL
            WHERE group_tag.auth_user_id = ?
              AND group_tag.group_remote_id = ?
            ORDER BY tag.name COLLATE NOCASE ASC;
            """,
            binds: [sql(authUserID), sql(remoteGroupID)]
        ) { statement in
            SharedTagGroupTagSummary(
                groupID: Self.textColumn(statement, index: 0) ?? "",
                remoteTagID: Self.textColumn(statement, index: 1) ?? "",
                tagName: Self.textColumn(statement, index: 2) ?? "",
                currentUserRole: Self.textColumn(statement, index: 3).flatMap(SharedTagMemberRole.init(rawValue:))
            )
        }
    }

    func loadTag(authUserID: String, remoteTagID: String) throws -> SharedTagSummary? {
        try database.fetchOne(
            sql: """
            SELECT
                remote_tag_id,
                name,
                current_user_role,
                last_synced_at,
                (
                    SELECT COUNT(*)
                    FROM shared_tag_urls url
                    WHERE url.auth_user_id = shared_tags.auth_user_id
                      AND url.tag_remote_id = shared_tags.remote_tag_id
                      AND url.deleted_at IS NULL
                ) AS active_url_count
            FROM shared_tags
            WHERE auth_user_id = ?
              AND remote_tag_id = ?
              AND deleted_at IS NULL
            LIMIT 1;
            """,
            binds: [sql(authUserID), sql(remoteTagID)]
        ) { statement in
            SharedTagSummary(
                remoteTagID: Self.textColumn(statement, index: 0) ?? "",
                name: Self.textColumn(statement, index: 1) ?? "",
                currentUserRole: Self.textColumn(statement, index: 2).flatMap(SharedTagMemberRole.init(rawValue:)),
                activeURLCount: Int(sqlite3_column_int(statement, 4)),
                lastSyncedAt: Self.dateColumn(statement, index: 3)
            )
        }
    }

    func loadVisibleTagsForEntry(authUserID: String, normalizedURL: String) throws -> [SharedTagSummary] {
        try database.fetchMany(
            sql: """
            SELECT
                shared_tags.remote_tag_id,
                shared_tags.name,
                shared_tags.current_user_role,
                shared_tags.last_synced_at,
                (
                    SELECT COUNT(*)
                    FROM shared_tag_urls all_urls
                    WHERE all_urls.auth_user_id = shared_tags.auth_user_id
                      AND all_urls.tag_remote_id = shared_tags.remote_tag_id
                      AND all_urls.deleted_at IS NULL
                ) AS active_url_count
            FROM shared_tags
            INNER JOIN shared_tag_urls
                ON shared_tag_urls.auth_user_id = shared_tags.auth_user_id
               AND shared_tag_urls.tag_remote_id = shared_tags.remote_tag_id
            WHERE shared_tags.auth_user_id = ?
              AND shared_tags.deleted_at IS NULL
              AND shared_tag_urls.deleted_at IS NULL
              AND shared_tag_urls.normalized_url = ?
            ORDER BY shared_tags.name COLLATE NOCASE ASC;
            """,
            binds: [sql(authUserID), sql(normalizedURL)]
        ) { statement in
            SharedTagSummary(
                remoteTagID: Self.textColumn(statement, index: 0) ?? "",
                name: Self.textColumn(statement, index: 1) ?? "",
                currentUserRole: Self.textColumn(statement, index: 2).flatMap(SharedTagMemberRole.init(rawValue:)),
                activeURLCount: Int(sqlite3_column_int(statement, 4)),
                lastSyncedAt: Self.dateColumn(statement, index: 3)
            )
        }
    }

    func loadVisibleTagsByNormalizedURL(
        authUserID: String,
        normalizedURLs: Set<String>
    ) throws -> [String: [SharedTagSummary]] {
        guard !normalizedURLs.isEmpty else { return [:] }
        let orderedURLs = normalizedURLs.sorted()
        let activeURLCounts = try database.fetchMany(
            sql: """
            SELECT tag_remote_id, COUNT(*)
            FROM shared_tag_urls
            WHERE auth_user_id = ?
              AND deleted_at IS NULL
            GROUP BY tag_remote_id;
            """,
            binds: [sql(authUserID)]
        ) { statement in
            (
                remoteTagID: Self.textColumn(statement, index: 0) ?? "",
                count: Int(sqlite3_column_int(statement, 1))
            )
        }
        let activeURLCountByTagID = Dictionary(
            uniqueKeysWithValues: activeURLCounts.map { ($0.remoteTagID, $0.count) }
        )
        var rows: [(normalizedURL: String, tag: SharedTagSummary)] = []
        for chunkStart in stride(from: 0, to: orderedURLs.count, by: 500) {
            let chunkEnd = min(chunkStart + 500, orderedURLs.count)
            let chunk = Array(orderedURLs[chunkStart..<chunkEnd])
            let placeholders = Array(repeating: "?", count: chunk.count).joined(separator: ", ")
            rows += try database.fetchMany(
                sql: """
                SELECT
                    shared_tag_urls.normalized_url,
                    shared_tags.remote_tag_id,
                    shared_tags.name,
                    shared_tags.current_user_role,
                    shared_tags.last_synced_at
                FROM shared_tags
                INNER JOIN shared_tag_urls
                    ON shared_tag_urls.auth_user_id = shared_tags.auth_user_id
                   AND shared_tag_urls.tag_remote_id = shared_tags.remote_tag_id
                WHERE shared_tags.auth_user_id = ?
                  AND shared_tags.deleted_at IS NULL
                  AND shared_tag_urls.deleted_at IS NULL
                  AND shared_tag_urls.normalized_url IN (\(placeholders))
                ORDER BY shared_tag_urls.normalized_url ASC, shared_tags.name COLLATE NOCASE ASC;
                """,
                binds: [sql(authUserID)] + chunk.map(sql)
            ) { statement in
                let remoteTagID = Self.textColumn(statement, index: 1) ?? ""
                return (
                    normalizedURL: Self.textColumn(statement, index: 0) ?? "",
                    tag: SharedTagSummary(
                        remoteTagID: remoteTagID,
                        name: Self.textColumn(statement, index: 2) ?? "",
                        currentUserRole: Self.textColumn(statement, index: 3).flatMap(SharedTagMemberRole.init(rawValue:)),
                        activeURLCount: activeURLCountByTagID[remoteTagID] ?? 0,
                        lastSyncedAt: Self.dateColumn(statement, index: 4)
                    )
                )
            }
        }
        var result: [String: [SharedTagSummary]] = [:]
        for row in rows {
            result[row.normalizedURL, default: []].append(row.tag)
        }
        return result
    }

    func loadEntryIDsForTag(authUserID: String, remoteTagID: String) throws -> [Int64] {
        try database.fetchMany(
            sql: """
            SELECT url_entries.id
            FROM shared_tag_urls
            INNER JOIN url_entries
                ON url_entries.normalized_url = shared_tag_urls.normalized_url
            WHERE shared_tag_urls.auth_user_id = ?
              AND shared_tag_urls.tag_remote_id = ?
              AND shared_tag_urls.deleted_at IS NULL
            ORDER BY
                CASE url_entries.record_state
                    WHEN 'ACTIVE' THEN 0
                    WHEN 'ARCHIVED' THEN 1
                    ELSE 2
                END,
                COALESCE(url_entries.archived_at, url_entries.created_at) DESC,
                url_entries.created_at DESC;
            """,
            binds: [sql(authUserID), sql(remoteTagID)]
        ) { statement in
            sqlite3_column_int64(statement, 0)
        }
    }

    func loadSharedTagURLNotificationEvents(authUserID: String) throws -> [SharedTagURLNotificationEvent] {
        try database.fetchMany(
            sql: """
            SELECT
                shared_tag_urls.tag_remote_id,
                shared_tags.name,
                shared_tag_urls.remote_url_id,
                shared_tag_urls.added_by
            FROM shared_tag_urls
            INNER JOIN shared_tags
                ON shared_tags.auth_user_id = shared_tag_urls.auth_user_id
               AND shared_tags.remote_tag_id = shared_tag_urls.tag_remote_id
            WHERE shared_tag_urls.auth_user_id = ?
              AND shared_tag_urls.deleted_at IS NULL
              AND shared_tags.deleted_at IS NULL
            ORDER BY shared_tag_urls.remote_url_id ASC;
            """,
            binds: [sql(authUserID)]
        ) { statement in
            SharedTagURLNotificationEvent(
                remoteTagID: Self.textColumn(statement, index: 0) ?? "",
                tagName: Self.textColumn(statement, index: 1) ?? "",
                remoteURLID: Self.textColumn(statement, index: 2) ?? "",
                addedBy: Self.textColumn(statement, index: 3)
            )
        }
    }

    func loadActiveMembersForTag(authUserID: String, remoteTagID: String) throws -> [SharedTagMemberSummary] {
        try database.fetchMany(
            sql: """
            SELECT
                tag_remote_id,
                user_id,
                role
            FROM shared_tag_members
            WHERE auth_user_id = ?
              AND tag_remote_id = ?
              AND status = 'active'
            ORDER BY
                CASE WHEN user_id = ? THEN 0 ELSE 1 END,
                CASE role
                    WHEN 'owner' THEN 0
                    WHEN 'editor' THEN 1
                    ELSE 2
                END,
                user_id COLLATE NOCASE ASC;
            """,
            binds: [sql(authUserID), sql(remoteTagID), sql(authUserID)]
        ) { statement in
            let userID = Self.textColumn(statement, index: 1) ?? ""
            return SharedTagMemberSummary(
                tagID: Self.textColumn(statement, index: 0) ?? "",
                userID: userID,
                role: Self.textColumn(statement, index: 2).flatMap(SharedTagMemberRole.init(rawValue:)) ?? .viewer,
                isCurrentUser: userID == authUserID
            )
        }
    }

    @discardableResult
    func applySnapshot(authUserID: String, snapshot: PullSharedTagSnapshotResponse) throws -> Bool {
        guard let incomingPulledAt = Self.parseISO8601(snapshot.pulledAt) else {
            throw SharedTagCloudError.message("共有タグの同期日時を解釈できませんでした。")
        }

        return try database.transaction {
            let lastPulledAt: Double? = try database.fetchOne(
                sql: "SELECT last_pulled_at FROM shared_tag_sync_state WHERE auth_user_id = ? LIMIT 1;",
                binds: [sql(authUserID)],
                decode: { statement in
                    sqlite3_column_type(statement, 0) == SQLITE_NULL
                        ? nil
                        : sqlite3_column_double(statement, 0)
                }
            ) ?? nil
            if let lastPulledAt,
               incomingPulledAt.timeIntervalSince1970 <= lastPulledAt {
                return false
            }

            try database.execute("DELETE FROM shared_tag_members WHERE auth_user_id = ?;", binds: [sql(authUserID)])
            try database.execute("DELETE FROM shared_tag_group_members WHERE auth_user_id = ?;", binds: [sql(authUserID)])
            try database.execute("DELETE FROM shared_tag_group_tags WHERE auth_user_id = ?;", binds: [sql(authUserID)])
            try database.execute("DELETE FROM shared_tag_groups WHERE auth_user_id = ?;", binds: [sql(authUserID)])
            try database.execute("DELETE FROM shared_tag_urls WHERE auth_user_id = ?;", binds: [sql(authUserID)])
            try database.execute("DELETE FROM shared_tags WHERE auth_user_id = ?;", binds: [sql(authUserID)])

            let activeMemberships = snapshot.members.filter { $0.status.lowercased() == "active" }
            let activeRolesByTagID = Dictionary(
                uniqueKeysWithValues: activeMemberships
                    .filter { $0.userID == authUserID }
                    .compactMap { member in
                        SharedTagMemberRole(rawValue: member.role.lowercased()).map { (member.tagID, $0) }
                    }
            )
            let deletedTagIDs = Set(snapshot.tags.compactMap { $0.deletedAt == nil ? nil : $0.id })

            for tag in snapshot.tags {
                let currentUserRole = activeRolesByTagID[tag.id]?.rawValue
                try database.execute(
                    """
                    INSERT INTO shared_tags (
                        auth_user_id,
                        remote_tag_id,
                        name,
                        current_user_role,
                        deleted_at,
                        last_synced_at
                    ) VALUES (?, ?, ?, ?, ?, ?);
                    """,
                    binds: [
                        sql(authUserID),
                        sql(tag.id),
                        sql(tag.name),
                        sql(currentUserRole),
                        sql(Self.parseISO8601(tag.deletedAt)?.timeIntervalSince1970),
                        sql(Self.parseISO8601(snapshot.pulledAt)?.timeIntervalSince1970),
                    ]
                )
            }

            for member in snapshot.members {
                try database.execute(
                    """
                    INSERT INTO shared_tag_members (
                        auth_user_id,
                        tag_remote_id,
                        user_id,
                        role,
                        status,
                        created_at,
                        updated_at
                    ) VALUES (?, ?, ?, ?, ?, ?, ?);
                    """,
                    binds: [
                        sql(authUserID),
                        sql(member.tagID),
                        sql(member.userID),
                        sql(member.role.lowercased()),
                        sql(member.status.lowercased()),
                        sql(Self.parseISO8601(member.createdAt)?.timeIntervalSince1970),
                        sql(Self.parseISO8601(member.updatedAt)?.timeIntervalSince1970),
                    ]
                )
            }

            let groupRolesByID = Dictionary(
                uniqueKeysWithValues: snapshot.groupMembers
                    .filter { $0.userID == authUserID && $0.status.lowercased() == "active" }
                    .compactMap { member in
                        SharedTagMemberRole(rawValue: member.role.lowercased()).map { (member.groupID, $0.rawValue) }
                    }
            )

            for group in snapshot.groups {
                try database.execute(
                    """
                    INSERT INTO shared_tag_groups (
                        auth_user_id,
                        remote_group_id,
                        name,
                        current_user_role,
                        deleted_at,
                        last_synced_at
                    ) VALUES (?, ?, ?, ?, ?, ?);
                    """,
                    binds: [
                        sql(authUserID),
                        sql(group.id),
                        sql(group.name),
                        sql(groupRolesByID[group.id]),
                        sql(Self.parseISO8601(group.deletedAt)?.timeIntervalSince1970),
                        sql(Self.parseISO8601(snapshot.pulledAt)?.timeIntervalSince1970),
                    ]
                )
            }

            for member in snapshot.groupMembers {
                try database.execute(
                    """
                    INSERT INTO shared_tag_group_members (
                        auth_user_id,
                        group_remote_id,
                        user_id,
                        display_name,
                        role,
                        status,
                        created_at,
                        updated_at
                    ) VALUES (?, ?, ?, ?, ?, ?, ?, ?);
                    """,
                    binds: [
                        sql(authUserID),
                        sql(member.groupID),
                        sql(member.userID),
                        sql(member.displayName),
                        sql(member.role.lowercased()),
                        sql(member.status.lowercased()),
                        sql(Self.parseISO8601(member.createdAt)?.timeIntervalSince1970),
                        sql(Self.parseISO8601(member.updatedAt)?.timeIntervalSince1970),
                    ]
                )
            }

            for groupTag in snapshot.groupTags {
                try database.execute(
                    """
                    INSERT INTO shared_tag_group_tags (
                        auth_user_id,
                        group_remote_id,
                        tag_remote_id,
                        added_by,
                        created_at
                    ) VALUES (?, ?, ?, ?, ?);
                    """,
                    binds: [
                        sql(authUserID),
                        sql(groupTag.groupID),
                        sql(groupTag.tagID),
                        sql(groupTag.addedBy),
                        sql(Self.parseISO8601(groupTag.createdAt)?.timeIntervalSince1970),
                    ]
                )
            }

            let activeURLs = snapshot.urls.filter { remoteURL in
                remoteURL.deletedAt == nil && !deletedTagIDs.contains(remoteURL.tagID)
            }

            for remoteURL in snapshot.urls {
                try database.execute(
                    """
                    INSERT INTO shared_tag_urls (
                        auth_user_id,
                        tag_remote_id,
                        remote_url_id,
                        normalized_url,
                        raw_url,
                        added_by,
                        deleted_at
                    ) VALUES (?, ?, ?, ?, ?, ?, ?);
                    """,
                    binds: [
                        sql(authUserID),
                        sql(remoteURL.tagID),
                        sql(remoteURL.id),
                        sql(remoteURL.normalizedURL),
                        sql(remoteURL.rawURL),
                        sql(remoteURL.addedBy),
                        sql(Self.parseISO8601(remoteURL.deletedAt)?.timeIntervalSince1970),
                    ]
                )
            }

            let grouped = Dictionary(grouping: activeURLs, by: \.normalizedURL)
            for (normalizedURL, urls) in grouped {
                guard let sample = urls.first else { continue }
                _ = try ensureEntry(rawURL: sample.rawURL, normalizedURL: normalizedURL)
            }

            try recomputeSharedReferenceCounts()

            try database.execute(
                "DELETE FROM url_entries WHERE local_provenance_count = 0 AND shared_reference_count = 0;",
                binds: []
            )

            try database.execute(
                """
                INSERT INTO shared_tag_sync_state (auth_user_id, last_pulled_at, last_error_message)
                VALUES (?, ?, NULL)
                ON CONFLICT(auth_user_id) DO UPDATE SET
                    last_pulled_at = excluded.last_pulled_at,
                    last_error_message = NULL;
                """,
                binds: [
                    sql(authUserID),
                    sql(Self.parseISO8601(snapshot.pulledAt)?.timeIntervalSince1970),
                ]
            )
            return true
        }
    }

    func clearLocalSharedState() throws {
        try database.transaction {
            try database.execute("DELETE FROM shared_tag_members;", binds: [])
            try database.execute("DELETE FROM shared_tag_group_members;", binds: [])
            try database.execute("DELETE FROM shared_tag_group_tags;", binds: [])
            try database.execute("DELETE FROM shared_tag_groups;", binds: [])
            try database.execute("DELETE FROM shared_tag_urls;", binds: [])
            try database.execute("DELETE FROM shared_tags;", binds: [])
            try database.execute("DELETE FROM shared_tag_sync_state;", binds: [])
            try database.execute("UPDATE url_entries SET shared_reference_count = 0 WHERE shared_reference_count != 0;", binds: [])
            try database.execute("DELETE FROM url_entries WHERE local_provenance_count = 0 AND shared_reference_count = 0;", binds: [])
        }
    }

    func clearLocalSharedState(authUserID: String) throws {
        let normalizedAuthUserID = authUserID.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !normalizedAuthUserID.isEmpty else {
            throw SharedTagCloudError.message("削除対象のアカウント識別子がありません")
        }
        try database.transaction {
            let binds = [sql(normalizedAuthUserID)]
            try database.execute("DELETE FROM shared_tag_members WHERE auth_user_id = ?;", binds: binds)
            try database.execute("DELETE FROM shared_tag_group_members WHERE auth_user_id = ?;", binds: binds)
            try database.execute("DELETE FROM shared_tag_group_tags WHERE auth_user_id = ?;", binds: binds)
            try database.execute("DELETE FROM shared_tag_groups WHERE auth_user_id = ?;", binds: binds)
            try database.execute("DELETE FROM shared_tag_urls WHERE auth_user_id = ?;", binds: binds)
            try database.execute("DELETE FROM shared_tags WHERE auth_user_id = ?;", binds: binds)
            try database.execute("DELETE FROM shared_tag_sync_state WHERE auth_user_id = ?;", binds: binds)
            try recomputeSharedReferenceCounts()
            try database.execute(
                "DELETE FROM url_entries WHERE local_provenance_count = 0 AND shared_reference_count = 0;",
                binds: []
            )
        }
    }

    private func recomputeSharedReferenceCounts() throws {
        try database.execute(
            """
            UPDATE url_entries
            SET shared_reference_count = (
                SELECT COUNT(*)
                FROM shared_tag_urls AS shared_url
                INNER JOIN shared_tags AS shared_tag
                    ON shared_tag.auth_user_id = shared_url.auth_user_id
                   AND shared_tag.remote_tag_id = shared_url.tag_remote_id
                WHERE shared_url.normalized_url = url_entries.normalized_url
                  AND shared_url.deleted_at IS NULL
                  AND shared_tag.deleted_at IS NULL
            );
            """,
            binds: []
        )
    }

    private func ensureEntry(rawURL: String, normalizedURL: String) throws -> Int64 {
        if let existingID = try database.fetchOne(
            sql: "SELECT id FROM url_entries WHERE normalized_url = ? LIMIT 1;",
            binds: [sql(normalizedURL)],
            decode: { statement in sqlite3_column_int64(statement, 0) }
        ) {
            return existingID
        }

        let parsed = URLRules.parseURL(rawURL) ?? URLRules.parseURL(normalizedURL)
        guard let parsed else {
            throw SharedTagCloudError.message("共有URLを解析できませんでした。")
        }
        let now = Date().timeIntervalSince1970
        return try database.insert(
            """
            INSERT INTO url_entries (
                original_url,
                normalized_url,
                display_url,
                open_url,
                normalized_host,
                raw_source_host,
                service_type,
                content_context,
                metadata_state,
                metadata_requested_at,
                record_state,
                local_provenance_count,
                shared_reference_count,
                created_at,
                updated_at
            ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, 'PENDING', ?, 'ACTIVE', 0, 0, ?, ?);
            """,
            binds: [
                sql(rawURL),
                sql(parsed.normalizedURL),
                sql(parsed.displayURL),
                sql(parsed.openURL),
                sql(parsed.normalizedHost),
                sql(parsed.rawSourceHost),
                sql(parsed.serviceType.rawValue),
                sql(parsed.contentContext.rawValue),
                sql(now),
                sql(now),
                sql(now),
            ]
        )
    }

    private func migrateIfNeeded() throws {
        try database.executeBatch(
            """
            CREATE TABLE IF NOT EXISTS shared_tags (
                auth_user_id TEXT NOT NULL,
                remote_tag_id TEXT NOT NULL,
                name TEXT NOT NULL,
                current_user_role TEXT,
                deleted_at REAL,
                last_synced_at REAL,
                PRIMARY KEY (auth_user_id, remote_tag_id)
            );
            CREATE TABLE IF NOT EXISTS shared_tag_members (
                auth_user_id TEXT NOT NULL,
                tag_remote_id TEXT NOT NULL,
                user_id TEXT NOT NULL,
                display_name TEXT,
                role TEXT NOT NULL,
                status TEXT NOT NULL,
                created_at REAL NOT NULL,
                updated_at REAL NOT NULL,
                PRIMARY KEY (auth_user_id, tag_remote_id, user_id)
            );
            CREATE TABLE IF NOT EXISTS shared_tag_groups (
                auth_user_id TEXT NOT NULL,
                remote_group_id TEXT NOT NULL,
                name TEXT NOT NULL,
                current_user_role TEXT,
                deleted_at REAL,
                last_synced_at REAL,
                PRIMARY KEY (auth_user_id, remote_group_id)
            );
            CREATE TABLE IF NOT EXISTS shared_tag_group_members (
                auth_user_id TEXT NOT NULL,
                group_remote_id TEXT NOT NULL,
                user_id TEXT NOT NULL,
                display_name TEXT,
                role TEXT NOT NULL,
                status TEXT NOT NULL,
                created_at REAL NOT NULL,
                updated_at REAL NOT NULL,
                PRIMARY KEY (auth_user_id, group_remote_id, user_id)
            );
            CREATE TABLE IF NOT EXISTS shared_tag_group_tags (
                auth_user_id TEXT NOT NULL,
                group_remote_id TEXT NOT NULL,
                tag_remote_id TEXT NOT NULL,
                added_by TEXT NOT NULL,
                created_at REAL NOT NULL,
                PRIMARY KEY (auth_user_id, group_remote_id, tag_remote_id)
            );
            CREATE TABLE IF NOT EXISTS shared_tag_urls (
                auth_user_id TEXT NOT NULL,
                tag_remote_id TEXT NOT NULL,
                remote_url_id TEXT NOT NULL,
                normalized_url TEXT NOT NULL,
                raw_url TEXT NOT NULL,
                added_by TEXT,
                deleted_at REAL,
                PRIMARY KEY (auth_user_id, tag_remote_id, remote_url_id)
            );
            CREATE TABLE IF NOT EXISTS shared_tag_sync_state (
                auth_user_id TEXT PRIMARY KEY,
                last_pulled_at REAL,
                last_error_message TEXT
            );
            CREATE INDEX IF NOT EXISTS idx_shared_tags_visible ON shared_tags(auth_user_id, deleted_at, name);
            CREATE INDEX IF NOT EXISTS idx_shared_tag_groups_visible ON shared_tag_groups(auth_user_id, deleted_at, name);
            CREATE INDEX IF NOT EXISTS idx_shared_tag_urls_lookup ON shared_tag_urls(auth_user_id, normalized_url, deleted_at);
            """
        )
        try database.addColumnIfMissing(
            table: "shared_tag_urls",
            column: "added_by",
            definition: "added_by TEXT"
        )
        try database.addColumnIfMissing(
            table: "shared_tag_members",
            column: "display_name",
            definition: "display_name TEXT"
        )
        try database.addColumnIfMissing(
            table: "shared_tag_group_members",
            column: "display_name",
            definition: "display_name TEXT"
        )
    }

    static func parseISO8601(_ value: String?) -> Date? {
        guard let value, !value.isEmpty else { return nil }
        let fractional = ISO8601DateFormatter()
        fractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let parsed = fractional.date(from: value) {
            return parsed
        }
        let fallback = ISO8601DateFormatter()
        fallback.formatOptions = [.withInternetDateTime]
        return fallback.date(from: value)
    }

    private static func textColumn(_ statement: OpaquePointer?, index: Int32) -> String? {
        guard sqlite3_column_type(statement, index) != SQLITE_NULL,
              let value = sqlite3_column_text(statement, index) else {
            return nil
        }
        return String(cString: value)
    }

    private static func dateColumn(_ statement: OpaquePointer?, index: Int32) -> Date? {
        guard sqlite3_column_type(statement, index) != SQLITE_NULL else { return nil }
        return Date(timeIntervalSince1970: sqlite3_column_double(statement, index))
    }
}

protocol SharedTagAccountLocalCleanupStateStore: Sendable {
    func load() -> SharedTagAccountLocalCleanupState?
    func save(_ state: SharedTagAccountLocalCleanupState)
    func clear()
}

protocol SharedTagAccountDeletionRequestStore: Sendable {
    func load() -> SharedTagAccountDeletionRequestRecord?
    func save(_ record: SharedTagAccountDeletionRequestRecord) throws
    func clear() throws
}

final class UserDefaultsSharedTagAccountDeletionRequestStore: @unchecked Sendable, SharedTagAccountDeletionRequestStore {
    private let userDefaults: UserDefaults
    private let recordKey: String
    private let lock = NSLock()
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()

    init(
        userDefaults: UserDefaults = .standard,
        key: String = "jp.mimac.urlsaver.shared_tag.account_deletion_request.v1"
    ) {
        self.userDefaults = userDefaults
        self.recordKey = key
    }

    func load() -> SharedTagAccountDeletionRequestRecord? {
        lock.lock()
        defer { lock.unlock() }
        guard let data = userDefaults.data(forKey: recordKey) else { return nil }
        // A corrupt blob cannot prove anything about the remote state; report no
        // record and keep the data untouched so deletion falls back to the
        // fail-closed session-based paths.
        return try? decoder.decode(SharedTagAccountDeletionRequestRecord.self, from: data)
    }

    func save(_ record: SharedTagAccountDeletionRequestRecord) throws {
        let data = try encoder.encode(record)
        lock.lock()
        defer { lock.unlock() }
        userDefaults.set(data, forKey: recordKey)
    }

    func clear() throws {
        lock.lock()
        defer { lock.unlock() }
        userDefaults.removeObject(forKey: recordKey)
    }
}

final class UserDefaultsSharedTagAccountLocalCleanupStateStore: @unchecked Sendable, SharedTagAccountLocalCleanupStateStore {
    private let userDefaults: UserDefaults
    private let stateBlobKey: String
    private let legacyMarkerKey: String
    private let legacyAuthUserIDKey: String
    private let legacyAiDataCleanupPendingKey: String
    private let legacySignOutCleanupPendingKey: String
    private let legacySyncCancellationCleanupPendingKey: String
    private let legacySharedDataCleanupPendingKey: String
    private let legacyPendingInviteCleanupPendingKey: String
    private let legacyEntitlementCleanupPendingKey: String
    private let lock = NSLock()
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()

    init(
        userDefaults: UserDefaults = .standard,
        keyPrefix: String = "jp.mimac.urlsaver.shared_tag.account_local_cleanup"
    ) {
        self.userDefaults = userDefaults
        stateBlobKey = "\(keyPrefix).state.v2"
        legacyMarkerKey = "\(keyPrefix).pending"
        legacyAuthUserIDKey = "\(keyPrefix).auth_user_id"
        legacyAiDataCleanupPendingKey = "\(keyPrefix).ai_data_pending"
        legacySignOutCleanupPendingKey = "\(keyPrefix).sign_out_pending"
        legacySyncCancellationCleanupPendingKey = "\(keyPrefix).sync_cancellation_pending"
        legacySharedDataCleanupPendingKey = "\(keyPrefix).shared_data_pending"
        legacyPendingInviteCleanupPendingKey = "\(keyPrefix).pending_invite_pending"
        legacyEntitlementCleanupPendingKey = "\(keyPrefix).entitlement_pending"
    }

    func load() -> SharedTagAccountLocalCleanupState? {
        lock.lock()
        defer { lock.unlock() }
        if let blob = userDefaults.data(forKey: stateBlobKey) {
            guard let decoded = try? decoder.decode(SharedTagAccountLocalCleanupState.self, from: blob) else {
                persistLocked(Self.corruptFailClosedState)
                return Self.corruptFailClosedState
            }
            let state = normalized(decoded)
            return state.requiresCleanup ? state : nil
        }
        guard hasAnyLegacyState else { return nil }

        // Old versions wrote each stage independently. Missing stage keys may be a torn write,
        // so migration keeps every account-owned stage pending. The global pending invite has no
        // authenticated owner and is deliberately preserved instead of being deleted here.
        let migrated = normalized(
            SharedTagAccountLocalCleanupState(
                authUserID: userDefaults.string(forKey: legacyAuthUserIDKey),
                aiDataCleanupPending: legacyPending(legacyAiDataCleanupPendingKey),
                signOutCleanupPending: legacyPending(legacySignOutCleanupPendingKey),
                syncCancellationCleanupPending: legacyPending(legacySyncCancellationCleanupPendingKey),
                sharedDataCleanupPending: legacyPending(legacySharedDataCleanupPendingKey),
                pendingInviteCleanupPending: false,
                entitlementCleanupPending: legacyPending(legacyEntitlementCleanupPendingKey),
                personalLinkSettingsCleanupPending: true
            )
        )
        persistLocked(migrated)
        return migrated
    }

    func save(_ state: SharedTagAccountLocalCleanupState) {
        lock.lock()
        defer { lock.unlock() }
        let state = normalized(state)
        guard state.requiresCleanup else {
            clearLocked()
            return
        }
        persistLocked(state)
    }

    func clear() {
        lock.lock()
        defer { lock.unlock() }
        clearLocked()
    }

    private func normalized(_ state: SharedTagAccountLocalCleanupState) -> SharedTagAccountLocalCleanupState {
        var state = state
        state.authUserID = state.authUserID?
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .nonEmpty
        state.pendingInviteCleanupPending = false
        return state
    }

    private func legacyPending(_ key: String) -> Bool {
        userDefaults.object(forKey: key) == nil || userDefaults.bool(forKey: key)
    }

    private var hasAnyLegacyState: Bool {
        [
            legacyMarkerKey,
            legacyAuthUserIDKey,
            legacyAiDataCleanupPendingKey,
            legacySignOutCleanupPendingKey,
            legacySyncCancellationCleanupPendingKey,
            legacySharedDataCleanupPendingKey,
            legacyPendingInviteCleanupPendingKey,
            legacyEntitlementCleanupPendingKey,
        ].contains { userDefaults.object(forKey: $0) != nil }
    }

    private func persistLocked(_ state: SharedTagAccountLocalCleanupState) {
        if let data = try? encoder.encode(state) {
            userDefaults.set(data, forKey: stateBlobKey)
        } else {
            // The state currently contains only Codable scalar fields. Should encoding ever fail,
            // retain an explicit corrupt marker so a restart fails closed instead of losing cleanup.
            userDefaults.set(Data([0]), forKey: stateBlobKey)
        }
        clearLegacyLocked()
    }

    private func clearLocked() {
        userDefaults.removeObject(forKey: stateBlobKey)
        clearLegacyLocked()
    }

    private func clearLegacyLocked() {
        userDefaults.removeObject(forKey: legacyMarkerKey)
        userDefaults.removeObject(forKey: legacyAuthUserIDKey)
        userDefaults.removeObject(forKey: legacyAiDataCleanupPendingKey)
        userDefaults.removeObject(forKey: legacySignOutCleanupPendingKey)
        userDefaults.removeObject(forKey: legacySyncCancellationCleanupPendingKey)
        userDefaults.removeObject(forKey: legacySharedDataCleanupPendingKey)
        userDefaults.removeObject(forKey: legacyPendingInviteCleanupPendingKey)
        userDefaults.removeObject(forKey: legacyEntitlementCleanupPendingKey)
    }

    private static let corruptFailClosedState = SharedTagAccountLocalCleanupState(
        authUserID: nil,
        aiDataCleanupPending: true,
        signOutCleanupPending: true,
        syncCancellationCleanupPending: true,
        sharedDataCleanupPending: true,
        pendingInviteCleanupPending: false,
        entitlementCleanupPending: true,
        personalLinkSettingsCleanupPending: true
    )
}

private actor SharedTagAsyncMutex {
    private var isLocked = false
    private var waiters: [CheckedContinuation<Void, Never>] = []

    func acquire() async {
        if !isLocked {
            isLocked = true
            return
        }
        await withCheckedContinuation { continuation in
            waiters.append(continuation)
        }
    }

    func release() {
        if waiters.isEmpty {
            isLocked = false
        } else {
            waiters.removeFirst().resume()
        }
    }
}

final class SharedTagAccountOperationGate: @unchecked Sendable {
    private let mutex = SharedTagAsyncMutex()
    private let cleanupStateStore: (any SharedTagAccountLocalCleanupStateStore)?
    private let deletedUsersLock = NSLock()
    private var deletedAuthUserIDs: Set<String> = []

    init(cleanupStateStore: (any SharedTagAccountLocalCleanupStateStore)? = nil) {
        self.cleanupStateStore = cleanupStateStore
    }

    func withAccountOperation<T: Sendable>(
        authUserID: String?,
        blocked: T,
        operation: @escaping @Sendable () async -> T
    ) async -> T {
        await mutex.acquire()
        if isBlocked(authUserID: authUserID) {
            await mutex.release()
            return blocked
        }
        let result = await operation()
        await mutex.release()
        return result
    }

    func withThrowingAccountOperation<T: Sendable>(
        authUserID: String?,
        operation: @escaping @Sendable () async throws -> T
    ) async throws -> T {
        await mutex.acquire()
        if isBlocked(authUserID: authUserID) {
            await mutex.release()
            throw SharedTagCloudError.authRequired
        }
        do {
            let result = try await operation()
            await mutex.release()
            return result
        } catch {
            await mutex.release()
            throw error
        }
    }

    func withExclusiveOperation<T: Sendable>(
        operation: @escaping @Sendable () async -> T
    ) async -> T {
        await mutex.acquire()
        let result = await operation()
        await mutex.release()
        return result
    }

    func withThrowingExclusiveOperation<T: Sendable>(
        operation: @escaping @Sendable () async throws -> T
    ) async throws -> T {
        await mutex.acquire()
        do {
            let result = try await operation()
            await mutex.release()
            return result
        } catch {
            await mutex.release()
            throw error
        }
    }

    func markRemoteAccountDeleted(authUserID: String) {
        let normalized = authUserID.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !normalized.isEmpty else { return }
        deletedUsersLock.lock()
        deletedAuthUserIDs.insert(normalized)
        deletedUsersLock.unlock()
    }

    private func isBlocked(authUserID: String?) -> Bool {
        guard let normalized = authUserID?
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .nonEmpty else { return false }
        deletedUsersLock.lock()
        let deleted = deletedAuthUserIDs.contains(normalized)
        deletedUsersLock.unlock()
        if deleted { return true }
        guard let state = cleanupStateStore?.load(), state.requiresCleanup else { return false }
        guard let pendingUserID = state.authUserID?.trimmingCharacters(in: .whitespacesAndNewlines).nonEmpty else {
            return true
        }
        return pendingUserID == normalized
    }
}

struct ChatGptPersonalLinkLocalSettings: Codable, Equatable, Sendable {
    var enabled = false
    var contentFetchEnabled = false
    var lastSyncedAt: Date?
    var lastErrorMessage: String?
}

protocol ChatGptPersonalLinkSettingsStore: Sendable {
    func snapshot(authUserID: String?) -> ChatGptPersonalLinkLocalSettings
    func setEnabled(authUserID: String, enabled: Bool)
    func markSyncSuccess(authUserID: String, at date: Date)
    func markSyncFailure(authUserID: String, message: String)
    func clear(authUserID: String)
}

final class UserDefaultsChatGptPersonalLinkSettingsStore: @unchecked Sendable, ChatGptPersonalLinkSettingsStore {
    private let userDefaults: UserDefaults
    private let keyPrefix: String
    private let lock = NSLock()
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()

    init(
        userDefaults: UserDefaults = .standard,
        keyPrefix: String = "chatgpt_personal_link_sync.account"
    ) {
        self.userDefaults = userDefaults
        self.keyPrefix = keyPrefix
        encoder.dateEncodingStrategy = .iso8601
        decoder.dateDecodingStrategy = .iso8601
    }

    func snapshot(authUserID: String?) -> ChatGptPersonalLinkLocalSettings {
        guard let key = scopedKey(authUserID: authUserID) else { return ChatGptPersonalLinkLocalSettings() }
        lock.lock()
        defer { lock.unlock() }
        guard let data = userDefaults.data(forKey: key),
              let settings = try? decoder.decode(ChatGptPersonalLinkLocalSettings.self, from: data) else {
            // Legacy ownerless keys are intentionally ignored so another account never inherits them.
            return ChatGptPersonalLinkLocalSettings()
        }
        return settings
    }

    func setEnabled(authUserID: String, enabled: Bool) {
        mutate(authUserID: authUserID) { settings in
            settings.enabled = enabled
            settings.contentFetchEnabled = false
            settings.lastErrorMessage = nil
        }
    }

    func markSyncSuccess(authUserID: String, at date: Date) {
        mutate(authUserID: authUserID) { settings in
            settings.lastSyncedAt = date
            settings.lastErrorMessage = nil
        }
    }

    func markSyncFailure(authUserID: String, message: String) {
        mutate(authUserID: authUserID) { settings in
            settings.lastErrorMessage = String(message.prefix(240))
        }
    }

    func clear(authUserID: String) {
        guard let key = scopedKey(authUserID: authUserID) else { return }
        lock.lock()
        userDefaults.removeObject(forKey: key)
        lock.unlock()
    }

    private func mutate(authUserID: String, mutation: (inout ChatGptPersonalLinkLocalSettings) -> Void) {
        guard let key = scopedKey(authUserID: authUserID) else { return }
        lock.lock()
        defer { lock.unlock() }
        var settings = userDefaults.data(forKey: key)
            .flatMap { try? decoder.decode(ChatGptPersonalLinkLocalSettings.self, from: $0) }
            ?? ChatGptPersonalLinkLocalSettings()
        mutation(&settings)
        if let data = try? encoder.encode(settings) {
            userDefaults.set(data, forKey: key)
        }
    }

    private func scopedKey(authUserID: String?) -> String? {
        guard let normalized = authUserID?
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .nonEmpty else { return nil }
        let digest = SHA256.hash(data: Data(normalized.utf8))
            .map { String(format: "%02x", $0) }
            .joined()
        return "\(keyPrefix).\(digest)"
    }
}

private actor SharedTagSyncFlight {
    private var task: Task<Bool, Never>?
    private var generation: UInt64 = 0

    func run(operation: @escaping @Sendable () async -> Bool) async -> Bool {
        if let task {
            return await task.value
        }

        generation &+= 1
        let currentGeneration = generation
        let task = Task { await operation() }
        self.task = task
        let result = await task.value
        if generation == currentGeneration {
            self.task = nil
        }
        return result
    }

    func cancelAndWait() async {
        guard let task else { return }
        let currentGeneration = generation
        task.cancel()
        _ = await task.value
        if generation == currentGeneration {
            self.task = nil
        }
    }
}

final class SharedTagCloudService: @unchecked Sendable {
    let config: SharedTagCloudConfig
    private let sessionStore: SharedTagAuthSessionStore
    private let authRemoteDataSource: SharedTagAuthRemoteDataSource
    private let syncRemoteDataSource: SharedTagSyncRemoteDataSource
    private let store: SharedTagStore
    private let repository: URLRepository
    private let clearLocalAiData: @Sendable () throws -> Void
    private let clearSharedTagData: @Sendable (String) throws -> Void
    private let clearEntitlementCache: @Sendable (String) throws -> Void
    private let clearPersonalLinkSettings: @Sendable (String) throws -> Void
    private let cancelInFlightSyncOverride: (@Sendable () async throws -> Void)?
    private let localCleanupStateStore: any SharedTagAccountLocalCleanupStateStore
    private let deletionRequestStore: any SharedTagAccountDeletionRequestStore
    private let personalLinkSettingsStore: any ChatGptPersonalLinkSettingsStore
    private let accountOperationGate: SharedTagAccountOperationGate
    private let syncFlight = SharedTagSyncFlight()

    init(
        config: SharedTagCloudConfig,
        sessionStore: SharedTagAuthSessionStore,
        store: SharedTagStore,
        repository: URLRepository,
        clearLocalAiData: (@Sendable () throws -> Void)? = nil,
        clearSharedTagData: (@Sendable (String) throws -> Void)? = nil,
        clearEntitlementCache: (@Sendable (String) throws -> Void)? = nil,
        clearPersonalLinkSettings: (@Sendable (String) throws -> Void)? = nil,
        cancelInFlightSync: (@Sendable () async throws -> Void)? = nil,
        cleanupStateStore: (any SharedTagAccountLocalCleanupStateStore)? = nil,
        deletionRequestStore: (any SharedTagAccountDeletionRequestStore)? = nil,
        personalLinkSettingsStore: (any ChatGptPersonalLinkSettingsStore)? = nil,
        accountOperationGate: SharedTagAccountOperationGate? = nil,
        oauthStateStore: SharedTagOAuthStateStore? = nil,
        authURLSession: URLSession = .shared
    ) {
        self.config = config
        self.sessionStore = sessionStore
        self.store = store
        self.repository = repository
        self.clearLocalAiData = clearLocalAiData ?? {
            try repository.clearLocalAiData()
        }
        self.clearSharedTagData = clearSharedTagData ?? { authUserID in
            try store.clearLocalSharedState(authUserID: authUserID)
        }
        let fallbackEntitlementCache = EntitlementGrantCache()
        self.clearEntitlementCache = clearEntitlementCache ?? { authUserID in
            fallbackEntitlementCache.clear(authUserID: authUserID)
        }
        self.cancelInFlightSyncOverride = cancelInFlightSync
        let resolvedCleanupStateStore = cleanupStateStore ?? UserDefaultsSharedTagAccountLocalCleanupStateStore()
        self.localCleanupStateStore = resolvedCleanupStateStore
        let resolvedDeletionRequestStore = deletionRequestStore ?? UserDefaultsSharedTagAccountDeletionRequestStore()
        self.deletionRequestStore = resolvedDeletionRequestStore
        let resolvedPersonalLinkSettingsStore = personalLinkSettingsStore ?? UserDefaultsChatGptPersonalLinkSettingsStore()
        self.personalLinkSettingsStore = resolvedPersonalLinkSettingsStore
        self.clearPersonalLinkSettings = clearPersonalLinkSettings ?? { authUserID in
            resolvedPersonalLinkSettingsStore.clear(authUserID: authUserID)
        }
        self.accountOperationGate = accountOperationGate ?? SharedTagAccountOperationGate(
            cleanupStateStore: resolvedCleanupStateStore
        )
        self.authRemoteDataSource = SharedTagAuthRemoteDataSource(
            config: config,
            oauthStateStore: oauthStateStore ?? SharedTagOAuthStateStore(),
            urlSession: authURLSession
        )
        self.syncRemoteDataSource = SharedTagSyncRemoteDataSource(
            config: config,
            authRemoteDataSource: authRemoteDataSource,
            sessionStore: sessionStore
        )
    }

    var state: SharedTagCloudState {
        let session = try? sessionStore.load()
        return SharedTagCloudState(
            isConfigured: config.isConfigured,
            isSignedIn: session != nil && config.isConfigured,
            signedInEmail: session?.userEmail,
            authUserID: session?.authUserID,
            verifiedLinkedProviders: session?.verifiedLinkedProviders
        )
    }

    var localAccountCleanupState: SharedTagAccountLocalCleanupState? {
        localCleanupStateStore.load()
    }

    func currentSession() -> SharedTagAuthSession? {
        try? sessionStore.load()
    }

    /// Reads only Auth user identities; never invokes sync or sends local application data.
    func refreshLinkedProviders() async -> Result<[String], SharedTagCloudError> {
        await accountOperationGate.withExclusiveOperation { [self] in
            guard config.isConfigured, localAccountCleanupState == nil,
                  let session = try? sessionStore.load() else {
                return .failure(.message("サインインしてください"))
            }
            do {
                let result = try await authRemoteDataSource.fetchLinkedProviders(session: session)
                try Task.checkCancellation()
                guard result.userID == session.authUserID,
                      var current = try sessionStore.load(),
                      current.authUserID == session.authUserID,
                      current.accessToken == session.accessToken else {
                    return .failure(.message("アカウントが変わったためログイン方法を更新しませんでした"))
                }
                current.verifiedLinkedProviders = result.providers
                try sessionStore.save(current)
                return .success(result.providers)
            } catch {
                return .failure(.message("ログイン方法を確認できませんでした"))
            }
        }
    }

    func googleOAuthURL() -> URL? {
        try? authRemoteDataSource.oauthURL(provider: "google", redirectTo: "urlsaver://auth/callback")
    }

    func googleIdentityLinkURL() async -> Result<URL, SharedTagCloudError> {
        await accountOperationGate.withExclusiveOperation { [self] in
            guard localAccountCleanupState == nil else {
                return .failure(.message(Self.cleanupInProgressMessage))
            }
            guard config.isConfigured else {
                return .failure(.message("共有タグクラウドの設定がありません"))
            }
            guard let session = try? sessionStore.load(),
                  !session.authUserID.isEmpty,
                  !session.accessToken.isEmpty else {
                return .failure(.authRequired)
            }
            do {
                let url = try await authRemoteDataSource.identityLinkOAuthURL(
                    provider: "google",
                    redirectTo: "urlsaver://auth/callback",
                    session: session
                )
                return .success(url)
            } catch let error as SharedTagCloudError {
                return .failure(error)
            } catch {
                return .failure(.message(error.localizedDescription))
            }
        }
    }

    func cancelPendingIdentityLink() async -> Bool {
        await accountOperationGate.withExclusiveOperation { [self] in
            (try? authRemoteDataSource.cancelPendingIdentityLink()) ?? false
        }
    }

    func loadVisibleTags() throws -> [SharedTagSummary] {
        guard let session = try sessionStore.load() else { return [] }
        return try store.loadVisibleTags(authUserID: session.authUserID)
    }

    func loadVisibleGroups() throws -> [SharedTagGroupSummary] {
        guard let session = try sessionStore.load() else { return [] }
        return try store.loadVisibleGroups(authUserID: session.authUserID)
    }

    func loadGroupMembers(remoteGroupID: String) throws -> [SharedTagGroupMemberSummary] {
        guard let session = try sessionStore.load() else { return [] }
        return try store.loadGroupMembers(authUserID: session.authUserID, remoteGroupID: remoteGroupID)
    }

    func loadGroupTags(remoteGroupID: String) throws -> [SharedTagGroupTagSummary] {
        guard let session = try sessionStore.load() else { return [] }
        return try store.loadGroupTags(authUserID: session.authUserID, remoteGroupID: remoteGroupID)
    }

    func loadTag(remoteTagID: String) throws -> SharedTagSummary? {
        guard let session = try sessionStore.load() else { return nil }
        return try store.loadTag(authUserID: session.authUserID, remoteTagID: remoteTagID)
    }

    func loadVisibleTagsForEntry(entryID: Int64) throws -> [SharedTagSummary] {
        guard let session = try sessionStore.load(),
              let entry = try repository.loadEntry(id: entryID) else {
            return []
        }
        return try store.loadVisibleTagsForEntry(
            authUserID: session.authUserID,
            normalizedURL: entry.normalizedURL
        )
    }

    func loadVisibleTagsByEntryID(entries: [URLRecord]) throws -> [Int64: [SharedTagSummary]] {
        guard let session = try sessionStore.load() else {
            return Dictionary(uniqueKeysWithValues: entries.map { ($0.id, []) })
        }
        let tagsByNormalizedURL = try store.loadVisibleTagsByNormalizedURL(
            authUserID: session.authUserID,
            normalizedURLs: Set(entries.map(\.normalizedURL))
        )
        return Dictionary(
            uniqueKeysWithValues: entries.map { entry in
                (entry.id, tagsByNormalizedURL[entry.normalizedURL] ?? [])
            }
        )
    }

    func loadEntriesForTag(remoteTagID: String) throws -> [URLRecord] {
        guard let session = try sessionStore.load() else { return [] }
        let ids = try store.loadEntryIDsForTag(authUserID: session.authUserID, remoteTagID: remoteTagID)
        return try ids.compactMap { try repository.loadEntry(id: $0) }
    }

    func loadSharedTagURLNotificationEvents() throws -> [SharedTagURLNotificationEvent] {
        guard let session = try sessionStore.load() else { return [] }
        return try store.loadSharedTagURLNotificationEvents(authUserID: session.authUserID)
    }

    func loadMembersForTag(remoteTagID: String) throws -> [SharedTagMemberSummary] {
        guard let session = try sessionStore.load() else { return [] }
        return try store.loadActiveMembersForTag(authUserID: session.authUserID, remoteTagID: remoteTagID)
    }

    func handleOAuthCallback(url: URL) async -> SharedTagOAuthCallbackResult {
        await accountOperationGate.withExclusiveOperation { [self] in
            await handleOAuthCallbackWithinAccountOperation(url: url)
        }
    }

    private func handleOAuthCallbackWithinAccountOperation(url: URL) async -> SharedTagOAuthCallbackResult {
        guard localAccountCleanupState == nil else { return oauthCallbackFailure(Self.cleanupInProgressMessage) }
        guard config.isConfigured else {
            return oauthCallbackFailure("共有タグクラウドの設定がありません")
        }
        do {
            switch try await authRemoteDataSource.signInWithOAuthCallback(url: url) {
            case .signedIn(let session):
                try sessionStore.save(session)
                return .signIn(.success(email: session.userEmail))
            case .needsEmailConfirmation:
                return .signIn(.needsEmailConfirmation)
            case .identityLinkFailure(_, let message):
                return .identityLink(.failure(message))
            case .identityLinked(let linkedSession, let provider, let expectedAuthUserID):
                guard linkedSession.authUserID == expectedAuthUserID,
                      let currentSession = try? sessionStore.load(),
                      currentSession.authUserID == expectedAuthUserID,
                      let refreshToken = linkedSession.refreshToken,
                      !refreshToken.isEmpty else {
                    return .identityLink(.failure("連携先のアカウントが現在のログインと異なるため、端末のログイン状態は変更していません"))
                }
                do {
                    try sessionStore.save(linkedSession)
                } catch {
                    return .identityLink(.failure("連携には成功しましたが、この端末のセッションを更新できませんでした。再ログインしてください。"))
                }
                return .identityLink(.success(provider: provider))
            }
        } catch let error as SharedTagCloudError {
            return oauthCallbackFailure(error.userMessage)
        } catch {
            return oauthCallbackFailure(error.localizedDescription)
        }
    }

    private func oauthCallbackFailure(_ message: String) -> SharedTagOAuthCallbackResult {
        if authRemoteDataSource.pendingIdentityLinkProvider() != nil {
            return .identityLink(.failure(message))
        }
        return .signIn(.failure(message))
    }

    func signInWithAppleIDToken(idToken: String, nonce: String) async -> SharedTagAuthResult {
        await accountOperationGate.withExclusiveOperation { [self] in
            await signInWithAppleIDTokenWithinAccountOperation(idToken: idToken, nonce: nonce)
        }
    }

    func linkAppleIdentity(idToken: String, nonce: String, expectedAuthUserID: String? = nil) async -> SharedTagIdentityLinkResult {
        await accountOperationGate.withExclusiveOperation { [self] in
            await linkAppleIdentityWithinAccountOperation(idToken: idToken, nonce: nonce, expectedAuthUserID: expectedAuthUserID)
        }
    }

    private func linkAppleIdentityWithinAccountOperation(
        idToken: String,
        nonce: String,
        expectedAuthUserID: String?
    ) async -> SharedTagIdentityLinkResult {
        guard localAccountCleanupState == nil else { return .failure(Self.cleanupInProgressMessage) }
        guard config.isConfigured else {
            return .failure("共有タグクラウドの設定がありません")
        }
        guard let session = try? sessionStore.load(),
              !session.authUserID.isEmpty,
              !session.accessToken.isEmpty else {
            return .failure("先に共有タグクラウドへサインインしてください")
        }
        if let expectedAuthUserID, session.authUserID != expectedAuthUserID {
            return .failure("Apple連携の開始後にアカウントが変更されたため、端末のログイン状態は変更していません")
        }
        do {
            let linkedSession = try await authRemoteDataSource.linkAppleIdentity(
                idToken: idToken,
                nonce: nonce,
                session: session
            )
            guard linkedSession.authUserID == session.authUserID,
                  let refreshToken = linkedSession.refreshToken,
                  !refreshToken.isEmpty,
                  let currentSession = try? sessionStore.load(),
                  currentSession.authUserID == session.authUserID else {
                return .failure("連携先のアカウントが現在のログインと異なるため、端末のログイン状態は変更していません")
            }
            try sessionStore.save(linkedSession)
            return .success(provider: "apple")
        } catch let error as SharedTagCloudError {
            return .failure(error.userMessage)
        } catch {
            return .failure(error.localizedDescription)
        }
    }

    private func signInWithAppleIDTokenWithinAccountOperation(
        idToken: String,
        nonce: String
    ) async -> SharedTagAuthResult {
        guard localAccountCleanupState == nil else { return .failure(Self.cleanupInProgressMessage) }
        guard config.isConfigured else {
            return .failure("共有タグクラウドの設定がありません")
        }
        do {
            switch try await authRemoteDataSource.signInWithAppleIDToken(idToken: idToken, nonce: nonce) {
            case .signedIn(let session):
                try sessionStore.save(session)
                return .success(email: session.userEmail)
            case .needsEmailConfirmation:
                return .needsEmailConfirmation
            }
        } catch let error as SharedTagCloudError {
            return .failure(error.userMessage)
        } catch {
            return .failure(error.localizedDescription)
        }
    }

    func signIn(email: String, password: String) async -> SharedTagAuthResult {
        await accountOperationGate.withExclusiveOperation { [self] in
            await signInWithinAccountOperation(email: email, password: password)
        }
    }

    private func signInWithinAccountOperation(email: String, password: String) async -> SharedTagAuthResult {
        guard localAccountCleanupState == nil else { return .failure(Self.cleanupInProgressMessage) }
        guard config.isConfigured else {
            return .failure("共有タグクラウドの設定がありません")
        }
        do {
            switch try await authRemoteDataSource.signIn(email: email, password: password) {
            case .signedIn(let session):
                try sessionStore.save(session)
                return .success(email: session.userEmail)
            case .needsEmailConfirmation:
                return .needsEmailConfirmation
            }
        } catch let error as SharedTagCloudError {
            return .failure(error.userMessage)
        } catch {
            return .failure(error.localizedDescription)
        }
    }

    func signUp(email: String, password: String) async -> SharedTagAuthResult {
        await accountOperationGate.withExclusiveOperation { [self] in
            await signUpWithinAccountOperation(email: email, password: password)
        }
    }

    private func signUpWithinAccountOperation(email: String, password: String) async -> SharedTagAuthResult {
        guard localAccountCleanupState == nil else { return .failure(Self.cleanupInProgressMessage) }
        guard config.isConfigured else {
            return .failure("共有タグクラウドの設定がありません")
        }
        do {
            switch try await authRemoteDataSource.signUp(email: email, password: password) {
            case .signedIn(let session):
                try sessionStore.save(session)
                return .success(email: session.userEmail)
            case .needsEmailConfirmation:
                return .needsEmailConfirmation
            }
        } catch let error as SharedTagCloudError {
            return .failure(error.userMessage)
        } catch {
            return .failure(error.localizedDescription)
        }
    }

    func resendEmailConfirmation(email: String) async -> SharedTagAuthResult {
        guard config.isConfigured else {
            return .failure("共有タグクラウドの設定がありません")
        }
        do {
            try await authRemoteDataSource.resendEmailConfirmation(email: email)
            return .needsEmailConfirmation
        } catch let error as SharedTagCloudError {
            return .failure(error.userMessage)
        } catch {
            return .failure(error.localizedDescription)
        }
    }

    func sendPasswordRecovery(email: String) async -> SharedTagAuthResult {
        guard config.isConfigured else {
            return .failure("共有タグクラウドの設定がありません")
        }
        do {
            try await authRemoteDataSource.sendPasswordRecovery(email: email)
            return .needsEmailConfirmation
        } catch let error as SharedTagCloudError {
            return .failure(error.userMessage)
        } catch {
            return .failure(error.localizedDescription)
        }
    }

    func signOut() async throws {
        try await accountOperationGate.withThrowingExclusiveOperation { [self] in
            try signOutWithinAccountOperation()
        }
    }

    private func signOutWithinAccountOperation() throws {
        try sessionStore.clear()
    }

    func chatGptPersonalLinkLocalSettings() -> ChatGptPersonalLinkLocalSettings {
        personalLinkSettingsStore.snapshot(authUserID: (try? sessionStore.load())?.authUserID)
    }

    func setChatGptPersonalLinkSync(enabled: Bool) async throws -> ChatGptPersonalLinkSyncResult {
        guard config.isPersonalLinkSyncConfigured else { throw SharedTagCloudError.featureDisabled }
        guard let session = try? sessionStore.load() else { throw SharedTagCloudError.authRequired }
        return try await accountOperationGate.withThrowingAccountOperation(
            authUserID: session.authUserID
        ) { [self] in
            try await setChatGptPersonalLinkSyncWithinAccountOperation(enabled: enabled, session: session)
        }
    }

    private func setChatGptPersonalLinkSyncWithinAccountOperation(
        enabled: Bool,
        session: SharedTagAuthSession
    ) async throws -> ChatGptPersonalLinkSyncResult {
        do {
            try await syncRemoteDataSource.setChatGptPersonalLinkSync(
                session: session,
                enabled: enabled,
                contentFetchEnabled: false
            )
            guard isCurrentSession(session) else { throw SharedTagCloudError.authRequired }
            personalLinkSettingsStore.setEnabled(authUserID: session.authUserID, enabled: enabled)
            if enabled {
                return try await syncChatGptPersonalLinksWithinAccountOperation(session: session)
            }
            let eligibility = try chatGptPersonalLinkEligibility()
            personalLinkSettingsStore.markSyncSuccess(authUserID: session.authUserID, at: Date())
            return ChatGptPersonalLinkSyncResult(
                attemptedCount: 0,
                appliedCount: 0,
                excludedCount: eligibility.excludedCount,
                exclusionReasons: eligibility.exclusionReasons
            )
        } catch {
            if isCurrentSession(session), !(error is CancellationError) {
                personalLinkSettingsStore.markSyncFailure(
                    authUserID: session.authUserID,
                    message: Self.safePersonalLinkSyncFailureMessage
                )
            }
            throw error
        }
    }

    func chatGptPersonalLinkEligibility() throws -> ChatGptPersonalLinkEligibility {
        let records = try repository.loadChatGptPersonalLinkSnapshot()
        var eligibleCount = 0
        var excludedCount = 0
        var exclusionReasons: [String: Int] = [:]
        for record in records {
            let result = ChatGptPersonalLinkSyncPolicy.eligibility(for: record)
            if result.eligible {
                eligibleCount += 1
            } else {
                excludedCount += 1
                for reason in result.reasons {
                    exclusionReasons[reason, default: 0] += 1
                }
            }
        }
        return ChatGptPersonalLinkEligibility(
            eligibleCount: eligibleCount,
            excludedCount: excludedCount,
            exclusionReasons: exclusionReasons
        )
    }

    func syncChatGptPersonalLinks() async throws -> ChatGptPersonalLinkSyncResult {
        guard config.isPersonalLinkSyncConfigured else { throw SharedTagCloudError.featureDisabled }
        guard let session = try? sessionStore.load() else { throw SharedTagCloudError.authRequired }
        return try await accountOperationGate.withThrowingAccountOperation(
            authUserID: session.authUserID
        ) { [self] in
            do {
                return try await syncChatGptPersonalLinksWithinAccountOperation(session: session)
            } catch {
                if isCurrentSession(session), !(error is CancellationError) {
                    personalLinkSettingsStore.markSyncFailure(
                        authUserID: session.authUserID,
                        message: Self.safePersonalLinkSyncFailureMessage
                    )
                }
                throw error
            }
        }
    }

    private func syncChatGptPersonalLinksWithinAccountOperation(
        session: SharedTagAuthSession
    ) async throws -> ChatGptPersonalLinkSyncResult {
        guard isCurrentSession(session) else { throw SharedTagCloudError.authRequired }
        let records = try repository.loadChatGptPersonalLinkSnapshot()
        var eligibleRecords: [URLRecord] = []
        var exclusionReasons: [String: Int] = [:]
        for record in records {
            let result = ChatGptPersonalLinkSyncPolicy.eligibility(for: record)
            guard result.eligible else {
                for reason in result.reasons {
                    exclusionReasons[reason, default: 0] += 1
                }
                continue
            }
            eligibleRecords.append(record)
        }
        let operations = try eligibleRecords.map { record in
            try makeChatGptPersonalLinkOperation(
                record: record,
                tags: repository.loadLocalTagsForEntry(entryID: record.id).map(\.name)
            )
        }
        guard !operations.isEmpty else {
            personalLinkSettingsStore.markSyncSuccess(authUserID: session.authUserID, at: Date())
            return ChatGptPersonalLinkSyncResult(
                attemptedCount: 0,
                appliedCount: 0,
                excludedCount: records.count,
                exclusionReasons: exclusionReasons
            )
        }
        let response = try await syncRemoteDataSource.applyChatGptPersonalLinkOps(
            session: session,
            operations: operations
        )
        guard isCurrentSession(session) else { throw SharedTagCloudError.authRequired }
        let appliedCount = response.results.isEmpty
            ? min(response.appliedCount, operations.count)
            : response.results.filter { $0.status == "ok" || $0.status == "skipped" }.count
        personalLinkSettingsStore.markSyncSuccess(authUserID: session.authUserID, at: Date())
        return ChatGptPersonalLinkSyncResult(
            attemptedCount: operations.count,
            appliedCount: appliedCount,
            excludedCount: records.count - operations.count,
            exclusionReasons: exclusionReasons
        )
    }

    func makeChatGptPersonalLinkOperation(
        record: URLRecord,
        tags: [String]
    ) throws -> ChatGptPersonalLinkOperation {
        ChatGptPersonalLinkOperation(
            opID: UUID().uuidString.lowercased(),
            clientEntryID: AiTransparencyPolicy.publicSafeID(for: record),
            url: record.normalizedURL,
            title: record.userTitle ?? record.fetchedTitle,
            memo: record.memo.isEmpty ? nil : record.memo,
            updatedAt: Self.chatGptISO8601String(record.updatedAt),
            tags: tags,
            metadata: ChatGptPersonalLinkMetadata(contentFetchAllowed: false)
        )
    }

    private static func chatGptISO8601String(_ date: Date) -> String {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter.string(from: date)
    }

    func syncCurrentSession() async -> Bool {
        let authUserID = (try? sessionStore.load())?.authUserID
        return await accountOperationGate.withAccountOperation(
            authUserID: authUserID,
            blocked: false
        ) { [self] in
            await syncCurrentSessionWithinAccountOperation()
        }
    }

    private func syncCurrentSessionWithinAccountOperation() async -> Bool {
        await syncFlight.run { [self] in
            await self.performSyncCurrentSession()
        }
    }

    private func performSyncCurrentSession() async -> Bool {
        let session: SharedTagAuthSession?
        do {
            session = try sessionStore.load()
        } catch {
            return false
        }
        guard let session else { return true }
        guard config.isConfigured else { return false }
        do {
            try await refreshLocalState(session: session)
            return true
        } catch {
            return false
        }
    }

    func createTag(name: String) async -> SharedTagMutationResult {
        let authUserID = (try? sessionStore.load())?.authUserID
        return await accountOperationGate.withAccountOperation(
            authUserID: authUserID,
            blocked: .authRequired
        ) { [self] in
            await createTagWithinAccountOperation(name: name)
        }
    }

    private func createTagWithinAccountOperation(name: String) async -> SharedTagMutationResult {
        let normalizedName = Self.normalizeTagName(name)
        guard !normalizedName.isEmpty else {
            return .failure("共有タグ名を入力してください")
        }
        guard normalizedName.count <= maxSharedTagNameLength else {
            return .failure("共有タグ名は\(maxSharedTagNameLength)文字以内で入力してください")
        }
        guard let session = try? sessionStore.load() else {
            return .authRequired
        }
        do {
            let operation = SharedTagSyncOperation(
                opID: UUID().uuidString.lowercased(),
                clientID: UUID().uuidString.lowercased(),
                type: .createTag,
                submittedAt: Self.currentSubmittedAt(),
                tagID: UUID().uuidString.lowercased(),
                name: normalizedName
            )
            _ = try await syncRemoteDataSource.applyOperations(session: session, operations: [operation])
            try await refreshLocalState(session: session)
            return .success
        } catch let error as SharedTagCloudError {
            return .failure(error.userMessage)
        } catch {
            return .failure(error.localizedDescription)
        }
    }

    func createGroup(name: String) async -> SharedTagMutationResult {
        let authUserID = (try? sessionStore.load())?.authUserID
        return await accountOperationGate.withAccountOperation(
            authUserID: authUserID,
            blocked: .authRequired
        ) { [self] in
            await createGroupWithinAccountOperation(name: name)
        }
    }

    private func createGroupWithinAccountOperation(name: String) async -> SharedTagMutationResult {
        let normalizedName = Self.normalizeTagName(name)
        guard !normalizedName.isEmpty else {
            return .failure("グループ名を入力してください")
        }
        guard normalizedName.count <= maxSharedTagNameLength else {
            return .failure("グループ名は\(maxSharedTagNameLength)文字以内で入力してください")
        }
        guard let session = try? sessionStore.load() else {
            return .authRequired
        }
        do {
            _ = try await syncRemoteDataSource.createGroup(session: session, name: normalizedName)
            try await refreshLocalState(session: session)
            return .success
        } catch let error as SharedTagCloudError {
            return .failure(error.userMessage)
        } catch {
            return .failure(error.localizedDescription)
        }
    }

    func addTagToGroup(remoteGroupID: String, remoteTagID: String) async -> SharedTagMutationResult {
        let authUserID = (try? sessionStore.load())?.authUserID
        return await accountOperationGate.withAccountOperation(
            authUserID: authUserID,
            blocked: .authRequired
        ) { [self] in
            await addTagToGroupWithinAccountOperation(remoteGroupID: remoteGroupID, remoteTagID: remoteTagID)
        }
    }

    private func addTagToGroupWithinAccountOperation(
        remoteGroupID: String,
        remoteTagID: String
    ) async -> SharedTagMutationResult {
        guard let session = try? sessionStore.load() else {
            return .authRequired
        }
        do {
            try await syncRemoteDataSource.addTagToGroup(
                session: session,
                remoteGroupID: remoteGroupID,
                remoteTagID: remoteTagID
            )
            try await refreshLocalState(session: session)
            return .success
        } catch let error as SharedTagCloudError {
            return .failure(error.userMessage)
        } catch {
            return .failure(error.localizedDescription)
        }
    }

    func removeTagFromGroup(remoteGroupID: String, remoteTagID: String) async -> SharedTagMutationResult {
        let authUserID = (try? sessionStore.load())?.authUserID
        return await accountOperationGate.withAccountOperation(
            authUserID: authUserID,
            blocked: .authRequired
        ) { [self] in
            await removeTagFromGroupWithinAccountOperation(remoteGroupID: remoteGroupID, remoteTagID: remoteTagID)
        }
    }

    private func removeTagFromGroupWithinAccountOperation(
        remoteGroupID: String,
        remoteTagID: String
    ) async -> SharedTagMutationResult {
        guard let session = try? sessionStore.load() else {
            return .authRequired
        }
        do {
            try await syncRemoteDataSource.removeTagFromGroup(
                session: session,
                remoteGroupID: remoteGroupID,
                remoteTagID: remoteTagID
            )
            try await refreshLocalState(session: session)
            return .success
        } catch let error as SharedTagCloudError {
            return .failure(error.userMessage)
        } catch {
            return .failure(error.localizedDescription)
        }
    }

    func renameGroup(remoteGroupID: String, name: String) async -> SharedTagMutationResult {
        let authUserID = (try? sessionStore.load())?.authUserID
        return await accountOperationGate.withAccountOperation(
            authUserID: authUserID,
            blocked: .authRequired
        ) { [self] in
            await renameGroupWithinAccountOperation(remoteGroupID: remoteGroupID, name: name)
        }
    }

    private func renameGroupWithinAccountOperation(
        remoteGroupID: String,
        name: String
    ) async -> SharedTagMutationResult {
        let normalizedName = Self.normalizeTagName(name)
        guard !normalizedName.isEmpty else {
            return .failure("グループ名を入力してください")
        }
        guard let session = try? sessionStore.load() else {
            return .authRequired
        }
        do {
            try await syncRemoteDataSource.renameGroup(session: session, remoteGroupID: remoteGroupID, name: normalizedName)
            try await refreshLocalState(session: session)
            return .success
        } catch let error as SharedTagCloudError {
            return .failure(error.userMessage)
        } catch {
            return .failure(error.localizedDescription)
        }
    }

    func deleteGroup(remoteGroupID: String) async -> SharedTagMutationResult {
        let authUserID = (try? sessionStore.load())?.authUserID
        return await accountOperationGate.withAccountOperation(
            authUserID: authUserID,
            blocked: .authRequired
        ) { [self] in
            await deleteGroupWithinAccountOperation(remoteGroupID: remoteGroupID)
        }
    }

    private func deleteGroupWithinAccountOperation(remoteGroupID: String) async -> SharedTagMutationResult {
        guard let session = try? sessionStore.load() else {
            return .authRequired
        }
        do {
            try await syncRemoteDataSource.deleteGroup(session: session, remoteGroupID: remoteGroupID)
            try await refreshLocalState(session: session)
            return .success
        } catch let error as SharedTagCloudError {
            return .failure(error.userMessage)
        } catch {
            return .failure(error.localizedDescription)
        }
    }

    func changeGroupMemberRole(remoteGroupID: String, userID: String, role: SharedTagMemberRole) async -> SharedTagMutationResult {
        let authUserID = (try? sessionStore.load())?.authUserID
        return await accountOperationGate.withAccountOperation(
            authUserID: authUserID,
            blocked: .authRequired
        ) { [self] in
            await changeGroupMemberRoleWithinAccountOperation(
                remoteGroupID: remoteGroupID,
                userID: userID,
                role: role
            )
        }
    }

    private func changeGroupMemberRoleWithinAccountOperation(
        remoteGroupID: String,
        userID: String,
        role: SharedTagMemberRole
    ) async -> SharedTagMutationResult {
        guard let session = try? sessionStore.load() else {
            return .authRequired
        }
        do {
            try await syncRemoteDataSource.changeGroupMemberRole(
                session: session,
                remoteGroupID: remoteGroupID,
                userID: userID,
                role: role.rawValue
            )
            try await refreshLocalState(session: session)
            return .success
        } catch let error as SharedTagCloudError {
            return .failure(error.userMessage)
        } catch {
            return .failure(error.localizedDescription)
        }
    }

    func transferGroupOwnership(remoteGroupID: String, newOwnerUserID: String) async -> SharedTagMutationResult {
        let authUserID = (try? sessionStore.load())?.authUserID
        return await accountOperationGate.withAccountOperation(
            authUserID: authUserID,
            blocked: .authRequired
        ) { [self] in
            await transferGroupOwnershipWithinAccountOperation(
                remoteGroupID: remoteGroupID,
                newOwnerUserID: newOwnerUserID
            )
        }
    }

    private func transferGroupOwnershipWithinAccountOperation(
        remoteGroupID: String,
        newOwnerUserID: String
    ) async -> SharedTagMutationResult {
        guard let session = try? sessionStore.load() else {
            return .authRequired
        }
        do {
            try await syncRemoteDataSource.transferGroupOwnership(
                session: session,
                remoteGroupID: remoteGroupID,
                newOwnerUserID: newOwnerUserID
            )
            try await refreshLocalState(session: session)
            return .success
        } catch let error as SharedTagCloudError {
            return .failure(error.userMessage)
        } catch {
            return .failure(error.localizedDescription)
        }
    }

    func removeGroupMember(remoteGroupID: String, userID: String) async -> SharedTagMutationResult {
        let authUserID = (try? sessionStore.load())?.authUserID
        return await accountOperationGate.withAccountOperation(
            authUserID: authUserID,
            blocked: .authRequired
        ) { [self] in
            await removeGroupMemberWithinAccountOperation(remoteGroupID: remoteGroupID, userID: userID)
        }
    }

    private func removeGroupMemberWithinAccountOperation(
        remoteGroupID: String,
        userID: String
    ) async -> SharedTagMutationResult {
        guard let session = try? sessionStore.load() else {
            return .authRequired
        }
        do {
            try await syncRemoteDataSource.removeGroupMember(session: session, remoteGroupID: remoteGroupID, userID: userID)
            try await refreshLocalState(session: session)
            return .success
        } catch let error as SharedTagCloudError {
            return .failure(error.userMessage)
        } catch {
            return .failure(error.localizedDescription)
        }
    }

    func upsertSharedProfile(displayName: String) async {
        let authUserID = (try? sessionStore.load())?.authUserID
        await accountOperationGate.withAccountOperation(
            authUserID: authUserID,
            blocked: ()
        ) { [self] in
            await upsertSharedProfileWithinAccountOperation(displayName: displayName)
        }
    }

    private func upsertSharedProfileWithinAccountOperation(displayName: String) async {
        guard let session = try? sessionStore.load() else { return }
        try? await syncRemoteDataSource.upsertSharedProfile(
            session: session,
            displayName: String(displayName.trimmingCharacters(in: .whitespacesAndNewlines).prefix(40))
        )
    }

    func renameTag(remoteTagID: String, name: String) async -> SharedTagMutationResult {
        let authUserID = (try? sessionStore.load())?.authUserID
        return await accountOperationGate.withAccountOperation(
            authUserID: authUserID,
            blocked: .authRequired
        ) { [self] in
            await renameTagWithinAccountOperation(remoteTagID: remoteTagID, name: name)
        }
    }

    private func renameTagWithinAccountOperation(
        remoteTagID: String,
        name: String
    ) async -> SharedTagMutationResult {
        let normalizedName = Self.normalizeTagName(name)
        guard !normalizedName.isEmpty else {
            return .failure("共有タグ名を入力してください")
        }
        guard normalizedName.count <= maxSharedTagNameLength else {
            return .failure("共有タグ名は\(maxSharedTagNameLength)文字以内で入力してください")
        }
        guard let session = try? sessionStore.load() else {
            return .authRequired
        }
        do {
            guard let tag = try store.loadTag(authUserID: session.authUserID, remoteTagID: remoteTagID) else {
                return .failure("共有タグが見つかりませんでした")
            }
            guard tag.currentUserRole == .owner || tag.currentUserRole == .editor else {
                return .failure("この共有タグは編集できません")
            }
            let operation = SharedTagSyncOperation(
                opID: UUID().uuidString.lowercased(),
                clientID: UUID().uuidString.lowercased(),
                type: .renameTag,
                submittedAt: Self.currentSubmittedAt(),
                tagID: remoteTagID,
                name: normalizedName
            )
            _ = try await syncRemoteDataSource.applyOperations(session: session, operations: [operation])
            try await refreshLocalState(session: session)
            return .success
        } catch let error as SharedTagCloudError {
            return .failure(error.userMessage)
        } catch {
            return .failure(error.localizedDescription)
        }
    }

    func deleteTag(remoteTagID: String) async -> SharedTagMutationResult {
        let authUserID = (try? sessionStore.load())?.authUserID
        return await accountOperationGate.withAccountOperation(
            authUserID: authUserID,
            blocked: .authRequired
        ) { [self] in
            await deleteTagWithinAccountOperation(remoteTagID: remoteTagID)
        }
    }

    private func deleteTagWithinAccountOperation(remoteTagID: String) async -> SharedTagMutationResult {
        guard let session = try? sessionStore.load() else {
            return .authRequired
        }
        do {
            guard let tag = try store.loadTag(authUserID: session.authUserID, remoteTagID: remoteTagID) else {
                return .failure("共有タグが見つかりませんでした")
            }
            guard tag.currentUserRole == .owner else {
                return .failure("共有タグを削除できるのはオーナーだけです")
            }
            let operation = SharedTagSyncOperation(
                opID: UUID().uuidString.lowercased(),
                clientID: UUID().uuidString.lowercased(),
                type: .deleteTag,
                submittedAt: Self.currentSubmittedAt(),
                tagID: remoteTagID
            )
            _ = try await syncRemoteDataSource.applyOperations(session: session, operations: [operation])
            try await refreshLocalState(session: session)
            return .success
        } catch let error as SharedTagCloudError {
            return .failure(error.userMessage)
        } catch {
            return .failure(error.localizedDescription)
        }
    }

    func leaveTag(remoteTagID: String) async -> SharedTagMutationResult {
        let authUserID = (try? sessionStore.load())?.authUserID
        return await accountOperationGate.withAccountOperation(
            authUserID: authUserID,
            blocked: .authRequired
        ) { [self] in
            await leaveTagWithinAccountOperation(remoteTagID: remoteTagID)
        }
    }

    private func leaveTagWithinAccountOperation(remoteTagID: String) async -> SharedTagMutationResult {
        guard let session = try? sessionStore.load() else {
            return .authRequired
        }
        do {
            guard let tag = try store.loadTag(authUserID: session.authUserID, remoteTagID: remoteTagID) else {
                return .failure("共有タグが見つかりませんでした")
            }
            guard let role = tag.currentUserRole else {
                return .failure("この共有タグの参加状態を確認できません")
            }
            guard role != .owner else {
                return .failure("オーナーは共有タグ自体の削除を使ってください")
            }
            let operation = SharedTagSyncOperation(
                opID: UUID().uuidString.lowercased(),
                clientID: UUID().uuidString.lowercased(),
                type: .removeMember,
                submittedAt: Self.currentSubmittedAt(),
                tagID: remoteTagID,
                userID: session.authUserID
            )
            _ = try await syncRemoteDataSource.applyOperations(session: session, operations: [operation])
            try await refreshLocalState(session: session)
            return .success
        } catch let error as SharedTagCloudError {
            return .failure(error.userMessage)
        } catch {
            return .failure(error.localizedDescription)
        }
    }

    func transferOwnership(remoteTagID: String, newOwnerUserID: String) async -> SharedTagMutationResult {
        let authUserID = (try? sessionStore.load())?.authUserID
        return await accountOperationGate.withAccountOperation(
            authUserID: authUserID,
            blocked: .authRequired
        ) { [self] in
            await transferOwnershipWithinAccountOperation(
                remoteTagID: remoteTagID,
                newOwnerUserID: newOwnerUserID
            )
        }
    }

    private func transferOwnershipWithinAccountOperation(
        remoteTagID: String,
        newOwnerUserID: String
    ) async -> SharedTagMutationResult {
        guard let session = try? sessionStore.load() else {
            return .authRequired
        }
        let targetUserID = newOwnerUserID.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !targetUserID.isEmpty, targetUserID != session.authUserID else {
            return .failure("移譲先は参加中の別メンバーを選んでください")
        }
        do {
            guard let tag = try store.loadTag(authUserID: session.authUserID, remoteTagID: remoteTagID) else {
                return .failure("共有タグが見つかりませんでした")
            }
            guard tag.currentUserRole == .owner else {
                return .failure("オーナー権限を移譲できるのは現在のオーナーだけです")
            }
            guard let target = try store.loadActiveMembersForTag(authUserID: session.authUserID, remoteTagID: remoteTagID)
                .first(where: { $0.userID == targetUserID && !$0.isCurrentUser && $0.role != .owner })
            else {
                return .failure("移譲先は参加中のメンバーを選んでください")
            }
            _ = target
            _ = try await syncRemoteDataSource.transferOwnership(
                session: session,
                remoteTagID: remoteTagID,
                newOwnerUserID: targetUserID
            )
            try await refreshLocalState(session: session)
            return .success
        } catch let error as SharedTagCloudError {
            return .failure(error.userMessage)
        } catch {
            return .failure(error.localizedDescription)
        }
    }

    func assignEntry(remoteTagID: String, entryID: Int64, expectedAuthUserID: String? = nil) async -> SharedTagMutationResult {
        let authUserID = (try? sessionStore.load())?.authUserID
        return await accountOperationGate.withAccountOperation(
            authUserID: authUserID,
            blocked: .authRequired
        ) { [self] in
            await assignEntryWithinAccountOperation(remoteTagID: remoteTagID, entryID: entryID, expectedAuthUserID: expectedAuthUserID)
        }
    }

    private func assignEntryWithinAccountOperation(
        remoteTagID: String,
        entryID: Int64,
        expectedAuthUserID: String?
    ) async -> SharedTagMutationResult {
        guard let session = try? sessionStore.load() else {
            return .authRequired
        }
        if let expectedAuthUserID, session.authUserID != expectedAuthUserID {
            return .authRequired
        }
        do {
            guard let tag = try store.loadTag(authUserID: session.authUserID, remoteTagID: remoteTagID) else {
                return .failure("共有タグが見つかりませんでした")
            }
            guard tag.currentUserRole == .owner || tag.currentUserRole == .editor else {
                return .failure("この共有タグには追加できません")
            }
            guard let entry = try repository.loadEntry(id: entryID) else {
                return .failure("URLが見つかりませんでした")
            }
            let operation = SharedTagSyncOperation(
                opID: UUID().uuidString.lowercased(),
                clientID: UUID().uuidString.lowercased(),
                type: .addURLToTag,
                submittedAt: Self.currentSubmittedAt(),
                tagID: remoteTagID,
                urlID: UUID().uuidString.lowercased(),
                rawURL: entry.originalURL,
                normalizedURL: entry.normalizedURL,
                normalizationVersion: sharedTagNormalizationVersion
            )
            _ = try await syncRemoteDataSource.applyOperations(session: session, operations: [operation])
            try await refreshLocalState(session: session)
            return .success
        } catch let error as SharedTagCloudError {
            return .failure(error.userMessage)
        } catch {
            return .failure(error.localizedDescription)
        }
    }

    func removeEntry(remoteTagID: String, entryID: Int64) async -> SharedTagMutationResult {
        let authUserID = (try? sessionStore.load())?.authUserID
        return await accountOperationGate.withAccountOperation(
            authUserID: authUserID,
            blocked: .authRequired
        ) { [self] in
            await removeEntryWithinAccountOperation(remoteTagID: remoteTagID, entryID: entryID)
        }
    }

    private func removeEntryWithinAccountOperation(
        remoteTagID: String,
        entryID: Int64
    ) async -> SharedTagMutationResult {
        guard let session = try? sessionStore.load() else {
            return .authRequired
        }
        do {
            guard let tag = try store.loadTag(authUserID: session.authUserID, remoteTagID: remoteTagID) else {
                return .failure("共有タグが見つかりませんでした")
            }
            guard tag.currentUserRole == .owner || tag.currentUserRole == .editor else {
                return .failure("このURLを共有タグから外す権限がありません")
            }
            guard let entry = try repository.loadEntry(id: entryID) else {
                return .failure("URLが見つかりませんでした")
            }
            let operation = SharedTagSyncOperation(
                opID: UUID().uuidString.lowercased(),
                clientID: UUID().uuidString.lowercased(),
                type: .removeURLFromTag,
                submittedAt: Self.currentSubmittedAt(),
                tagID: remoteTagID,
                normalizedURL: entry.normalizedURL
            )
            _ = try await syncRemoteDataSource.applyOperations(session: session, operations: [operation])
            try await refreshLocalState(session: session)
            return .success
        } catch let error as SharedTagCloudError {
            return .failure(error.userMessage)
        } catch {
            return .failure(error.localizedDescription)
        }
    }

    func createInvite(remoteTagID: String) async -> SharedTagInviteCreationResult {
        let authUserID = (try? sessionStore.load())?.authUserID
        return await accountOperationGate.withAccountOperation(
            authUserID: authUserID,
            blocked: .authRequired
        ) { [self] in
            await createInviteWithinAccountOperation(remoteTagID: remoteTagID)
        }
    }

    private func createInviteWithinAccountOperation(remoteTagID: String) async -> SharedTagInviteCreationResult {
        guard config.isConfigured else {
            return .failure("共有タグクラウドの設定がありません")
        }
        guard let session = try? sessionStore.load() else {
            return .authRequired
        }
        do {
            guard let tag = try store.loadTag(authUserID: session.authUserID, remoteTagID: remoteTagID) else {
                return .failure("共有タグが見つかりませんでした")
            }
            guard tag.lastSyncedAt != nil else {
                return .syncPending
            }
            guard tag.currentUserRole == .owner else {
                return .ownerOnly
            }
            let invite = try await syncRemoteDataSource.createInvite(
                session: session,
                remoteTagID: remoteTagID,
                role: sharedTagInviteRole
            )
            return .success(
                inviteURL: makeInviteURL(invite.inviteToken),
                expiresAt: SharedTagStore.parseISO8601(invite.expiresAt)
            )
        } catch let error as SharedTagCloudError {
            return .failure(error.userMessage)
        } catch {
            return .failure(error.localizedDescription)
        }
    }

    func createGroupInvite(remoteGroupID: String, role: SharedTagMemberRole) async -> SharedTagInviteCreationResult {
        let authUserID = (try? sessionStore.load())?.authUserID
        return await accountOperationGate.withAccountOperation(
            authUserID: authUserID,
            blocked: .authRequired
        ) { [self] in
            await createGroupInviteWithinAccountOperation(remoteGroupID: remoteGroupID, role: role)
        }
    }

    private func createGroupInviteWithinAccountOperation(
        remoteGroupID: String,
        role: SharedTagMemberRole
    ) async -> SharedTagInviteCreationResult {
        guard config.isConfigured else {
            return .failure("共有タグクラウドの設定がありません")
        }
        guard let session = try? sessionStore.load() else {
            return .authRequired
        }
        do {
            guard let group = try store.loadVisibleGroups(authUserID: session.authUserID)
                .first(where: { $0.remoteGroupID == remoteGroupID })
            else {
                return .failure("グループが見つかりませんでした")
            }
            guard group.currentUserRole == .owner else {
                return .ownerOnly
            }
            let inviteRole = role == .viewer ? "viewer" : "editor"
            let invite = try await syncRemoteDataSource.createGroupInvite(
                session: session,
                remoteGroupID: remoteGroupID,
                role: inviteRole
            )
            return .success(
                inviteURL: makeInviteURL(invite.inviteToken),
                expiresAt: SharedTagStore.parseISO8601(invite.expiresAt)
            )
        } catch let error as SharedTagCloudError {
            return .failure(error.userMessage)
        } catch {
            return .failure(error.localizedDescription)
        }
    }

    private func makeInviteURL(_ inviteToken: String) -> String {
        "\(config.inviteLinkBaseURL)/invite/\(inviteToken)"
    }

    func listGroupInvites(remoteGroupID: String) async -> SharedTagGroupInviteListingResult {
        let authUserID = (try? sessionStore.load())?.authUserID
        return await accountOperationGate.withAccountOperation(
            authUserID: authUserID,
            blocked: .authRequired
        ) { [self] in
            await listGroupInvitesWithinAccountOperation(remoteGroupID: remoteGroupID)
        }
    }

    private func listGroupInvitesWithinAccountOperation(
        remoteGroupID: String
    ) async -> SharedTagGroupInviteListingResult {
        guard config.isConfigured else {
            return .unavailable
        }
        guard let session = try? sessionStore.load() else {
            return .authRequired
        }
        do {
            guard let group = try store.loadVisibleGroups(authUserID: session.authUserID)
                .first(where: { $0.remoteGroupID == remoteGroupID })
            else {
                return .unavailable
            }
            guard group.currentUserRole == .owner else {
                return .ownerOnly
            }
            let invites = try await syncRemoteDataSource.listGroupInvites(
                session: session,
                remoteGroupID: remoteGroupID
            )
            return .success(invites.map { invite in
                SharedTagGroupInviteStatusRecord(
                    remoteGroupID: invite.groupID,
                    role: invite.role,
                    createdAt: parseSupabaseISO8601Date(invite.createdAt),
                    expiresAt: parseSupabaseISO8601Date(invite.expiresAt),
                    revokedAt: invite.revokedAt.flatMap(parseSupabaseISO8601Date),
                    claimedAt: invite.claimedAt.flatMap(parseSupabaseISO8601Date),
                    status: {
                        switch invite.status.lowercased() {
                        case "valid": return .valid
                        case "used": return .used
                        case "expired": return .expired
                        case "revoked": return .revoked
                        default: return .unknown
                        }
                    }()
                )
            })
        } catch let error as SharedTagCloudError {
            // A 404 means the server migration is not applied yet: hide the
            // invite status section without breaking sync or other features.
            if case let .httpStatus(statusCode, _) = error, statusCode == 404 {
                return .unavailable
            }
            if error.userMessage.contains("forbidden") {
                return .ownerOnly
            }
            return .unavailable
        } catch {
            return .unavailable
        }
    }

    func previewInvite(inviteToken: String) async -> SharedTagInvitePreviewResult {
        guard config.isConfigured else {
            return .failure("共有タグクラウドの設定がありません")
        }
        let token = inviteToken.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !token.isEmpty else {
            return .invalidInvite
        }
        do {
            let preview = try await syncRemoteDataSource.previewInvite(inviteToken: token)
            let inviteType = SharedInviteType(rawValue: preview.inviteType) ?? .tag
            return .success(
                displayName: preview.groupName ?? preview.tagName ?? "共有招待",
                inviteType: inviteType
            )
        } catch let error as SharedTagCloudError {
            switch error {
            case .invalidInvite:
                return .invalidInvite
            default:
                return .failure(error.userMessage)
            }
        } catch {
            let message = error.localizedDescription.lowercased()
            if message.contains("invalid") || message.contains("expired") || message.contains("token") {
                return .invalidInvite
            }
            return .failure(error.localizedDescription)
        }
    }

    func acceptInvite(inviteToken: String) async -> SharedTagInviteAcceptanceResult {
        let authUserID = (try? sessionStore.load())?.authUserID
        return await accountOperationGate.withAccountOperation(
            authUserID: authUserID,
            blocked: .authRequired
        ) { [self] in
            await acceptInviteWithinAccountOperation(inviteToken: inviteToken)
        }
    }

    private func acceptInviteWithinAccountOperation(inviteToken: String) async -> SharedTagInviteAcceptanceResult {
        guard config.isConfigured else {
            return .failure("共有タグクラウドの設定がありません")
        }
        guard let session = try? sessionStore.load() else {
            return .authRequired
        }
        do {
            let response = try await syncRemoteDataSource.acceptInvite(session: session, inviteToken: inviteToken)
            _ = await syncCurrentSessionWithinAccountOperation()
            let inviteType = SharedInviteType(rawValue: response.inviteType) ?? .tag
            return .accepted(
                displayName: response.groupName ?? response.tagName ?? "共有招待",
                inviteType: inviteType,
                role: SharedTagMemberRole(rawValue: response.role.lowercased())
            )
        } catch let error as SharedTagCloudError {
            switch error {
            case .authRequired:
                return .authRequired
            case .invalidInvite:
                return .invalidInvite
            default:
                return .failure(error.userMessage)
            }
        } catch {
            let message = error.localizedDescription.lowercased()
            if message.contains("invalid") || message.contains("expired") || message.contains("token") {
                return .invalidInvite
            }
            return .failure(error.localizedDescription)
        }
    }

    func deleteAccount() async -> SharedTagAccountDeletionResult {
        await accountOperationGate.withExclusiveOperation { [self] in
            await deleteAccountWithinAccountOperation()
        }
    }

    private func deleteAccountWithinAccountOperation() async -> SharedTagAccountDeletionResult {
        if let pendingState = localAccountCleanupState {
            _ = pendingState
            let retryResult = await performLocalAccountCleanup()
            if case .success = retryResult {
                try? deletionRequestStore.clear()
            }
            return retryResult
        }
        guard config.isConfigured else {
            return .failure("共有タグクラウドの設定がありません")
        }
        if let pendingRequest = deletionRequestStore.load() {
            return await convergePendingAccountDeletion(pendingRequest)
        }
        guard let session = try? sessionStore.load() else {
            return .authRequired
        }
        do {
            // Request-aware idempotent protocol: persist the durable record
            // BEFORE the remote call so a process loss after the server commits
            // converges via the recorded request instead of repeating or stalling.
            let grant = try await syncRemoteDataSource.createAccountDeletionRequest(session: session)
            try deletionRequestStore.save(
                SharedTagAccountDeletionRequestRecord(
                    authUserID: session.authUserID,
                    requestID: grant.requestID,
                    token: grant.token
                )
            )
            try await syncRemoteDataSource.deleteAccount(session: session, requestID: grant.requestID)
        } catch let error as SharedTagCloudError {
            // The record is intentionally kept: a lost response after a server
            // commit is resolved by convergence on the next attempt.
            switch error {
            case .authRequired:
                return .authRequired
            case .ownerTransferRequired:
                return .ownerTransferRequired
            case .httpStatus(_, let message):
                if message.contains("owner_transfer_required") {
                    return .ownerTransferRequired
                }
                return .failure(error.userMessage)
            default:
                return .failure(error.userMessage)
            }
        } catch {
            if error.localizedDescription.contains("owner_transfer_required") {
                return .ownerTransferRequired
            }
            return .failure(error.localizedDescription)
        }
        return await finishRemoteAccountDeletion(authUserID: session.authUserID)
    }

    private func convergePendingAccountDeletion(
        _ record: SharedTagAccountDeletionRequestRecord
    ) async -> SharedTagAccountDeletionResult {
        let currentSession = try? sessionStore.load()
        if let currentSession, currentSession.authUserID == record.authUserID {
            do {
                // Replaying the same request id is safe: a committed deletion
                // keeps returning the identical successful result.
                try await syncRemoteDataSource.deleteAccount(
                    session: currentSession,
                    requestID: record.requestID
                )
                return await finishRemoteAccountDeletion(authUserID: record.authUserID)
            } catch let error as SharedTagCloudError {
                switch error {
                case .ownerTransferRequired:
                    return .ownerTransferRequired
                case .httpStatus(_, let message) where message.contains("owner_transfer_required"):
                    return .ownerTransferRequired
                default:
                    break
                }
            } catch {
                // Fall through to the status query for the definitive outcome;
                // the server may have committed before this failure.
            }
        }
        do {
            let status = try await syncRemoteDataSource.accountDeletionStatus(
                requestID: record.requestID,
                token: record.token
            )
            if status.isCompleted {
                return await finishRemoteAccountDeletion(authUserID: record.authUserID)
            }
            return .failure("アカウント削除が完了していません。サインイン後にもう一度お試しください")
        } catch {
            return .failure("アカウント削除の状態を確認できませんでした")
        }
    }

    private func finishRemoteAccountDeletion(
        authUserID: String
    ) async -> SharedTagAccountDeletionResult {
        // This closes the in-process interval before the durable marker is written. A process
        // crash in this server-success-to-marker interval converges through the durable
        // deletion request on the next launch; an auth failure must not be reclassified as
        // successful deletion.
        accountOperationGate.markRemoteAccountDeleted(authUserID: authUserID)
        localCleanupStateStore.save(
            SharedTagAccountLocalCleanupState(
                authUserID: authUserID,
                aiDataCleanupPending: true,
                signOutCleanupPending: true,
                syncCancellationCleanupPending: true,
                sharedDataCleanupPending: true,
                pendingInviteCleanupPending: false,
                entitlementCleanupPending: true,
                personalLinkSettingsCleanupPending: true
            )
        )
        let result = await performLocalAccountCleanup()
        if case .success = result {
            try? deletionRequestStore.clear()
        }
        return result
    }

    func retryLocalAccountCleanup() async -> SharedTagAccountDeletionResult {
        await accountOperationGate.withExclusiveOperation { [self] in
            if let authUserID = localCleanupStateStore.load()?.authUserID {
                accountOperationGate.markRemoteAccountDeleted(authUserID: authUserID)
            }
            let result = await performLocalAccountCleanup()
            if case .success = result {
                try? deletionRequestStore.clear()
            }
            return result
        }
    }

    private func performLocalAccountCleanup() async -> SharedTagAccountDeletionResult {
        guard var state = localCleanupStateStore.load() else { return .success }
        if state.signOutCleanupPending {
            do {
                try signOutWithinAccountOperation()
                state.signOutCleanupPending = false
                localCleanupStateStore.save(state)
            } catch {
                // session marker remains pending; account-linked data is not removed yet.
            }
        }
        if state.aiDataCleanupPending {
            do {
                try clearLocalAiData()
                state.aiDataCleanupPending = false
                localCleanupStateStore.save(state)
            } catch {
                // AI cleanup is independent from account-linked shared state cleanup.
            }
        }
        if !state.signOutCleanupPending && state.syncCancellationCleanupPending {
            do {
                if let cancelInFlightSyncOverride {
                    try await cancelInFlightSyncOverride()
                } else {
                    await syncFlight.cancelAndWait()
                }
                state.syncCancellationCleanupPending = false
                localCleanupStateStore.save(state)
            } catch {
                // In-flight sync must be quiescent before shared cache removal.
            }
        }
        let normalizedAuthUserID = state.authUserID?
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let canClearAccountData = state.signOutCleanupPending == false
            && state.syncCancellationCleanupPending == false
            && normalizedAuthUserID?.isEmpty == false
        if canClearAccountData, state.sharedDataCleanupPending, let normalizedAuthUserID {
            do {
                try clearSharedTagData(normalizedAuthUserID)
                state.sharedDataCleanupPending = false
                localCleanupStateStore.save(state)
            } catch {
                // The exact account-scoped shared cache stage remains retryable.
            }
        }
        if state.pendingInviteCleanupPending {
            // Legacy markers cannot prove ownership of the global pending invite. Resolve the
            // obsolete stage without deleting an unauthenticated or another account's intent.
            state.pendingInviteCleanupPending = false
            localCleanupStateStore.save(state)
        }
        if canClearAccountData, state.entitlementCleanupPending, let normalizedAuthUserID {
            do {
                try clearEntitlementCache(normalizedAuthUserID)
                state.entitlementCleanupPending = false
                localCleanupStateStore.save(state)
            } catch {
                // The exact account-scoped entitlement cache remains retryable.
            }
        }
        if canClearAccountData, state.personalLinkSettingsCleanupPending, let normalizedAuthUserID {
            do {
                try clearPersonalLinkSettings(normalizedAuthUserID)
                state.personalLinkSettingsCleanupPending = false
                localCleanupStateStore.save(state)
            } catch {
                // The exact account-scoped personal-link setting remains retryable.
            }
        }
        guard state.requiresCleanup else {
            localCleanupStateStore.clear()
            return .success
        }
        localCleanupStateStore.save(state)
        return .localCleanupRequired(state)
    }

    private func refreshLocalState(session: SharedTagAuthSession) async throws {
        let snapshot = try await syncRemoteDataSource.pullSnapshot(session: session)
        let store = self.store
        let authUserID = session.authUserID
        try await Task.detached(priority: .utility) {
            try Task.checkCancellation()
            _ = try store.applySnapshot(authUserID: authUserID, snapshot: snapshot)
        }.value
    }

    private func isCurrentSession(_ session: SharedTagAuthSession) -> Bool {
        (try? sessionStore.load())?.authUserID == session.authUserID
    }

    private static func normalizeTagName(_ value: String) -> String {
        value.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func currentSubmittedAt() -> Int64 {
        Int64(Date().timeIntervalSince1970 * 1_000)
    }

    private static let safePersonalLinkSyncFailureMessage = "ChatGPT連携の同期に失敗しました。再試行してください。"
    private static let cleanupInProgressMessage = "アカウント削除後の端末内データ消去を完了してから再試行してください"
}

private struct EmptyPayload: Encodable {}

private struct AccountDeletionRequestBody: Encodable {
    let pRequestID: String

    enum CodingKeys: String, CodingKey {
        case pRequestID = "p_request_id"
    }
}

private struct AccountDeletionStatusBody: Encodable {
    let pRequestID: String
    let pToken: String

    enum CodingKeys: String, CodingKey {
        case pRequestID = "p_request_id"
        case pToken = "p_token"
    }
}

private struct ApplySharedTagOpsPayload: Encodable {
    let payload: [SharedTagSyncOperation]
}

private struct AcceptInvitePayload: Encodable {
    let pToken: String

    enum CodingKeys: String, CodingKey {
        case pToken = "p_token"
    }

    init(token: String) {
        self.pToken = token
    }
}

private struct CreateInvitePayload: Encodable {
    let pTagID: String
    let pRole: String

    enum CodingKeys: String, CodingKey {
        case pTagID = "p_tag_id"
        case pRole = "p_role"
    }

    init(tagID: String, role: String) {
        self.pTagID = tagID
        self.pRole = role
    }
}

private struct TransferOwnershipPayload: Encodable {
    let pTagID: String
    let pNewOwnerUserID: String

    enum CodingKeys: String, CodingKey {
        case pTagID = "p_tag_id"
        case pNewOwnerUserID = "p_new_owner_user_id"
    }

    init(tagID: String, newOwnerUserID: String) {
        self.pTagID = tagID
        self.pNewOwnerUserID = newOwnerUserID
    }
}

private struct CreateGroupPayload: Encodable {
    let pName: String

    enum CodingKeys: String, CodingKey {
        case pName = "p_name"
    }

    init(name: String) {
        self.pName = name
    }
}

private struct CreateGroupInvitePayload: Encodable {
    let pGroupID: String
    let pRole: String

    enum CodingKeys: String, CodingKey {
        case pGroupID = "p_group_id"
        case pRole = "p_role"
    }

    init(groupID: String, role: String) {
        self.pGroupID = groupID
        self.pRole = role
    }
}

private struct GroupTagPayload: Encodable {
    let pGroupID: String
    let pTagID: String

    enum CodingKeys: String, CodingKey {
        case pGroupID = "p_group_id"
        case pTagID = "p_tag_id"
    }

    init(groupID: String, tagID: String) {
        self.pGroupID = groupID
        self.pTagID = tagID
    }
}

private struct GroupPayload: Encodable {
    let pGroupID: String

    enum CodingKeys: String, CodingKey {
        case pGroupID = "p_group_id"
    }

    init(groupID: String) {
        self.pGroupID = groupID
    }
}

private struct RenameGroupPayload: Encodable {
    let pGroupID: String
    let pName: String

    enum CodingKeys: String, CodingKey {
        case pGroupID = "p_group_id"
        case pName = "p_name"
    }

    init(groupID: String, name: String) {
        self.pGroupID = groupID
        self.pName = name
    }
}

private struct GroupMemberPayload: Encodable {
    let pGroupID: String
    let pUserID: String

    enum CodingKeys: String, CodingKey {
        case pGroupID = "p_group_id"
        case pUserID = "p_user_id"
    }

    init(groupID: String, userID: String) {
        self.pGroupID = groupID
        self.pUserID = userID
    }
}

private struct GroupMemberRolePayload: Encodable {
    let pGroupID: String
    let pUserID: String
    let pRole: String

    enum CodingKeys: String, CodingKey {
        case pGroupID = "p_group_id"
        case pUserID = "p_user_id"
        case pRole = "p_role"
    }

    init(groupID: String, userID: String, role: String) {
        self.pGroupID = groupID
        self.pUserID = userID
        self.pRole = role
    }
}

private struct GroupOwnershipPayload: Encodable {
    let pGroupID: String
    let pNewOwnerUserID: String

    enum CodingKeys: String, CodingKey {
        case pGroupID = "p_group_id"
        case pNewOwnerUserID = "p_new_owner_user_id"
    }

    init(groupID: String, newOwnerUserID: String) {
        self.pGroupID = groupID
        self.pNewOwnerUserID = newOwnerUserID
    }
}

private struct SharedProfilePayload: Encodable {
    let pDisplayName: String

    enum CodingKeys: String, CodingKey {
        case pDisplayName = "p_display_name"
    }

    init(displayName: String) {
        self.pDisplayName = displayName
    }
}

private struct SupabasePasswordAuthRequest: Encodable {
    let email: String
    let password: String
}

private struct SupabasePKCEAuthRequest: Encodable {
    let authCode: String
    let codeVerifier: String

    enum CodingKeys: String, CodingKey {
        case authCode = "auth_code"
        case codeVerifier = "code_verifier"
    }
}

private struct SupabaseIDTokenAuthRequest: Encodable {
    let provider: String
    let idToken: String
    let nonce: String

    enum CodingKeys: String, CodingKey {
        case provider
        case idToken = "id_token"
        case nonce
    }
}

private struct SupabaseIDTokenLinkAuthRequest: Encodable {
    let provider: String
    let idToken: String
    let nonce: String
    let linkIdentity: Bool

    enum CodingKeys: String, CodingKey {
        case provider
        case idToken = "id_token"
        case nonce
        case linkIdentity = "link_identity"
    }
}

private struct SupabaseOAuthLinkURLResponse: Decodable {
    let url: String
}

private struct SupabaseEmailRedirectOptions: Encodable {
    let emailRedirectTo: String

    enum CodingKeys: String, CodingKey {
        case emailRedirectTo = "email_redirect_to"
    }
}

private struct SupabaseResendRequest: Encodable {
    let type: String
    let email: String
    let options: SupabaseEmailRedirectOptions
}

private struct SupabasePasswordRecoveryRequest: Encodable {
    let email: String
}

private struct SetPersonalLinkChatGptSyncPayload: Encodable {
    let enabled: Bool
    let contentFetchEnabled: Bool

    enum CodingKeys: String, CodingKey {
        case enabled = "p_enabled"
        case contentFetchEnabled = "p_content_fetch_enabled"
    }
}

private struct ChatGptPersonalLinkOpsPayload: Encodable {
    let ops: [ChatGptPersonalLinkOperation]
}

struct ChatGptPersonalLinkOperation: Encodable, Equatable, Sendable {
    let opID: String
    let clientEntryID: String
    let operation = "upsert_link"
    let url: String
    let title: String?
    let memo: String?
    let updatedAt: String
    let tags: [String]
    let metadata: ChatGptPersonalLinkMetadata

    enum CodingKeys: String, CodingKey {
        case opID = "op_id"
        case clientEntryID = "client_entry_id"
        case operation
        case url
        case title
        case memo
        case updatedAt = "updated_at"
        case tags
        case metadata
    }
}

struct ChatGptPersonalLinkMetadata: Encodable, Equatable, Sendable {
    let contentFetchAllowed: Bool

    enum CodingKeys: String, CodingKey {
        case contentFetchAllowed = "content_fetch_allowed"
    }
}

private struct ChatGptPersonalLinkOpsResponse: Decodable {
    let status: String?
    let results: [ChatGptPersonalLinkOpResult]
    let appliedCount: Int

    enum CodingKeys: String, CodingKey {
        case status
        case results
        case appliedCount = "applied_count"
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        status = try container.decodeIfPresent(String.self, forKey: .status)
        results = try container.decodeIfPresent([ChatGptPersonalLinkOpResult].self, forKey: .results) ?? []
        appliedCount = try container.decodeIfPresent(Int.self, forKey: .appliedCount) ?? 0
    }
}

private struct ChatGptPersonalLinkOpResult: Decodable {
    let status: String
}

private struct SupabaseRefreshTokenRequest: Encodable {
    let refreshToken: String

    enum CodingKeys: String, CodingKey {
        case refreshToken = "refresh_token"
    }
}

private struct SupabaseAuthSessionResponse: Decodable {
    let accessToken: String?
    let refreshToken: String?
    let user: SupabaseAuthUser?

    enum CodingKeys: String, CodingKey {
        case accessToken = "access_token"
        case refreshToken = "refresh_token"
        case user
    }
}

private struct SupabaseAuthUser: Decodable {
    let id: String
    let email: String?
    let identities: [SupabaseAuthIdentity]?

    var verifiedLinkedProviders: [String]? {
        identities.map { Array(Set($0.map(\.provider).filter { $0 == "google" || $0 == "apple" })).sorted() }
    }
}

private struct SupabaseAuthIdentity: Decodable {
    let provider: String
}

private struct SupabaseAuthErrorResponse: Decodable {
    let message: String
}

private struct SharedTagSyncOperation: Encodable {
    let opID: String
    let clientID: String
    let type: SharedTagSyncOperationType
    let submittedAt: Int64
    let tagID: String?
    let name: String?
    let urlID: String?
    let rawURL: String?
    let normalizedURL: String?
    let normalizationVersion: Int?
    let userID: String?
    let role: String?

    init(
        opID: String,
        clientID: String,
        type: SharedTagSyncOperationType,
        submittedAt: Int64,
        tagID: String? = nil,
        name: String? = nil,
        urlID: String? = nil,
        rawURL: String? = nil,
        normalizedURL: String? = nil,
        normalizationVersion: Int? = nil,
        userID: String? = nil,
        role: String? = nil
    ) {
        self.opID = opID
        self.clientID = clientID
        self.type = type
        self.submittedAt = submittedAt
        self.tagID = tagID
        self.name = name
        self.urlID = urlID
        self.rawURL = rawURL
        self.normalizedURL = normalizedURL
        self.normalizationVersion = normalizationVersion
        self.userID = userID
        self.role = role
    }

    enum CodingKeys: String, CodingKey {
        case opID = "op_id"
        case clientID = "client_id"
        case type
        case submittedAt = "submitted_at"
        case tagID = "tag_id"
        case name
        case urlID = "url_id"
        case rawURL = "raw_url"
        case normalizedURL = "normalized_url"
        case normalizationVersion = "normalization_version"
        case userID = "user_id"
        case role
    }
}

private enum SharedTagSyncOperationType: String, Encodable {
    case createTag = "create_tag"
    case renameTag = "rename_tag"
    case deleteTag = "delete_tag"
    case addURLToTag = "add_url_to_tag"
    case removeURLFromTag = "remove_url_from_tag"
    case inviteMember = "invite_member"
    case changeMemberRole = "change_member_role"
    case removeMember = "remove_member"
}

struct ApplySharedTagOpsResponse: Decodable {
    let results: [SharedTagOpApplyResult]

    func validate(expectedOperationIDs: [String]) throws {
        let expectedIDs = Set(expectedOperationIDs)
        let responseIDs = results.map(\.opID)
        guard expectedOperationIDs.count == expectedIDs.count,
              responseIDs.count == Set(responseIDs).count,
              responseIDs.count == expectedOperationIDs.count,
              Set(responseIDs) == expectedIDs else {
            throw SharedTagCloudError.message("共有タグの変更結果を確認できませんでした。もう一度お試しください。")
        }
        guard results.allSatisfy({ $0.status == "applied" || $0.status == "no_op" }) else {
            throw SharedTagCloudError.message("共有タグの変更はサーバーに受け付けられませんでした。権限と最新状態を確認してください。")
        }
    }
}

struct SharedTagOpApplyResult: Decodable {
    let opID: String
    let status: String
    let tagID: String?
    let urlID: String?
    let normalizedURL: String?
    let userID: String?

    enum CodingKeys: String, CodingKey {
        case opID = "op_id"
        case status
        case tagID = "tag_id"
        case urlID = "url_id"
        case normalizedURL = "normalized_url"
        case userID = "user_id"
    }
}

struct PullSharedTagSnapshotResponse: Decodable, Sendable {
    let pulledAt: String
    let normalizationVersion: Int
    let tags: [RemoteSharedTag]
    let members: [RemoteSharedTagMember]
    let urls: [RemoteSharedTagURL]
    let groups: [RemoteSharedTagGroup]
    let groupMembers: [RemoteSharedTagGroupMember]
    let groupTags: [RemoteSharedTagGroupTag]

    enum CodingKeys: String, CodingKey {
        case pulledAt = "pulled_at"
        case normalizationVersion = "normalization_version"
        case tags
        case members
        case urls
        case groups
        case groupMembers = "group_members"
        case groupTags = "group_tags"
    }

    init(
        pulledAt: String,
        normalizationVersion: Int,
        tags: [RemoteSharedTag],
        members: [RemoteSharedTagMember],
        urls: [RemoteSharedTagURL],
        groups: [RemoteSharedTagGroup] = [],
        groupMembers: [RemoteSharedTagGroupMember] = [],
        groupTags: [RemoteSharedTagGroupTag] = []
    ) {
        self.pulledAt = pulledAt
        self.normalizationVersion = normalizationVersion
        self.tags = tags
        self.members = members
        self.urls = urls
        self.groups = groups
        self.groupMembers = groupMembers
        self.groupTags = groupTags
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        pulledAt = try container.decode(String.self, forKey: .pulledAt)
        normalizationVersion = try container.decode(Int.self, forKey: .normalizationVersion)
        tags = try container.decode([RemoteSharedTag].self, forKey: .tags)
        members = try container.decode([RemoteSharedTagMember].self, forKey: .members)
        urls = try container.decode([RemoteSharedTagURL].self, forKey: .urls)
        groups = try container.decodeIfPresent([RemoteSharedTagGroup].self, forKey: .groups) ?? []
        groupMembers = try container.decodeIfPresent([RemoteSharedTagGroupMember].self, forKey: .groupMembers) ?? []
        groupTags = try container.decodeIfPresent([RemoteSharedTagGroupTag].self, forKey: .groupTags) ?? []
    }
}

struct RemoteSharedTag: Decodable, Sendable {
    let id: String
    let name: String
    let createdAt: String
    let updatedAt: String
    let deletedAt: String?

    enum CodingKeys: String, CodingKey {
        case id
        case name
        case createdAt = "created_at"
        case updatedAt = "updated_at"
        case deletedAt = "deleted_at"
    }
}

struct RemoteSharedTagMember: Decodable, Sendable {
    let tagID: String
    let userID: String
    let displayName: String?
    let role: String
    let status: String
    let createdAt: String
    let updatedAt: String

    enum CodingKeys: String, CodingKey {
        case tagID = "tag_id"
        case userID = "user_id"
        case displayName = "display_name"
        case role
        case status
        case createdAt = "created_at"
        case updatedAt = "updated_at"
    }
}

struct RemoteSharedTagURL: Decodable, Sendable {
    let id: String
    let tagID: String
    let rawURL: String
    let normalizedURL: String
    let normalizationVersion: Int
    let addedBy: String?
    let deletedAt: String?

    init(
        id: String,
        tagID: String,
        rawURL: String,
        normalizedURL: String,
        normalizationVersion: Int = sharedTagNormalizationVersion,
        addedBy: String? = nil,
        deletedAt: String?
    ) {
        self.id = id
        self.tagID = tagID
        self.rawURL = rawURL
        self.normalizedURL = normalizedURL
        self.normalizationVersion = normalizationVersion
        self.addedBy = addedBy
        self.deletedAt = deletedAt
    }

    enum CodingKeys: String, CodingKey {
        case id
        case tagID = "tag_id"
        case rawURL = "raw_url"
        case normalizedURL = "normalized_url"
        case normalizationVersion = "normalization_version"
        case addedBy = "added_by"
        case deletedAt = "deleted_at"
    }
}

struct RemoteSharedTagGroup: Decodable, Sendable {
    let id: String
    let name: String
    let createdAt: String
    let updatedAt: String
    let deletedAt: String?

    enum CodingKeys: String, CodingKey {
        case id
        case name
        case createdAt = "created_at"
        case updatedAt = "updated_at"
        case deletedAt = "deleted_at"
    }
}

struct RemoteSharedTagGroupMember: Decodable, Sendable {
    let groupID: String
    let userID: String
    let displayName: String?
    let role: String
    let status: String
    let createdAt: String
    let updatedAt: String

    enum CodingKeys: String, CodingKey {
        case groupID = "group_id"
        case userID = "user_id"
        case displayName = "display_name"
        case role
        case status
        case createdAt = "created_at"
        case updatedAt = "updated_at"
    }
}

struct RemoteSharedTagGroupTag: Decodable, Sendable {
    let groupID: String
    let tagID: String
    let addedBy: String
    let createdAt: String

    enum CodingKeys: String, CodingKey {
        case groupID = "group_id"
        case tagID = "tag_id"
        case addedBy = "added_by"
        case createdAt = "created_at"
    }
}

struct SharedTagURLNotificationEvent: Equatable, Sendable {
    let remoteTagID: String
    let tagName: String
    let remoteURLID: String
    let addedBy: String?
}

func sharedTagNotificationCandidates(
    beforeTags: [SharedTagSummary],
    beforeEvents: [SharedTagURLNotificationEvent],
    afterEvents: [SharedTagURLNotificationEvent],
    authUserID: String?
) -> [SharedTagURLNotificationEvent] {
    let knownTagIDs = Set(beforeTags.map(\.remoteTagID))
    let knownEventIDs = Set(beforeEvents.map(\.remoteURLID))
    return afterEvents.filter { event in
        knownTagIDs.contains(event.remoteTagID) &&
            !knownEventIDs.contains(event.remoteURLID) &&
            event.addedBy != nil &&
            event.addedBy != authUserID
    }
}

private struct AcceptSharedTagInviteResponse: Decodable {
    let inviteType: String
    let tagName: String?
    let groupName: String?
    let role: String

    enum CodingKeys: String, CodingKey {
        case inviteType = "invite_type"
        case tagName = "tag_name"
        case groupName = "group_name"
        case role
    }
}

private struct TransferSharedTagOwnershipResponse: Decodable {
    let tagID: String
    let previousOwnerUserID: String
    let newOwnerUserID: String

    enum CodingKeys: String, CodingKey {
        case tagID = "tag_id"
        case previousOwnerUserID = "previous_owner_user_id"
        case newOwnerUserID = "new_owner_user_id"
    }
}

private struct PreviewSharedTagInviteResponse: Decodable {
    let inviteType: String
    let tagName: String?
    let groupName: String?
    let role: String?

    enum CodingKeys: String, CodingKey {
        case inviteType = "invite_type"
        case tagName = "tag_name"
        case groupName = "group_name"
        case role
    }
}

private struct CreateSharedTagInviteResponse: Decodable {
    let inviteToken: String
    let expiresAt: String

    enum CodingKeys: String, CodingKey {
        case inviteToken = "invite_token"
        case expiresAt = "expires_at"
    }
}

private struct CreateSharedTagGroupResponse: Decodable {
    let groupID: String
    let groupName: String
    let role: String

    enum CodingKeys: String, CodingKey {
        case groupID = "group_id"
        case groupName = "group_name"
        case role
    }
}

private struct CreateSharedTagGroupInviteResponse: Decodable {
    let inviteToken: String
    let expiresAt: String

    enum CodingKeys: String, CodingKey {
        case inviteToken = "invite_token"
        case expiresAt = "expires_at"
    }
}

struct RemoteSharedTagGroupInviteStatus: Decodable {
    let groupID: String
    let role: String
    let createdAt: String
    let expiresAt: String
    let revokedAt: String?
    let claimedAt: String?
    let status: String

    enum CodingKeys: String, CodingKey {
        case groupID = "group_id"
        case role
        case createdAt = "created_at"
        case expiresAt = "expires_at"
        case revokedAt = "revoked_at"
        case claimedAt = "claimed_at"
        case status
    }
}

private func makeSharedTagCloudEncoder() -> JSONEncoder {
    JSONEncoder()
}

private func makeSharedTagCloudDecoder() -> JSONDecoder {
    JSONDecoder()
}

func parseSupabaseISO8601Date(_ value: String) -> Date? {
    let fractionalFormatter = ISO8601DateFormatter()
    fractionalFormatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    if let date = fractionalFormatter.date(from: value) {
        return date
    }
    return ISO8601DateFormatter().date(from: value)
}

private extension String {
    var nonEmpty: String? {
        isEmpty ? nil : self
    }

    func trimmingTrailingSlashes() -> String {
        var value = self
        while value.hasSuffix("/") {
            value.removeLast()
        }
        return value
    }
}

private extension Data {
    func base64URLEncodedString() -> String {
        base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }
}
