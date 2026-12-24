import Foundation
import Testing

@testable import Normal

@MainActor
struct EditProtectionPolicyTests {
    private let now = Date(timeIntervalSinceReferenceDate: 800_000_000)

    private var globalKey: Key {
        Key(name: "Desk", type: .qr, rawValue: "GLOBAL")
    }

    private func groupKey(groupID: UUID = UUID()) -> Key {
        Key(name: "Social", type: .qr, rawValue: "GROUP", groupID: groupID)
    }

    @Test func requireKeyWithUsableGlobalKeyIgnoresShields() {
        let keys = [globalKey]

        let blockedState = EditProtectionPolicy.state(
            mode: .requireKey,
            session: .blocked,
            keys: keys,
            activeShieldCount: 0,
            now: now
        )
        #expect(blockedState == .requiresKey)
        #expect(blockedState.isBlocked)

        let endDate = now.addingTimeInterval(.minutes(15))
        let activeTimed = EditProtectionPolicy.state(
            mode: .requireKey,
            session: .timed(endDate: endDate),
            keys: keys,
            activeShieldCount: 3,
            now: now
        )
        #expect(activeTimed == .sessionActive(endDate: endDate))
        #expect(!activeTimed.isBlocked)

        let expiredTimed = EditProtectionPolicy.state(
            mode: .requireKey,
            session: .timed(endDate: now),
            keys: keys,
            activeShieldCount: 0,
            now: now
        )
        #expect(expiredTimed == .requiresKey)

        let permanent = EditProtectionPolicy.state(
            mode: .requireKey,
            session: .permanent,
            keys: keys,
            activeShieldCount: 2,
            now: now
        )
        #expect(permanent == .sessionActive(endDate: nil))
        #expect(!permanent.isBlocked)
    }

