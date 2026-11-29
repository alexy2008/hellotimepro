// ============================================================
// 登录态持久化：refresh token + 用户信息（access token 只在内存）。
//
// 正式签名的构建存钥匙串（Security 框架，kSecClassGenericPassword）。
// ad-hoc 签名的开发构建每次编译 cdhash 都会变，旧钥匙串条目会弹「允许访问」授权框，
// 所以开发构建改存 ~/Library/Application Support/HelloTime Pro/auth.json（权限 0600）。
// ============================================================

import Foundation
import Security

public final class KeychainTokenStore: TokenStore, @unchecked Sendable {
    private let service: String
    private let account = "auth"

    public init(service: String) { self.service = service }

    private var base: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: service,
         kSecAttrAccount as String: account]
    }

    public func load() -> PersistedAuth? {
        var query = base
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var out: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &out) == errSecSuccess, let data = out as? Data else { return nil }
        return try? JSON.decoder.decode(PersistedAuth.self, from: data)
    }

    public func save(_ auth: PersistedAuth) {
        guard let data = try? JSON.encoder.encode(auth) else { return }
        let attrs = [kSecValueData as String: data]
        if SecItemUpdate(base as CFDictionary, attrs as CFDictionary) == errSecItemNotFound {
            var add = base
            add[kSecValueData as String] = data
            add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
            SecItemAdd(add as CFDictionary, nil)
        }
    }

    public func clear() { SecItemDelete(base as CFDictionary) }
}

public final class FileTokenStore: TokenStore, @unchecked Sendable {
    private let url: URL
    public init(directory: URL) {
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        url = directory.appendingPathComponent("auth.json")
    }
    public func load() -> PersistedAuth? {
        guard let d = try? Data(contentsOf: url) else { return nil }
        return try? JSON.decoder.decode(PersistedAuth.self, from: d)
    }
    public func save(_ auth: PersistedAuth) {
        guard let d = try? JSON.encoder.encode(auth) else { return }
        try? d.write(to: url, options: .atomic)
        try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
    }
    public func clear() { try? FileManager.default.removeItem(at: url) }
}

public enum TokenStores {
    /// 当前进程是否 ad-hoc 签名（开发构建）
    public static var isAdHocSigned: Bool {
        var code: SecCode?
        guard SecCodeCopySelf([], &code) == errSecSuccess, let code else { return true }
        var staticCode: SecStaticCode?
        guard SecCodeCopyStaticCode(code, [], &staticCode) == errSecSuccess, let staticCode else { return true }
        var info: CFDictionary?
        guard SecCodeCopySigningInformation(staticCode, SecCSFlags(rawValue: kSecCSSigningInformation), &info) == errSecSuccess,
              let dict = info as? [String: Any] else { return true }
        let flags = (dict[kSecCodeInfoFlags as String] as? UInt32) ?? 0
        return flags & SecCodeSignatureFlags.adhoc.rawValue != 0 || dict[kSecCodeInfoTeamIdentifier as String] == nil
    }

    /// app 用的存储：正式签名走钥匙串，开发构建走应用数据目录
    public static func preferred(bundleID: String) -> (TokenStore, String) {
        if isAdHocSigned {
            let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
                .appendingPathComponent("HelloTime Pro", isDirectory: true)
            return (FileTokenStore(directory: dir), "应用数据目录（开发构建）")
        }
        return (KeychainTokenStore(service: bundleID), "钥匙串")
    }
}
