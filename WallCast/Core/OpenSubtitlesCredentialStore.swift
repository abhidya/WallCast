//  OpenSubtitlesCredentialStore.swift
//  WallCast
//  MIT License

import Foundation
import Security

protocol OpenSubtitlesCredentialStore {
    func loadPassword(for username: String) -> String
    func savePassword(_ password: String, for username: String) throws
    func deletePassword(for username: String) throws
}

enum OpenSubtitlesCredentialStoreError: LocalizedError {
    case keychainStatus(OSStatus)

    var errorDescription: String? {
        switch self {
        case .keychainStatus(let status):
            return "Could not save OpenSubtitles password in Keychain (status \(status))."
        }
    }
}

struct KeychainOpenSubtitlesCredentialStore: OpenSubtitlesCredentialStore {
    private let service = "org.wallmapper.WallCast.OpenSubtitles"

    func loadPassword(for username: String) -> String {
        let account = normalized(username)
        guard !account.isEmpty else { return "" }

        var query = baseQuery(for: account)
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        query[kSecReturnData as String] = kCFBooleanTrue

        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        guard status == errSecSuccess,
              let data = result as? Data,
              let password = String(data: data, encoding: .utf8) else {
            return ""
        }
        return password
    }

    func savePassword(_ password: String, for username: String) throws {
        let account = normalized(username)
        guard !account.isEmpty else { return }
        guard !password.isEmpty else {
            try deletePassword(for: account)
            return
        }

        let data = Data(password.utf8)
        let query = baseQuery(for: account)
        let update: [String: Any] = [kSecValueData as String: data]
        let updateStatus = SecItemUpdate(query as CFDictionary, update as CFDictionary)

        if updateStatus == errSecSuccess { return }
        if updateStatus != errSecItemNotFound {
            throw OpenSubtitlesCredentialStoreError.keychainStatus(updateStatus)
        }

        var addQuery = query
        addQuery[kSecValueData as String] = data
        addQuery[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly

        let addStatus = SecItemAdd(addQuery as CFDictionary, nil)
        if addStatus != errSecSuccess {
            throw OpenSubtitlesCredentialStoreError.keychainStatus(addStatus)
        }
    }

    func deletePassword(for username: String) throws {
        let account = normalized(username)
        guard !account.isEmpty else { return }

        let status = SecItemDelete(baseQuery(for: account) as CFDictionary)
        if status != errSecSuccess && status != errSecItemNotFound {
            throw OpenSubtitlesCredentialStoreError.keychainStatus(status)
        }
    }

    private func baseQuery(for account: String) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
    }

    private func normalized(_ username: String) -> String {
        username.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
