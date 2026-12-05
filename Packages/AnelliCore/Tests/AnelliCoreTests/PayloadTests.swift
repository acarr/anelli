@testable import AnelliCore
import Foundation
import Testing

struct PayloadTests {
    @Test func realUltraAccountsHaveNoSessionLimit() throws {
        let accounts = try Fixture.accounts("list-real-ultra.json")
        #expect(accounts.count == 2)
        for account in accounts {
            #expect(account.session == nil)
            #expect(account.week != nil)
            #expect(account.plan == "Ultra")
        }
        #expect(accounts[0].isActive)
        #expect(accounts[0].week?.usedPercent == 52)
        #expect(accounts[0].name == "work@example.com")
        #expect(accounts[0].loginExpiresAt != nil)
    }

    @Test func weeklyLimitsCarryClaudeSwapsEvenSpread() throws {
        let accounts = try Fixture.accounts("list-real-ultra.json")
        #expect(accounts[0].limits.map(\.evenPercent) == [81.1, 81.1])
        #expect(accounts[0].limits.map(Pace.init) == [.under, .under])
        #expect(accounts[1].limits.map(\.evenPercent) == [nil, nil])
        #expect(accounts[1].limits.map(Pace.init) == [nil, nil])
    }

    @Test func fableIsAModelLimitThatCountsTowardClosest() throws {
        let work = try #require(try Fixture.accounts("list-mixed.json").first)
        #expect(work.limits.contains { $0.kind == .model("Fable") && $0.usedPercent == 30 })
        #expect(work.closest?.kind == .week)
        let fableHeavy = account(1, [limit(.week, 20), limit(.model("Fable"), 90)])
        #expect(fableHeavy.closest?.kind == .model("Fable"))
    }

    @Test func mixedListMapsEveryStatus() throws {
        let accounts = try Fixture.accounts("list-mixed.json")
        let byNumber = Dictionary(uniqueKeysWithValues: accounts.map { ($0.number, $0) })

        let personal = try #require(byNumber[2])
        #expect(personal.name == "Personal")
        #expect(personal.session?.usedPercent == 8)
        #expect(personal.week?.usedPercent == 23)
        #expect(personal.plan == "Pro")

        let backup = try #require(byNumber[3])
        #expect(backup.session?.usedPercent == 0)
        #expect(backup.session?.resetsAt == nil)

        let spare = try #require(byNumber[4])
        #expect(spare.health == .signInAgain)
        #expect(!spare.inRotation)
        #expect(spare.week?.usedPercent == 70)
        #expect(spare.name == "spare@example.com")
        #expect(spare.needsSignIn(now: Clock.now))

        let apiKey = try #require(byNumber[5])
        #expect(apiKey.health == .apiKey)
        #expect(apiKey.limits.isEmpty)
        #expect(apiKey.plan == nil)

        let offline = try #require(byNumber[6])
        #expect(offline.health == .stale)
        #expect(offline.closest == nil)
    }

    @Test func loginThatExpiresSoonNeedsSignIn() throws {
        let work = try #require(try Fixture.accounts("list-mixed.json").first)
        #expect(!work.needsSignIn(now: Clock.now))
        let lateDecember = try #require(CSwapDate.parse("2026-12-29T12:00:00Z"))
        #expect(work.needsSignIn(now: lateDecember))
    }

    @Test func statusSaysWhenTheLoginIsNotSaved() throws {
        let unmanaged = try JSONDecoder().decode(StatusPayload.self, from: Fixture.data("status-unmanaged.json"))
        #expect(unmanaged.active?.managed == false)
        #expect(unmanaged.active?.email == "new@example.com")
        let real = try JSONDecoder().decode(StatusPayload.self, from: Fixture.data("status-real.json"))
        #expect(real.active?.managed == true)
        #expect(real.totalManagedAccounts == 2)
    }

    @Test func configReadsTheAutoSwitchSettings() throws {
        let config = try JSONDecoder().decode(ConfigPayload.self, from: Fixture.data("config-real.json"))
        #expect(config.value(for: "autoswitch.threshold")?.number == 90)
        #expect(config.value(for: "autoswitch.strategy")?.text == "best")
        #expect(config.value(for: "autoswitch.weeklyThreshold") == .missing)
    }

