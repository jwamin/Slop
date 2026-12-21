//
//  KeychainStore.swift
//  jossy.tools
//
//  Stores the Claude API key in the Keychain, synced through iCloud Keychain.
//  The key must never be logged, persisted in Core Data, or used in tests/fixtures.
//

import Foundation
import Security

nonisolated enum KeychainError: Error, Equatable {
    case unexpectedStatus(OSStatus)
    case invalidData
}

nonisolated struct KeychainStore: Sendable {
    let service: String
    let account: String
    /// Sync through iCloud Keychain (SPEC §2). Off for tests.
    let synchronizable: Bool

    static let claudeAPIKey = KeychainStore(
        service: AppConfig.keychainService,
        account: AppConfig.keychainAPIKeyAccount,
        synchronizable: true
    )

    private var baseQuery: [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecAttrSynchronizable as String: synchronizable ? kCFBooleanTrue! : kCFBooleanFalse!,
            // Use the modern (iOS-style) keychain on macOS too.
            kSecUseDataProtectionKeychain as String: true,
        ]
    }

    func read() throws -> String? {
        var query = baseQuery
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne

        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        switch status {
        case errSecSuccess:
            guard let data = result as? Data, let value = String(data: data, encoding: .utf8) else {
                throw KeychainError.invalidData
            }
            return value
        case errSecItemNotFound:
            return nil
        default:
            throw KeychainError.unexpectedStatus(status)
        }
    }

    func save(_ value: String) throws {
        let data = Data(value.utf8)
        let update: [String: Any] = [kSecValueData as String: data]
        let status = SecItemUpdate(baseQuery as CFDictionary, update as CFDictionary)

        switch status {
        case errSecSuccess:
            return
        case errSecItemNotFound:
            var add = baseQuery
            add[kSecValueData as String] = data
            add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
            let addStatus = SecItemAdd(add as CFDictionary, nil)
            guard addStatus == errSecSuccess else { throw KeychainError.unexpectedStatus(addStatus) }
        default:
            throw KeychainError.unexpectedStatus(status)
        }
    }

    func delete() throws {
        let status = SecItemDelete(baseQuery as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else {
            throw KeychainError.unexpectedStatus(status)
        }
    }

    var hasValue: Bool {
        (try? read()).flatMap { $0 } != nil
    }
}
