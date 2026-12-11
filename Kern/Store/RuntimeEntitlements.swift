//
//  RuntimeEntitlements.swift
//  Kern
//
//  CloudKit and iCloud key-value storage abort the process when the app is
//  not signed with their entitlements (simulator test hosts, unsigned dev
//  builds). Everything optional that depends on them asks here first and
//  quietly does without when the answer is no.
//

import Foundation
import Security

enum RuntimeEntitlements {
    private typealias CreateFn = @convention(c) (CFAllocator?) -> CFTypeRef?
    private typealias CopyFn = @convention(c) (CFTypeRef, CFString, UnsafeMutablePointer<Unmanaged<CFError>?>?) -> CFTypeRef?

    /// The value of an entitlement on this running process, or nil if absent.
    /// `SecTask` ships in Security.framework on every platform but is only
    /// declared for macOS, so it is looked up by name.
    static func value(for key: String) -> Any? {
        guard let handle = dlopen(nil, RTLD_NOW),
              let create = dlsym(handle, "SecTaskCreateFromSelf"),
              let copy = dlsym(handle, "SecTaskCopyValueForEntitlement") else { return nil }
        let createFn = unsafeBitCast(create, to: CreateFn.self)
        let copyFn = unsafeBitCast(copy, to: CopyFn.self)
        guard let task = createFn(nil) else { return nil }
        return copyFn(task, key as CFString, nil)
    }

    static func has(_ key: String) -> Bool { value(for: key) != nil }

    static var hasCloudKit: Bool {
        (value(for: "com.apple.developer.icloud-services") as? [String])?.contains { $0.hasPrefix("CloudKit") } ?? false
    }

    static var hasKeyValueStore: Bool { has("com.apple.developer.ubiquity-kvstore-identifier") }

    static var hasSuiteKeychainGroup: Bool {
        (value(for: "keychain-access-groups") as? [String])?.contains { $0.hasSuffix("com.blainemiller.suite") } ?? false
    }
}
