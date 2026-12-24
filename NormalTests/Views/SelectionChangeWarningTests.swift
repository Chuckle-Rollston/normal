import SwiftUI
import Testing

@testable import Normal

struct SelectionChangeWarningTests {
    @Test func noWarningWithoutGroupsOrSchedules() {
        #expect(SelectionChangeWarning(hasGroups: false, hasSchedules: false) == nil)
    }

    @Test func warnsAboutGroupsOnly() {
        #expect(SelectionChangeWarning(hasGroups: true, hasSchedules: false) == .groups)
    }

    @Test func warnsAboutSchedulesOnly() {
        #expect(SelectionChangeWarning(hasGroups: false, hasSchedules: true) == .schedules)
    }

    @Test func warnsAboutGroupsAndSchedules() {
        #expect(SelectionChangeWarning(hasGroups: true, hasSchedules: true) == .groupsAndSchedules)
    }

    @Test(arguments: [
        (false, false, SelectionChangeWarning.unblockAll),
        (true, false, SelectionChangeWarning.unblockAllAndGroups),
        (false, true, SelectionChangeWarning.unblockAllAndSchedules),
        (true, true, SelectionChangeWarning.unblockAllAndGroupsAndSchedules),
    ])
    func warnsAboutUnblockingActiveShieldsAcrossAllCombinations(
        hasGroups: Bool,
        hasSchedules: Bool,
        expected: SelectionChangeWarning
    ) {
        let warning = SelectionChangeWarning(
            hasGroups: hasGroups,
            hasSchedules: hasSchedules,
            unblocksActiveShields: true
        )
        #expect(warning == expected)
        #expect(warning?.unblocksActiveShields == true)
        #expect(warning?.title == "Unblock All Apps to Edit?")
        #expect(warning?.confirmButtonTitle == "Unblock & Continue")
    }
}
