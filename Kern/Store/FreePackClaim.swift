//
//  FreePackClaim.swift
//  Kern
//
//  Every player may claim ONE world pack free, of their choice. The claim is
//  one-time and never changed once made. It is kept in two places so it
//  survives a reinstall and follows the player to their other devices: the
//  keychain (survives deleting the app) and iCloud key-value storage (syncs).
//  It is local entitlement only; there is no StoreKit product behind it.
//

import Foundation
import Security

/// One place a claim can live. Tests use an in-memory one.
protocol ClaimBackend: Sendable {
    func read() -> String?
    func write(_ slug: String)
}

final class InMemoryClaimBackend: ClaimBackend, @unchecked Sendable {
    private let lock = NSLock()
    private var value: String?
    init(_ value: String? = nil) { self.value = value }
    func read() -> String? { lock.withLock { value } }
    func write(_ slug: String) { lock.withLock { value = slug } }
}

struct KeychainClaimBackend: ClaimBackend {
    var service = "com.blainemiller.Kern.freepack"

    private var query: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: service,
         kSecAttrAccount as String: "claim"]
    }

    func read() -> String? {
        var q = query
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var out: CFTypeRef?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let data = out as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    func write(_ slug: String) {
        let data = Data(slug.utf8)
        if SecItemUpdate(query as CFDictionary, [kSecValueData as String: data] as CFDictionary) == errSecSuccess { return }
        var add = query
        add[kSecValueData as String] = data
        add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
        SecItemAdd(add as CFDictionary, nil)
    }
}

struct UbiquitousClaimBackend: ClaimBackend {
    var key = "kern.freepack.claim"

    func read() -> String? {
        guard RuntimeEntitlements.hasKeyValueStore else { return nil }
        return NSUbiquitousKeyValueStore.default.string(forKey: key)
    }

    func write(_ slug: String) {
        guard RuntimeEntitlements.hasKeyValueStore else { return }
        NSUbiquitousKeyValueStore.default.set(slug, forKey: key)
        NSUbiquitousKeyValueStore.default.synchronize()
    }
}

/// A local copy, so a pick still holds on a build where the keychain or iCloud
/// are unavailable (unsigned test hosts). It does not survive a reinstall.
struct DefaultsClaimBackend: ClaimBackend, @unchecked Sendable {
    var defaults: UserDefaults = .standard
    var key = "kern.freepack.claim"
    func read() -> String? { defaults.string(forKey: key) }
    func write(_ slug: String) { defaults.set(slug, forKey: key) }
}

/// The claim, reconciled across backends. Backends are listed in priority
/// order: the first one that holds a claim wins, and is copied into the rest,
/// so a reinstall (keychain survives) or a new device (iCloud) both resolve to
/// the same single pack.
struct FreePackClaim: Sendable {
    private let backends: [any ClaimBackend]

    init(backends: [any ClaimBackend] = [KeychainClaimBackend(), UbiquitousClaimBackend(), DefaultsClaimBackend()]) {
        self.backends = backends
    }

    /// The claimed pack, if any. Unknown slugs (a future pack on an old build) read as no claim.
    func current() -> WorldPack? {
        guard let slug = backends.lazy.compactMap({ $0.read() }).first else { return nil }
        let pack = WorldPack(rawValue: slug)
        if pack != nil { backends.forEach { if $0.read() != slug { $0.write(slug) } } }
        return pack
    }

    /// Claims `pack` unless a claim already exists. Never changes a claim.
    @discardableResult
    func claim(_ pack: WorldPack) -> Bool {
        guard backends.allSatisfy({ $0.read() == nil }) else { return false }
        backends.forEach { $0.write(pack.rawValue) }
        return true
    }
}