    @Test func requireKeyHonorsActiveSessionEvenWithoutUsableGlobalKey() {
        let onlyGroupKey = [groupKey()]
        let nfcOnly = [Key(name: "Tag", type: .nfc, rawValue: "NFC")]
        let ipadCapabilities: [KeyType] = [.qr, .location]
        let endDate = now.addingTimeInterval(.minutes(15))

        #expect(
            EditProtectionPolicy.state(
                mode: .requireKey,
                session: .permanent,
                keys: onlyGroupKey,
                activeShieldCount: 2,
                now: now
            ) == .sessionActive(endDate: nil))
        #expect(
            EditProtectionPolicy.state(
                mode: .requireKey,
                session: .permanent,
                keys: [],
                activeShieldCount: 0,
                now: now
            ) == .sessionActive(endDate: nil))
        #expect(
            EditProtectionPolicy.state(
                mode: .requireKey,
                session: .timed(endDate: endDate),
                keys: nfcOnly,
                activeShieldCount: 2,
                now: now,
                availableKeyTypes: ipadCapabilities
            ) == .sessionActive(endDate: endDate))
        #expect(
            EditProtectionPolicy.state(
                mode: .requireKey,
                session: .timed(endDate: now),
                keys: onlyGroupKey,
                activeShieldCount: 2,
                now: now
            ) == .requiresUnblockAll)
    }

    @Test func requireKeyWithoutUsableGlobalKeyFallsBackToUnblockAllRules() {
        #expect(
            EditProtectionPolicy.state(
                mode: .requireKey,
                session: .blocked,
                keys: [],
                activeShieldCount: 0,
                now: now
            ) == .open)
        #expect(
            EditProtectionPolicy.state(
                mode: .requireKey,
                session: .blocked,
                keys: [],
                activeShieldCount: 2,
                allowWhenNoKeys: false,
                now: now
            ) == .requiresUnblockAll)
        #expect(
            EditProtectionPolicy.state(
                mode: .requireKey,
                session: .blocked,
                keys: [],
                activeShieldCount: 2,
                allowWhenNoKeys: true,
                now: now
            ) == .open)

        let onlyGroupKey = [groupKey()]
        #expect(
            EditProtectionPolicy.state(
                mode: .requireKey,
                session: .blocked,
                keys: onlyGroupKey,
                activeShieldCount: 0,
                now: now
            ) == .open)
        #expect(
            EditProtectionPolicy.state(
                mode: .requireKey,
                session: .blocked,
                keys: onlyGroupKey,
                activeShieldCount: 1,
                allowWhenNoKeys: false,
                now: now
            ) == .requiresUnblockAll)
        #expect(
            EditProtectionPolicy.state(
                mode: .requireKey,
                session: .blocked,
                keys: onlyGroupKey,
                activeShieldCount: 1,
                allowWhenNoKeys: true,
                now: now
            ) == .open)
    }

    @Test func unblockAllModeDependsOnlyOnActiveShieldsAndAllowWhenNoKeys() {
        let keys = [globalKey]

        #expect(
            EditProtectionPolicy.state(
                mode: .unblockAll,
                session: .permanent,
                keys: keys,
                activeShieldCount: 0,
                now: now
            ) == .open)
        #expect(
            EditProtectionPolicy.state(
                mode: .unblockAll,
                session: .permanent,
                keys: keys,
                activeShieldCount: 1,
                allowWhenNoKeys: true,
                now: now
            ) == .requiresUnblockAll)
        #expect(
            EditProtectionPolicy.state(
                mode: .unblockAll,
                session: .blocked,
                keys: [],
                activeShieldCount: 1,
                allowWhenNoKeys: true,
                now: now
            ) == .open)
        #expect(
            EditProtectionPolicy.state(
                mode: .unblockAll,
                session: .blocked,
                keys: [],
                activeShieldCount: 1,
                allowWhenNoKeys: false,
                now: now
            ) == .requiresUnblockAll)
    }

    @Test func modeChangeAccessGuardsOnlyDowngradesFromRequireKey() {
        let keys = [globalKey]
        let endDate = now.addingTimeInterval(.minutes(15))

        #expect(
            EditProtectionPolicy.modeChangeAccess(
                from: .unblockAll,
                to: .requireKey,
                session: .blocked,
                keys: keys,
                activeShieldCount: 3,
                now: now
            ) == .open)
        #expect(
            EditProtectionPolicy.modeChangeAccess(
                from: .requireKey,
                to: .requireKey,
                session: .blocked,
                keys: keys,
                activeShieldCount: 3,
                now: now
            ) == .open)
        #expect(
            EditProtectionPolicy.modeChangeAccess(
                from: .requireKey,
                to: .unblockAll,
                session: .blocked,
                keys: keys,
                activeShieldCount: 0,
                now: now
            ) == .requiresKey)
        #expect(
            EditProtectionPolicy.modeChangeAccess(
                from: .requireKey,
                to: .unblockAll,
                session: .timed(endDate: endDate),
                keys: keys,
                activeShieldCount: 0,
                now: now
            ) == .sessionActive(endDate: endDate))
        #expect(
            EditProtectionPolicy.modeChangeAccess(
                from: .requireKey,
                to: .unblockAll,
                session: .timed(endDate: now),
                keys: keys,
                activeShieldCount: 0,
                now: now
            ) == .requiresKey)
        #expect(
            EditProtectionPolicy.modeChangeAccess(
                from: .requireKey,
                to: .unblockAll,
                session: .blocked,
                keys: [],
                activeShieldCount: 2,
                now: now
            ) == .requiresUnblockAll)
    }

    @Test func unsupportedDeviceKeysFallBackToShieldProtection() {
        let nfcOnly = [Key(name: "Tag", type: .nfc, rawValue: "NFC")]
        let ipadCapabilities: [KeyType] = [.qr, .location]

        #expect(
            EditProtectionPolicy.state(
                mode: .requireKey,
                session: .blocked,
                keys: nfcOnly,
                activeShieldCount: 0,
                now: now,
                availableKeyTypes: ipadCapabilities
            ) == .open)
        #expect(
            EditProtectionPolicy.state(
                mode: .requireKey,
                session: .blocked,
                keys: nfcOnly,
                activeShieldCount: 2,
                allowWhenNoKeys: true,
                now: now,
                availableKeyTypes: ipadCapabilities
            ) == .requiresUnblockAll)
    }
}
