@testable import AnelliCore
import Foundation
import Testing

struct ResetTextTests {
    let text = ResetText(calendar: Clock.utc, locale: Clock.english)

    @Test func theLastDayCountsDownInHoursAndMinutes() {
        let later = limit(.session, 8, resetsIn: 5 * 3600 + 40 * 60)
        #expect(text.label(later, now: Clock.now) == "Resets in 5h 40m")
        #expect(text.spoken(later, now: Clock.now) == "resets in 5 hours, 40 minutes")
        #expect(text.label(limit(.week, 61, resetsIn: 8 * 3600), now: Clock.now) == "Resets in 8h")
        #expect(text.label(limit(.week, 61, resetsIn: 23 * 3600 + 59 * 60), now: Clock.now) == "Resets in 23h 59m")
    }

    @Test func theCountdownRoundsUpSoItNeverSaysZero() {
        #expect(text.label(limit(.session, 99, resetsIn: 20), now: Clock.now) == "Resets in 1m")
        #expect(text.label(limit(.session, 99, resetsIn: 40 * 60 + 1), now: Clock.now) == "Resets in 41m")
    }

    @Test func aDayOrMoreAwayShowsTheWeekday() {
        #expect(text.label(limit(.week, 61, resetsIn: 4 * 86400), now: Clock.now) == "Resets Tue")
        #expect(text.spoken(limit(.week, 61, resetsIn: 4 * 86400), now: Clock.now) == "resets Tuesday")
        #expect(text.label(limit(.week, 61, resetsIn: 86400), now: Clock.now) == "Resets Sat")
    }

    @Test func sameWeekdayNextWeekShowsTheDate() {
        #expect(text.label(limit(.week, 61, resetsIn: 7 * 86400), now: Clock.now) == "Resets Dec 11")
    }

    @Test func nothingUsedOrNoResetIsReady() {
        #expect(text.label(limit(.session, 0), now: Clock.now) == "Ready")
        #expect(text.label(limit(.session, 30, resetsIn: nil), now: Clock.now) == "Ready")
        #expect(text.label(limit(.session, 30, resetsIn: -60), now: Clock.now) == "Ready")
        #expect(text.label(nil, now: Clock.now).isEmpty)
    }
}

struct PaceTests {
    let week: TimeInterval = 7 * 86400

    func weekly(_ used: Int, elapsed share: Double) -> UsageLimit {
        limit(.week, used, resetsIn: week * (1 - share))
    }

    @Test func halfwayThroughTheWeekHalfUsedIsOnPace() {
        #expect(Pace(weekly(50, elapsed: 0.5), now: Clock.now) == .even)
        #expect(Pace(weekly(55, elapsed: 0.5), now: Clock.now) == .even)
        #expect(Pace(weekly(45, elapsed: 0.5), now: Clock.now) == .even)
    }

    @Test func moreThanFivePointsAwayIsOverOrUnder() {
        #expect(Pace(weekly(56, elapsed: 0.5), now: Clock.now) == .over)
        #expect(Pace(weekly(44, elapsed: 0.5), now: Clock.now) == .under)
        #expect(Pace(weekly(0, elapsed: 0.9), now: Clock.now) == .under)
        #expect(Pace(weekly(100, elapsed: 0.9), now: Clock.now) == .over)
    }

    @Test func aModelsOwnWeeklyLimitHasAPace() {
        #expect(Pace(limit(.model("Fable"), 80, resetsIn: week / 2), now: Clock.now) == .over)
    }

    @Test func noPaceWhenItCannotBeKnown() {
        #expect(Pace(weekly(10, elapsed: 0.02), now: Clock.now) == nil)
        #expect(Pace(limit(.session, 90, resetsIn: 3600), now: Clock.now) == nil)
        #expect(Pace(limit(.week, 30, resetsIn: nil), now: Clock.now) == nil)
        #expect(Pace(limit(.week, 30, resetsIn: -60), now: Clock.now) == nil)
        #expect(Pace(limit(.week, 30, resetsIn: week + 3600), now: Clock.now) == nil)
    }

    @Test func labelsReadAsPlainWords() {
        #expect(Pace.allCases.map(\.label) == ["Under pace", "On pace", "Over pace"])
    }
}

struct MeterDisplayTests {
    let pro = account(2, [limit(.week, 23), limit(.session, 88)], active: true)
    let ultra = account(1, [limit(.week, 61), limit(.model("Fable"), 20)], active: true)

    @Test func closestLimitDrivesTheReading() {
        let display = MeterDisplay.make(for: pro, options: MeterOptions())
        #expect(display.fill == 0.88)
        #expect(display.percentText == "88%")
        #expect(display.isNearLimit)
        #expect(display.isOrange)
    }

    @Test func remainingEmptiesLikeABattery() {
        let display = MeterDisplay.make(for: pro, options: MeterOptions(visibility: .always, mode: .remaining))
        #expect(display.fill == 0.12)
        #expect(display.percentText == "12%")
        #expect(display.isNearLimit)
    }

    @Test func nearLimitTextHidesBelowTheWarning() {
        let display = MeterDisplay.make(for: ultra, options: MeterOptions())
        #expect(display.percentText == nil)
        #expect(!display.isOrange)
        #expect(MeterDisplay.make(for: ultra, options: MeterOptions(visibility: .never, warnAt: 50)).percentText == nil)
        #expect(MeterDisplay.make(for: ultra, options: MeterOptions(style: .numberOnly, visibility: .never)).percentText == "61%")
    }