    @Test func claudeAuthStatusDecodes() throws {
        let status = try JSONDecoder().decode(ClaudeAuthStatus.self, from: Fixture.data("claude-auth-status.json"))
        #expect(status.loggedIn)
        #expect(status.email == "work@example.com")
    }

    @Test func emptyListHasNoAccounts() throws {
        #expect(try Fixture.accounts("list-empty.json").isEmpty)
    }
}

struct CSwapDateTests {
    @Test func parsesMicrosecondsWithOffset() throws {
        let date = try #require(CSwapDate.parse("2026-12-05T15:00:00.356700+00:00"))
        #expect(date == CSwapDate.parse("2026-12-05T15:00:00Z"))
    }

    @Test func parsesOtherOffsets() {
        #expect(CSwapDate.parse("2026-12-05T10:00:00-05:00") == CSwapDate.parse("2026-12-05T15:00:00Z"))
    }

    @Test func rejectsNonsense() {
        #expect(CSwapDate.parse("soon") == nil)
        #expect(CSwapDate.parse("") == nil)
    }
}

struct AutoSwitchEventTests {
    @Test func parsesEachKindAndIgnoresDryRunsAndNoise() throws {
        let events = try Fixture.text("auto-events.jsonl").split(separator: "\n").map { AutoSwitchEvent.parse(String($0)) }
        #expect(events[0] == .other("poll"))
        #expect(events[1] == .switched(
            from: AccountReference(number: 2, email: "personal@example.com"),
            to: AccountReference(number: 3, email: "backup@example.com")
        ))
        #expect(events[2] == .other("switch"))
        #expect(events[3] == .quarantined(email: "spare@example.com"))
        #expect(events[4] == .other("no-switch"))
        #expect(events[5] == .failed("network unreachable"))
        #expect(events[6] == nil)
    }
}

struct SignedInLoginTests {
    func status(_ json: String) throws -> StatusPayload {
        try JSONDecoder().decode(StatusPayload.self, from: Data(json.utf8))
    }

    let saved = [Account(number: 1, name: "Work", email: "work@example.com", limits: [], isActive: true)]

    @Test func anUnsavedLoginOffersToAddIt() throws {
        let payload = try status(#"{"schemaVersion":1,"active":{"email":"new@example.com","managed":false,"plan":{"label":"Max"}}}"#)
        let login = SignedInLogin(status: payload, accounts: saved)
        #expect(login == .unsaved(email: "new@example.com", plan: "Max"))
        #expect(login.summary == "Claude Code is signed in to an account that isn’t saved yet.")
    }

    @Test func aSavedLoginUsesItsName() throws {
        let payload = try status(#"{"schemaVersion":1,"active":{"number":1,"email":"work@example.com","managed":true}}"#)
        #expect(SignedInLogin(status: payload, accounts: saved) == .saved(name: "Work"))
    }

    @Test func noLoginMeansSignedOut() throws {
        let payload = try status(#"{"schemaVersion":1,"active":null}"#)
        #expect(SignedInLogin(status: payload, accounts: saved) == .signedOut)
    }
}

struct NameChangeTests {
    let named = Account(number: 1, name: "work", email: "me@example.com", alias: "work", limits: [], isActive: true)
    let unnamed = Account(number: 2, name: "me@example.com", email: "me@example.com", limits: [], isActive: false)

    @Test func blankOrTheEmailRemovesTheName() {
        #expect(NameChange(typed: "", for: named) == .remove)
        #expect(NameChange(typed: "   ", for: named) == .remove)
        #expect(NameChange(typed: "Me@Example.com", for: named) == .remove)
    }

    @Test func anAccountWithoutANameKeepsShowingItsEmail() {
        #expect(NameChange(typed: "", for: unnamed) == .keep)
        #expect(NameChange(typed: "me@example.com", for: unnamed) == .keep)
    }

    @Test func aNewNameIsTrimmedAndTheSameNameIsKept() {
        #expect(NameChange(typed: " home ", for: named) == .set("home"))
        #expect(NameChange(typed: "work", for: named) == .keep)
        #expect(NameChange(typed: "home", for: unnamed) == .set("home"))
    }
}
