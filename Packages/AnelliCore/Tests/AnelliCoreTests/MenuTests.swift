@testable import AnelliCore
import Foundation
import Testing

struct AccountRowTests {
    let text = ResetText(calendar: Clock.utc, locale: Clock.english)

    func rows(warnAt: Int = 85) throws -> [AccountRowContent] {
        try Fixture.accounts("list-mixed.json").map {
            AccountRowContent(account: $0, style: RowStyle(warnAt: warnAt), now: Clock.now, resetText: text)
        }
    }

    @Test func ultraRowHasAWeekMeterAndNoSessionMeter() throws {
        let work = try #require(rows().first)
        #expect(work.name == "Work")
        #expect(work.plan == "Ultra")
        #expect(work.meters.map(\.label) == ["Wk", "Fable"])
        #expect(work.meters.first?.percentText == "61%")
        #expect(work.status == "Resets Tue")
    }

    @Test func proRowStacksTheSessionUnderTheWeek() throws {
        let personal = try rows()[1]
        #expect(personal.meters.map(\.label) == ["Wk", "5h"])
        #expect(personal.meters.map(\.usedPercent) == [23, 8])
    }

    @Test func everyLimitGetsItsOwnLineWithTheSessionLast() {
        let everything = Account(
            number: 1,
            name: "Work",
            email: "work@example.com",
            limits: [limit(.session, 40, resetsIn: 3600), limit(.model("Fable"), 70, resetsIn: 86400), limit(.week, 20, resetsIn: 86400)],
            isActive: true
        )
        let row = AccountRowContent(account: everything, style: RowStyle(), now: Clock.now, resetText: text)
        #expect(row.meters.map(\.label) == ["Wk", "Fable", "5h"])
        #expect(row.meterLines == 3)
    }

    @Test func weeklyLinesSayTheirPaceAndTheSessionDoesNot() throws {
        let all = try rows()
        #expect(all[0].meters.map(\.pace) == [.over, .under])
        #expect(all[1].meters.map(\.pace) == [.under, nil])
    }

    @Test func fableGetsItsOwnMeterUnderTheWeek() throws {
        let fableHeavy = Account(
            number: 1,
            name: "Work",
            email: "work@example.com",
            limits: [limit(.week, 20, resetsIn: 4 * 86400), limit(.model("Fable"), 70, resetsIn: 3600)],
            isActive: true
        )
        let row = AccountRowContent(account: fableHeavy, style: RowStyle(), now: Clock.now, resetText: text)
        #expect(row.meters.map(\.label) == ["Wk", "Fable"])
        #expect(row.meters.map(\.usedPercent) == [20, 70])
        #expect(row.meterLines == 2)
        #expect(row.status == "Resets in 1h")
    }

    @Test func meterLinesCountEveryLimitAndKeepOneForNone() throws {
        let all = try rows()
        #expect(all[0].meterLines == 2)
        #expect(all[1].meterLines == 2)
        #expect(all[2].meterLines == 2)
        #expect(all[5].meters.isEmpty)
        #expect(all[5].meterLines == 1)
    }

    @Test func barsTurnOrangeAtTheWarningThreshold() throws {
        let work = try #require(rows(warnAt: 61).first)
        #expect(work.meters.map(\.isOrange) == [true, false])
        #expect(try #require(rows(warnAt: 62).first).meters.first?.isOrange == false)
        let noOrange = AccountRowContent(
            account: try #require(Fixture.accounts("list-mixed.json").first),
            style: RowStyle(warnAt: 50, orangeNearLimit: false),
            now: Clock.now,
            resetText: text
        )
        #expect(noOrange.meters.first?.isOrange == false)
    }

    @Test func expiredLoginKeepsItsLastMetersAndAsksToSignIn() throws {
        let spare = try rows()[3]
        #expect(spare.status == "Sign in again")
        #expect(spare.accessibilityLabel.hasSuffix("sign in again"))
    }

    @Test func rowsWithoutUsageSaySo() throws {
        let all = try rows()
        #expect(all[4].status == "API key")
        #expect(all[5].status == "Usage unavailable")
    }

    @Test func accessibilityReadsLikeASentence() throws {
        let all = try rows()
        #expect(all[0].accessibilityLabel == "Work, Ultra plan, weekly 61 percent used, over pace, Fable 30 percent used, under pace, resets Tuesday")
        #expect(all[1].accessibilityLabel.hasPrefix("Personal, Pro plan, weekly 23 percent used, under pace, 5-hour 8 percent used, resets"))
        #expect(all[0].isActive)
        #expect(!all[1].isActive)
    }
}

struct MenuPlanTests {
    let text = ResetText(calendar: Clock.utc, locale: Clock.english)

    func entries(_ state: MenuState) -> [MenuEntry] {
        MenuPlan.entries(for: state, style: RowStyle(), now: Clock.now, resetText: text)
    }