    @Test func orangeCanBeTurnedOff() {
        let display = MeterDisplay.make(for: pro, options: MeterOptions(orangeNearLimit: false))
        #expect(display.isNearLimit)
        #expect(!display.isOrange)
    }

    @Test func sessionSourceFallsBackOnUltra() {
        #expect(MeterDisplay.make(for: ultra, options: MeterOptions(source: .session)).fill == 0.61)
        #expect(MeterDisplay.make(for: pro, options: MeterOptions(source: .week)).fill == 0.23)
    }

    @Test func modelSourceFollowsThatLimitAndFallsBackWithoutIt() {
        #expect(MeterDisplay.make(for: ultra, options: MeterOptions(source: .model("Fable"))).fill == 0.2)
        #expect(MeterDisplay.make(for: pro, options: MeterOptions(source: .model("Fable"))).fill == 0.88)
    }

    @Test func meterChoicesListOnlyTheModelsAnAccountHas() {
        let fixed: [MeterSource] = [.closest, .week, .session]
        #expect(MeterSource.choices(for: [pro], keeping: .closest) == fixed)
        #expect(MeterSource.choices(for: [pro, ultra, ultra], keeping: .week) == fixed + [.model("Fable")])
        #expect(MeterSource.choices(for: [], keeping: .model("Fable")) == fixed + [.model("Fable")])
    }

    @Test func meterSourceIsSavedAsText() {
        #expect(MeterSource(rawValue: MeterSource.model("Fable").rawValue) == .model("Fable"))
        #expect(MeterSource(rawValue: "week") == .week)
        #expect(MeterSource(rawValue: "model:") == nil)
        #expect(MeterSource(rawValue: "fortnight") == nil)
    }

    @Test func twoBarsShowWeekOnTopAndSessionBelow() {
        let display = MeterDisplay.make(for: pro, options: MeterOptions(style: .twoBars, source: .week))
        #expect(display.fill == 0.23)
        #expect(display.secondFill == 0.88)
        #expect(MeterDisplay.make(for: ultra, options: MeterOptions(style: .twoBars)).secondFill == nil)
    }

    @Test func nameShowsOnlyWhenAsked() {
        #expect(MeterDisplay.make(for: pro, options: MeterOptions()).name == nil)
        #expect(MeterDisplay.make(for: pro, options: MeterOptions(showName: true)).name == "Account 2")
    }
}

struct InfoLineTests {
    let next = account(3, [limit(.week, 4)])

    @Test func failureWinsOverEverything() {
        #expect(InfoLine.text(failed: true, autoSwitch: true, threshold: 90, next: next, updatedAt: Clock.now, now: Clock.now)
            == "Couldn't reach claude-swap")
    }

    @Test func autoSwitchNamesTheNextAccount() {
        #expect(InfoLine.text(failed: false, autoSwitch: true, threshold: 90, next: next, updatedAt: nil, now: Clock.now)
            == "At 90%, switches to Account 3")
    }

    @Test func otherwiseSaysWhenItUpdated() {
        #expect(InfoLine.updated(Clock.now.addingTimeInterval(-20), now: Clock.now) == "Updated just now")
        #expect(InfoLine.updated(Clock.now.addingTimeInterval(-185), now: Clock.now) == "Updated 3 min ago")
        #expect(InfoLine.updated(Clock.now.addingTimeInterval(-7300), now: Clock.now) == "Updated 2 hr ago")
        #expect(InfoLine.text(failed: false, autoSwitch: true, threshold: 90, next: nil, updatedAt: nil, now: Clock.now) == "Updating…")
    }
}

struct SelectionTests {
    @Test func bestSkipsAccountsOutOfRotation() {
        let accounts = [
            account(1, [limit(.week, 61)], active: true),
            account(2, [limit(.week, 2)], inRotation: false),
            account(3, [limit(.week, 10), limit(.session, 30)]),
        ]
        #expect(AccountSelection.best(in: accounts)?.number == 3)
    }

    @Test func nextLeavesOutTheActiveAccount() {
        let accounts = [
            account(1, [limit(.week, 1)], active: true),
            account(2, [limit(.week, 40)]),
            account(3, [limit(.week, 20)]),
        ]
        #expect(AccountSelection.next(in: accounts, target: .mostRoom)?.number == 3)
    }

    @Test func resetsSoonestPicksTheEarliestWeek() {
        let accounts = [
            account(1, [limit(.week, 80)], active: true),
            account(2, [limit(.week, 40, resetsIn: 3600)]),
            account(3, [limit(.week, 20, resetsIn: 7200)]),
            account(4, [limit(.week, 100, resetsIn: 60)]),
        ]
        #expect(AccountSelection.next(in: accounts, target: .resetsSoonest)?.number == 2)
    }

    @Test func accountsThatNeedSignInAreNeverPicked() throws {
        let accounts = try Fixture.accounts("list-mixed.json")
        #expect(AccountSelection.next(in: accounts, target: .mostRoom)?.number == 3)
        #expect(AccountSelection.best(in: accounts)?.number == 3)
    }

    @Test func autoSwitchThresholdStaysInCSwapsRange() {
        #expect(AutoSwitchThreshold.clamped(100) == 99)
        #expect(AutoSwitchThreshold.clamped(12) == 50)
        #expect(AutoSwitchThreshold.clamped(80.4) == 80)
    }
}
