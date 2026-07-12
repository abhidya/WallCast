//  OpenSubtitlesClient.swift
//  WallCast
//  MIT License

import Foundation

struct OpenSubtitlesSettings: Codable, Equatable {
    var apiKey: String = ""
    var username: String = ""
    var languages: String = "en"
    var autoSearchFilenames = true
    var includeHearingImpaired = true
    var includeMachineTranslated = false

    init(
        apiKey: String = "",
        username: String = "",
        languages: String = "en",
        autoSearchFilenames: Bool = true,
        includeHearingImpaired: Bool = true,
        includeMachineTranslated: Bool = false
    ) {
        self.apiKey = apiKey
        self.username = username
        self.languages = languages
        self.autoSearchFilenames = autoSearchFilenames
        self.includeHearingImpaired = includeHearingImpaired
        self.includeMachineTranslated = includeMachineTranslated
    }

    private enum CodingKeys: String, CodingKey {
        case apiKey
        case username
        case languages
        case autoSearchFilenames
        case includeHearingImpaired
        case includeMachineTranslated
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        apiKey = (try? container.decode(String.self, forKey: .apiKey)) ?? ""
        username = (try? container.decode(String.self, forKey: .username)) ?? ""
        languages = (try? container.decode(String.self, forKey: .languages)) ?? "en"
        autoSearchFilenames = (try? container.decode(Bool.self, forKey: .autoSearchFilenames)) ?? true
        includeHearingImpaired = (try? container.decode(Bool.self, forKey: .includeHearingImpaired)) ?? true
        includeMachineTranslated = (try? container.decode(Bool.self, forKey: .includeMachineTranslated)) ?? false
    }

