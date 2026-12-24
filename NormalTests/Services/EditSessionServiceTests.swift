import Foundation
import Testing

@testable import Normal

@MainActor
struct EditSessionServiceTests {
    private final class Clock {
        var now = Date(timeIntervalSinceReferenceDate: 800_000_000)
    }

    private func makeService() throws -> (service: EditSessionService, suiteName: String, defaults: UserDefaults, clock: Clock) {
        let clock = Clock()
        let suiteName = "edit-session-test-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        return (EditSessionService(defaults: defaults, clock: { clock.now }), suiteName, defaults, clock)
    }

    private func globalGrant() throws -> EditUnblockGrant {
        try #require(EditUnblockGrant(proof: KeyProof(keyGroupID: nil)))
    }

    @Test func startsBlockedByDefault() throws {
        let (service, suite, defaults, _) = try makeService()
        defer { defaults.removePersistentDomain(forName: suite) }

        #expect(service.state == .blocked)
    }

    @Test func timedUnblockActivatesPersistsAndExpiresWhenClockAdvances() throws {
        let (service, suite, defaults, clock) = try makeService()
        defer { defaults.removePersistentDomain(forName: suite) }
        let start = clock.now
        let expectedEnd = start.addingTimeInterval(.minutes(15))

        service.unblock(for: .timed(.fifteenMinutes), grant: try globalGrant())

        #expect(service.state == .timed(endDate: expectedEnd))

        let restored = EditSessionService(defaults: defaults, clock: { clock.now })
        #expect(restored.state == .timed(endDate: expectedEnd))

        clock.now = expectedEnd
        let afterExpiry = EditSessionService(defaults: defaults, clock: { clock.now })
        #expect(afterExpiry.state == .blocked)

        service.refresh()
        #expect(service.state == .blocked)
    }

    @Test(.timeLimit(.minutes(5)))
    func timedUnblockEndsOnItsOwn() async throws {
        let suite = "edit-session-test-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        var reads = 0
        let clock: () -> Date = {
            reads += 1
            if reads == 1 {
                return .now
            }
            return Date.now.addingTimeInterval(TimedUnblockDuration.fifteenMinutes.timeInterval - 0.05)
        }
        let service = EditSessionService(defaults: defaults, clock: clock)

        service.unblock(for: .timed(.fifteenMinutes), grant: try globalGrant())

        while service.state != .blocked {
            try await Task.sleep(for: .milliseconds(20))
        }

        #expect(service.state == .blocked)
        #expect(EditSessionService(defaults: defaults, clock: clock).state == .blocked)
    }

    @Test func permanentUnblockPersistsUntilManuallyBlocked() throws {
        let (service, suite, defaults, clock) = try makeService()
        defer { defaults.removePersistentDomain(forName: suite) }

        service.unblock(for: .permanent, grant: try globalGrant())

        #expect(service.state == .permanent)

        clock.now = clock.now.addingTimeInterval(.days(7))
        let restored = EditSessionService(defaults: defaults, clock: { clock.now })
        #expect(restored.state == .permanent)

        restored.block()
        #expect(restored.state == .blocked)
        #expect(EditSessionService(defaults: defaults, clock: { clock.now }).state == .blocked)
    }

    @Test func editUnblockGrantRejectsGroupScopedKeyProof() {
        #expect(EditUnblockGrant(proof: KeyProof(keyGroupID: UUID())) == nil)
        #expect(EditUnblockGrant(proof: KeyProof(keyGroupID: nil)) != nil)
    }

    @Test func emergencyAccessUnblocksEditingWithoutAKeyProof() throws {
        let (service, suite, defaults, clock) = try makeService()
        defer { defaults.removePersistentDomain(forName: suite) }

        service.grantEmergencyAccess()

        #expect(service.state == .permanent)
        #expect(EditSessionService(defaults: defaults, clock: { clock.now }).state == .permanent)
    }

    @Test func accessReflectsLiveSessionAndClock() throws {
        let (service, suite, defaults, clock) = try makeService()
        defer { defaults.removePersistentDomain(forName: suite) }
        let keys = [Key(name: "Desk", type: .qr, rawValue: "GLOBAL")]

        #expect(service.access(mode: .requireKey, keys: keys, activeShieldCount: 0) == .requiresKey)

        service.unblock(for: .timed(.fifteenMinutes), grant: try globalGrant())
        #expect(
            service.access(mode: .requireKey, keys: keys, activeShieldCount: 3)
                == .sessionActive(endDate: clock.now.addingTimeInterval(.minutes(15)))
        )

        clock.now = clock.now.addingTimeInterval(.minutes(15))
        #expect(service.access(mode: .requireKey, keys: keys, activeShieldCount: 0) == .requiresKey)
    }
}
