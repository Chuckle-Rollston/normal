import Foundation
import Observation

struct EditUnblockGrant: Identifiable {
    let id = UUID()

    init?(proof: KeyProof) {
        guard proof.coversAllApps else { return nil }
    }
}

@MainActor
@Observable
final class EditSessionService {
    private static let modeKey = "editSession.mode"
    private static let endDateKey = "editSession.endDate"
    private static let timedValue = "timed"
    private static let permanentValue = "permanent"

    private let defaults: UserDefaults
    private let clock: () -> Date
    @ObservationIgnored private var expirationTask: Task<Void, Never>?

    private(set) var state: EditSessionState = .blocked

    init(
        defaults: UserDefaults = .standard,
        clock: @escaping () -> Date = { .now }
    ) {
        self.defaults = defaults
        self.clock = clock
        restoreState()
    }

    func unblock(for length: UnblockLength, grant _: EditUnblockGrant) {
        switch length {
        case .timed(let duration):
            let endDate = clock().addingTimeInterval(duration.timeInterval)
            state = .timed(endDate: endDate)
            defaults.set(Self.timedValue, forKey: Self.modeKey)
            defaults.set(endDate.timeIntervalSinceReferenceDate, forKey: Self.endDateKey)
            scheduleExpiration(at: endDate)
        case .permanent:
            activatePermanentSession()
        }
    }

    func grantEmergencyAccess() {
        activatePermanentSession()
    }

    func block() {
        cancelExpiration()
        state = .blocked
        defaults.removeObject(forKey: Self.modeKey)
        defaults.removeObject(forKey: Self.endDateKey)
    }

    func refresh() {
        if case .timed(let endDate) = state {
            scheduleExpiration(at: endDate)
        }
    }

    func access(
        mode: EditProtectionMode,
        keys: [Key],
        activeShieldCount: @autoclosure () -> Int,
        allowWhenNoKeys: Bool = false
    ) -> EditProtectionState {
        EditProtectionPolicy.state(
            mode: mode,
            session: state,
            keys: keys,
            activeShieldCount: activeShieldCount(),
            allowWhenNoKeys: allowWhenNoKeys,
            now: clock()
        )
    }

    func modeChangeAccess(
        from current: EditProtectionMode,
        to target: EditProtectionMode,
        keys: [Key],
        activeShieldCount: @autoclosure () -> Int
    ) -> EditProtectionState {
        EditProtectionPolicy.modeChangeAccess(
            from: current,
            to: target,
            session: state,
            keys: keys,
            activeShieldCount: activeShieldCount(),
            now: clock()
        )
    }

    private func activatePermanentSession() {
        cancelExpiration()
        state = .permanent
        defaults.set(Self.permanentValue, forKey: Self.modeKey)
        defaults.removeObject(forKey: Self.endDateKey)
    }

    private func restoreState() {
        switch defaults.string(forKey: Self.modeKey) {
        case Self.permanentValue:
            state = .permanent
        case Self.timedValue:
            guard let timestamp = defaults.object(forKey: Self.endDateKey) as? Double else {
                block()
                return
            }
            let endDate = Date(timeIntervalSinceReferenceDate: timestamp)
            state = .timed(endDate: endDate)
            scheduleExpiration(at: endDate)
        default:
            break
        }
    }

    private func scheduleExpiration(at endDate: Date) {
        cancelExpiration()
        guard endDate > clock() else { return block() }
        expirationTask = Task {
            while !Task.isCancelled {
                let left = endDate.timeIntervalSince(clock())
                guard left > 0 else { return block() }
                try? await Task.sleep(for: .seconds(left))
            }
        }
    }

    private func cancelExpiration() {
        expirationTask?.cancel()
        expirationTask = nil
    }
}