    @Test func fullMenuFollowsTheBrief() throws {
        let accounts = try Fixture.accounts("list-mixed.json")
        let shape = entries(MenuState(phase: .ready, accounts: accounts, updatedAt: Clock.now)).map(\.shapeKey)
        #expect(shape == [
            "header", "account-1-2", "account-2-2", "account-3-2", "account-4-2", "account-5-1", "account-6-1", "info",
            "separator", "best", "auto", "separator", "add", "settings", "separator", "quit",
        ])
    }

    @Test func noCSwapOrNoAccountsShowsOnlySetUp() throws {
        let setUp: [MenuEntry] = [.setUp, .separator, .quit]
        #expect(entries(MenuState(phase: .notInstalled, accounts: [])) == setUp)
        #expect(entries(MenuState(phase: .ready, accounts: [])) == setUp)
        let starting = entries(MenuState(phase: .starting, accounts: []))
        #expect(starting.contains(.info("Updating…")))
        #expect(!starting.contains(.setUp))
    }

    @Test func infoLineFollowsAutoSwitch() throws {
        let accounts = try Fixture.accounts("list-mixed.json")
        let auto = entries(MenuState(phase: .ready, accounts: accounts, autoSwitch: true, threshold: 90))
        #expect(auto.contains(.info("At 90%, switches to Backup")))
        #expect(auto.contains(.autoSwitch(threshold: 90, isOn: true)))
        let failed = entries(MenuState(phase: .ready, accounts: accounts, failed: true, autoSwitch: true))
        #expect(failed.contains(.info("Couldn't reach claude-swap")))
    }

    @Test func switchToBestIsOffWhenTheBestIsAlreadyActive() {
        let busy = account(1, [limit(.week, 80)], active: true)
        let idle = account(2, [limit(.week, 10)])
        #expect(entries(MenuState(phase: .ready, accounts: [busy, idle])).contains(.switchToBest(isEnabled: true)))
        let alreadyBest = [account(1, [limit(.week, 10)], active: true), account(2, [limit(.week, 80)])]
        #expect(entries(MenuState(phase: .ready, accounts: alreadyBest)).contains(.switchToBest(isEnabled: false)))
    }
}

struct MenuBarIconTests {
    @Test func notSetUpDrawsTheDashedRing() {
        #expect(MenuBarIcon.make(for: MenuState(phase: .notInstalled, accounts: []), options: MeterOptions()) == .notSetUp)
        #expect(MenuBarIcon.spoken(for: MenuState(phase: .notInstalled, accounts: []), source: .closest) == "Not set up")
    }

    @Test func theActiveAccountDrivesTheIcon() {
        let state = MenuState(phase: .ready, accounts: [account(1, [limit(.week, 20)]), account(2, [limit(.week, 88)], active: true)])
        guard case let .meter(display) = MenuBarIcon.make(for: state, options: MeterOptions()) else {
            Issue.record("Expected a meter")
            return
        }
        #expect(display.fill == 0.88)
        #expect(display.isOrange)
        #expect(MenuBarIcon.spoken(for: state, source: .closest) == "Account 2, 88 percent used")
    }

    @Test func noActiveAccountShowsAnEmptyMeter() {
        let state = MenuState(phase: .ready, accounts: [account(1, [limit(.week, 20)])])
        #expect(MenuBarIcon.make(for: state, options: MeterOptions()) == .meter(.idle(style: .ring)))
        #expect(MeterDisplay.idle(style: .numberOnly).percentText == "--")
        #expect(MenuBarIcon.spoken(for: state, source: .closest) == "No account in use")
    }
}

struct LoginNoticeTests {
    func account(expiresIn seconds: TimeInterval?, health: UsageHealth = .current) -> Account {
        Account(
            number: 1,
            name: "Work",
            email: "work@example.com",
            limits: [],
            isActive: false,
            health: health,
            loginExpiresAt: seconds.map { Clock.now.addingTimeInterval($0) }
        )
    }

    @Test func farOffLoginsSayNothing() {
        #expect(LoginNotice.text(for: account(expiresIn: 30 * 86400), now: Clock.now, calendar: Clock.utc) == nil)
        #expect(LoginNotice.text(for: account(expiresIn: nil), now: Clock.now, calendar: Clock.utc) == nil)
    }

    @Test func soonExpiringLoginsCountTheDays() {
        #expect(LoginNotice.text(for: account(expiresIn: 2 * 86400), now: Clock.now, calendar: Clock.utc) == "Login expires in 2 days")
        #expect(LoginNotice.text(for: account(expiresIn: 86400), now: Clock.now, calendar: Clock.utc) == "Login expires tomorrow")
        #expect(LoginNotice.text(for: account(expiresIn: 3600), now: Clock.now, calendar: Clock.utc) == "Login expires today")
        #expect(LoginNotice.text(for: account(expiresIn: -60), now: Clock.now, calendar: Clock.utc) == "Login expired")
    }

    @Test func signedOutAccountsAskToSignIn() {
        let text = LoginNotice.text(for: account(expiresIn: nil, health: .signInAgain), now: Clock.now, calendar: Clock.utc)
        #expect(text == "Signed out. Sign in again to keep using it.")
    }
}