    var hasAPIKey: Bool {
        !apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var hasUsername: Bool {
        !username.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var normalizedLanguages: String {
        let codes = languages
            .split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
            .filter { !$0.isEmpty }
        return Array(Set(codes)).sorted().joined(separator: ",")
    }
}

protocol OpenSubtitlesSettingsStore {
    func load() -> OpenSubtitlesSettings
    func save(_ settings: OpenSubtitlesSettings)
}

struct UserDefaultsOpenSubtitlesSettingsStore: OpenSubtitlesSettingsStore {
    let defaults: UserDefaults
    let key: String

    init(
        defaults: UserDefaults = .standard,
        key: String = "wallcast.opensubtitles.settings.v1"
    ) {
        self.defaults = defaults
        self.key = key
    }

    func load() -> OpenSubtitlesSettings {
        guard let data = defaults.data(forKey: key),
              let settings = try? JSONDecoder().decode(OpenSubtitlesSettings.self, from: data) else {
            return OpenSubtitlesSettings()
        }
        return settings
    }

    func save(_ settings: OpenSubtitlesSettings) {
        guard let data = try? JSONEncoder().encode(settings) else { return }
        defaults.set(data, forKey: key)
    }
}

enum OpenSubtitlesError: LocalizedError {
    case missingAPIKey
    case missingCredentials
    case missingFileID
    case badStatus(Int)
    case emptyQuery
    case missingDownloadLink

    var errorDescription: String? {
        switch self {
        case .missingAPIKey:
            return "Add an OpenSubtitles API key to search subtitles."
        case .missingCredentials:
            return "Add OpenSubtitles username and password to load subtitles."
        case .missingFileID:
            return "This subtitle result cannot be downloaded."
        case .badStatus(let statusCode):
            return "OpenSubtitles returned HTTP \(statusCode)."
        case .emptyQuery:
            return "No filename was available for subtitle search."
        case .missingDownloadLink:
            return "OpenSubtitles did not return a subtitle download link."
        }
    }
}

struct OpenSubtitlesSubtitle: Identifiable, Equatable {
    let subtitleID: String
    let language: String
    let fileID: Int?
    let fileName: String
    let release: String
    let downloadCount: Int
    let ratings: Double
    let points: Int
    let fromTrusted: Bool
    let hd: Bool
    let hearingImpaired: Bool
    let aiTranslated: Bool
    let machineTranslated: Bool
    let moviehashMatch: Bool
    let webpageURL: URL?
    let score: Int

    var id: String {
        if !subtitleID.isEmpty { return subtitleID }
        if let fileID { return String(fileID) }
        return fileName
    }

    var title: String {
        if !release.isEmpty { return release }
        return fileName.isEmpty ? "Untitled subtitle" : fileName
    }

    var qualityLabels: [String] {
        var labels: [String] = []
        if moviehashMatch { labels.append("Exact") }
        if fromTrusted { labels.append("Trusted") }
        if hd { labels.append("HD") }
        if hearingImpaired { labels.append("Hearing impaired") }
        if aiTranslated { labels.append("AI translated") }
        if machineTranslated { labels.append("Machine translated") }
        return labels
    }
}

struct OpenSubtitlesCredentials: Equatable {
    let username: String
    let password: String

    var isComplete: Bool {
        !username.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
            !password.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
}

struct OpenSubtitlesSession: Equatable {
    let token: String
    let baseURL: URL
    let allowedDownloads: Int?
    let remainingDownloads: Int?
}

struct DownloadedSubtitle: Equatable {
    let data: Data
    let fileName: String
    let remainingDownloads: Int?
    let message: String?
}

final class OpenSubtitlesClient {
    var baseURL = URL(string: "https://api.opensubtitles.com/api/v1")!
    var userAgent = "WallCast v1.0"
    var httpClient: any HTTPClient
    private var session: OpenSubtitlesSession?

    init(
        baseURL: URL = URL(string: "https://api.opensubtitles.com/api/v1")!,
        userAgent: String = "WallCast v1.0",
        httpClient: any HTTPClient = URLSessionHTTPClient.shared
    ) {
        self.baseURL = baseURL
        self.userAgent = userAgent
        self.httpClient = httpClient
    }

    /// Download with automatic login, session reuse, and 401 reset.
    func downloadAuthenticated(
        _ subtitle: OpenSubtitlesSubtitle,
        credentials: OpenSubtitlesCredentials,
        settings: OpenSubtitlesSettings
    ) async throws -> DownloadedSubtitle {
        if session == nil {
            session = try await login(credentials: credentials, settings: settings)
        }
        guard let session else { throw OpenSubtitlesError.missingCredentials }
        do {
            return try await download(subtitle, settings: settings, session: session)
        } catch let err as OpenSubtitlesError {
            if case .badStatus(401) = err { self.session = nil }
            throw err
        }
    }

    func invalidateSession() {
        session = nil
    }

    func search(
        query: String,
        settings: OpenSubtitlesSettings,
        session: OpenSubtitlesSession? = nil
    ) async throws -> [OpenSubtitlesSubtitle] {
        let trimmedQuery = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedQuery.isEmpty else { throw OpenSubtitlesError.emptyQuery }
        guard settings.hasAPIKey else { throw OpenSubtitlesError.missingAPIKey }

        let requestBaseURL = (session ?? self.session)?.baseURL ?? baseURL
        var components = URLComponents(
            url: requestBaseURL.appendingPathComponent("subtitles"),
            resolvingAgainstBaseURL: false
        )
        let machineTranslated = settings.includeMachineTranslated ? "include" : "exclude"
        let hearingImpaired = settings.includeHearingImpaired ? "include" : "exclude"
        components?.queryItems = [
            URLQueryItem(name: "ai_translated", value: "include"),
            URLQueryItem(name: "foreign_parts_only", value: "include"),
            URLQueryItem(name: "hearing_impaired", value: hearingImpaired),
            URLQueryItem(name: "languages", value: settings.normalizedLanguages.isEmpty ? "en" : settings.normalizedLanguages),
            URLQueryItem(name: "machine_translated", value: machineTranslated),
            URLQueryItem(name: "order_by", value: "download_count"),
            URLQueryItem(name: "order_direction", value: "desc"),
            URLQueryItem(name: "query", value: trimmedQuery.lowercased()),
            URLQueryItem(name: "trusted_sources", value: "include"),
            URLQueryItem(name: "type", value: "all"),
        ]

        guard let url = components?.url else { throw OpenSubtitlesError.emptyQuery }
        var request = URLRequest(url: url)
        request.setValue(settings.apiKey.trimmingCharacters(in: .whitespacesAndNewlines), forHTTPHeaderField: "Api-Key")
        request.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if let token = session?.token, !token.isEmpty {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }

        let (data, response) = try await httpClient.data(for: request)
        if let http = response as? HTTPURLResponse,
           !(200..<300).contains(http.statusCode) {
            throw OpenSubtitlesError.badStatus(http.statusCode)
        }

        let decoded = try JSONDecoder().decode(OpenSubtitlesResponse.self, from: data)
        return SubtitleSearch.ranked(decoded.subtitles, query: trimmedQuery)
    }

    func login(credentials: OpenSubtitlesCredentials, settings: OpenSubtitlesSettings) async throws -> OpenSubtitlesSession {
        guard settings.hasAPIKey else { throw OpenSubtitlesError.missingAPIKey }
        guard credentials.isComplete else { throw OpenSubtitlesError.missingCredentials }

        var request = URLRequest(url: baseURL.appendingPathComponent("login"))
        request.httpMethod = "POST"
        request.setValue(settings.apiKey.trimmingCharacters(in: .whitespacesAndNewlines), forHTTPHeaderField: "Api-Key")
        request.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.httpBody = try JSONEncoder().encode([
            "username": credentials.username.trimmingCharacters(in: .whitespacesAndNewlines),
            "password": credentials.password,
        ])

        let (data, response) = try await httpClient.data(for: request)
        try validate(response: response)
        let decoded = try JSONDecoder().decode(OpenSubtitlesLoginResponse.self, from: data)
        return OpenSubtitlesSession(
            token: decoded.token,
            baseURL: Self.baseURL(fromHost: decoded.baseURL) ?? baseURL,
            allowedDownloads: decoded.user?.allowedDownloads,
            remainingDownloads: decoded.user?.remainingDownloads ?? decoded.user?.allowedDownloads
        )
    }

    func download(
        _ subtitle: OpenSubtitlesSubtitle,
        settings: OpenSubtitlesSettings,
        session: OpenSubtitlesSession
    ) async throws -> DownloadedSubtitle {
        guard settings.hasAPIKey else { throw OpenSubtitlesError.missingAPIKey }
        guard let fileID = subtitle.fileID else { throw OpenSubtitlesError.missingFileID }

        var request = URLRequest(url: session.baseURL.appendingPathComponent("download"))
        request.httpMethod = "POST"
        request.setValue(settings.apiKey.trimmingCharacters(in: .whitespacesAndNewlines), forHTTPHeaderField: "Api-Key")
        request.setValue("Bearer \(session.token)", forHTTPHeaderField: "Authorization")
        request.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.httpBody = try JSONEncoder().encode(OpenSubtitlesDownloadRequest(
            fileID: fileID,
            fileName: subtitle.downloadFileName
        ))

        let (data, response) = try await httpClient.data(for: request)
        try validate(response: response)
        let decoded = try JSONDecoder().decode(OpenSubtitlesDownloadResponse.self, from: data)
        guard let link = decoded.link, let url = URL(string: link) else {
            throw OpenSubtitlesError.missingDownloadLink
        }

        var fileRequest = URLRequest(url: url)
        fileRequest.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        let (subtitleData, fileResponse) = try await httpClient.data(for: fileRequest)
        try validate(response: fileResponse)

        return DownloadedSubtitle(
            data: subtitleData,
            fileName: decoded.fileName ?? subtitle.downloadFileName,
            remainingDownloads: decoded.remaining,
            message: decoded.message
        )
    }

    private func validate(response: URLResponse) throws {
        guard let http = response as? HTTPURLResponse else { return }
        guard (200..<300).contains(http.statusCode) else {
            throw OpenSubtitlesError.badStatus(http.statusCode)
        }
    }

    private static func baseURL(fromHost host: String?) -> URL? {
        guard let host, !host.isEmpty else { return nil }
        let trimmed = host.trimmingCharacters(in: .whitespacesAndNewlines)
        let normalized = URL(string: trimmed)?.host ?? trimmed.split(separator: "/").first.map(String.init) ?? trimmed
        var components = URLComponents()
        components.scheme = "https"
        components.host = normalized
        components.path = "/api/v1"
        return components.url
    }
}

private extension OpenSubtitlesSubtitle {
    var downloadFileName: String {
        let candidate = fileName.isEmpty ? "\(id).srt" : fileName
        let clean = candidate
            .components(separatedBy: CharacterSet(charactersIn: "/:\\?%*|\"<>"))
            .joined(separator: "-")
        return clean.lowercased().hasSuffix(".srt") ? clean : "\(clean).srt"
    }
}

private struct OpenSubtitlesLoginResponse: Decodable {
    let token: String
    let baseURL: String?
    let user: User?

    enum CodingKeys: String, CodingKey {
        case token
        case baseURL = "base_url"
        case user
    }

    struct User: Decodable {
        let allowedDownloads: Int?
        let remainingDownloads: Int?

        enum CodingKeys: String, CodingKey {
            case allowedDownloads = "allowed_downloads"
            case remainingDownloads = "remaining_downloads"
        }
    }
}

private struct OpenSubtitlesDownloadRequest: Encodable {
    let fileID: Int
    let subFormat = "srt"
    let fileName: String

    enum CodingKeys: String, CodingKey {
        case fileID = "file_id"
        case subFormat = "sub_format"
        case fileName = "file_name"
    }
}

private struct OpenSubtitlesDownloadResponse: Decodable {
    let link: String?
    let fileName: String?
    let remaining: Int?
    let message: String?

    enum CodingKeys: String, CodingKey {
        case link
        case fileName = "file_name"
        case remaining
        case remainingDownloads = "remaining_downloads"
        case message
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        link = container.decodeFlexibleString(forKey: .link)
        fileName = container.decodeFlexibleString(forKey: .fileName)
        remaining = container.decodeFlexibleInt(forKey: .remaining)
            ?? container.decodeFlexibleInt(forKey: .remainingDownloads)
        message = container.decodeFlexibleString(forKey: .message)
    }
}

private struct OpenSubtitlesResponse: Decodable {
    private let data: [Entry]

    var subtitles: [OpenSubtitlesSubtitle] {
        data.compactMap(\.subtitle)
    }

    private struct Entry: Decodable {
        let attributes: Attributes

        var subtitle: OpenSubtitlesSubtitle? {
            let firstFile = attributes.files.first
            return OpenSubtitlesSubtitle(
                subtitleID: attributes.subtitleID,
                language: attributes.language,
                fileID: firstFile?.fileID,
                fileName: firstFile?.fileName ?? attributes.release,
                release: attributes.release,
                downloadCount: attributes.downloadCount,
                ratings: attributes.ratings,
                points: attributes.points,
                fromTrusted: attributes.fromTrusted,
                hd: attributes.hd,
                hearingImpaired: attributes.hearingImpaired,
                aiTranslated: attributes.aiTranslated,
                machineTranslated: attributes.machineTranslated,
                moviehashMatch: attributes.moviehashMatch,
                webpageURL: attributes.url.flatMap(URL.init(string:)),
                score: 0
            )
        }
    }

    private struct Attributes: Decodable {
        let subtitleID: String
        let language: String
        let release: String
        let downloadCount: Int
        let ratings: Double
        let points: Int
        let fromTrusted: Bool
        let hd: Bool
        let hearingImpaired: Bool
        let aiTranslated: Bool
        let machineTranslated: Bool
        let moviehashMatch: Bool
        let url: String?
        let files: [File]

        enum CodingKeys: String, CodingKey {
            case subtitleID = "subtitle_id"
            case language
            case release
            case downloadCount = "download_count"
            case ratings
            case points
            case fromTrusted = "from_trusted"
            case hd
            case hearingImpaired = "hearing_impaired"
            case aiTranslated = "ai_translated"
            case machineTranslated = "machine_translated"
            case moviehashMatch = "moviehash_match"
            case url
            case files
        }

        init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            subtitleID = container.decodeFlexibleString(forKey: .subtitleID) ?? ""
            language = container.decodeFlexibleString(forKey: .language) ?? ""
            release = container.decodeFlexibleString(forKey: .release) ?? ""
            downloadCount = container.decodeFlexibleInt(forKey: .downloadCount) ?? 0
            ratings = container.decodeFlexibleDouble(forKey: .ratings) ?? 0
            points = container.decodeFlexibleInt(forKey: .points) ?? 0
            fromTrusted = (try? container.decode(Bool.self, forKey: .fromTrusted)) ?? false
            hd = (try? container.decode(Bool.self, forKey: .hd)) ?? false
            hearingImpaired = (try? container.decode(Bool.self, forKey: .hearingImpaired)) ?? false
            aiTranslated = (try? container.decode(Bool.self, forKey: .aiTranslated)) ?? false
            machineTranslated = (try? container.decode(Bool.self, forKey: .machineTranslated)) ?? false
            moviehashMatch = (try? container.decode(Bool.self, forKey: .moviehashMatch)) ?? false
            url = container.decodeFlexibleString(forKey: .url)
            files = (try? container.decode([File].self, forKey: .files)) ?? []
        }
    }

    private struct File: Decodable {
        let fileID: Int?
        let fileName: String

        enum CodingKeys: String, CodingKey {
            case fileID = "file_id"
            case fileName = "file_name"
        }

        init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            fileID = container.decodeFlexibleInt(forKey: .fileID)
            fileName = container.decodeFlexibleString(forKey: .fileName) ?? ""
        }
    }
}
