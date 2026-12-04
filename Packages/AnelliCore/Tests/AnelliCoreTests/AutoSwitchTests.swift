import AnelliCore
import Foundation
import Testing

struct RestartBackoffTests {
    @Test func waitsLongerAfterEachQuickCrash() {
        var backoff = RestartBackoff(first: .seconds(1), longest: .seconds(8), steadyRun: .seconds(60))
        let delays = (0 ..< 6).map { _ in backoff.delay(afterRunning: .seconds(2)) }
        #expect(delays == [.seconds(1), .seconds(2), .seconds(4), .seconds(8), .seconds(8), .seconds(8)])
    }

    @Test func aSteadyRunStartsOver() {
        var backoff = RestartBackoff(first: .seconds(1), longest: .seconds(60), steadyRun: .seconds(60))
        _ = backoff.delay(afterRunning: .seconds(1))
        _ = backoff.delay(afterRunning: .seconds(1))
        #expect(backoff.delay(afterRunning: .seconds(600)) == .seconds(1))
    }
}

struct UsageWatchTests {
    let hour: TimeInterval = 3600

    func account(_ number: Int, _ name: String, week: Int, resetsIn: TimeInterval, active: Bool = true) -> Account {
        Account(
            number: number,
            name: name,
            email: "\(name.lowercased())@example.com",
            limits: [UsageLimit(kind: .week, usedPercent: week, resetsAt: Clock.now.addingTimeInterval(resetsIn))],
            isActive: active
        )
    }

    @Test func warnsOncePerWindowWhenTheActiveAccountIsNearItsLimit() {
        var watch = UsageWatch(resetText: ResetText(calendar: Clock.utc, locale: Locale(identifier: "en_US")))
        #expect(watch.nearLimitAlerts(for: [account(1, "Work", week: 70, resetsIn: 30 * hour)], warnAt: 85, now: Clock.now).isEmpty)
        let alerts = watch.nearLimitAlerts(for: [account(1, "Work", week: 87, resetsIn: 30 * hour)], warnAt: 85, now: Clock.now)
        #expect(alerts.map(\.title) == ["Work is near its limit"])
        #expect(alerts.first?.body.hasPrefix("Weekly limit 87% used. Resets ") == true)
        #expect(watch.nearLimitAlerts(for: [account(1, "Work", week: 93, resetsIn: 30 * hour)], warnAt: 85, now: Clock.now).isEmpty)
        let nextWindow = watch.nearLimitAlerts(for: [account(1, "Work", week: 90, resetsIn: 200 * hour)], warnAt: 85, now: Clock.now)
        #expect(nextWindow.count == 1)
    }

    @Test func idleAccountsDoNotWarn() {
        var watch = UsageWatch()
        let idle = account(2, "Backup", week: 99, resetsIn: hour, active: false)
        #expect(watch.nearLimitAlerts(for: [idle], warnAt: 85, now: Clock.now).isEmpty)
    }

    @Test func aResetIsReportedOnlyForALimitThatWasNearlyUsedUp() {
        var watch = UsageWatch()
        _ = watch.resetAlerts(for: [account(1, "Work", week: 91, resetsIn: hour), account(2, "Home", week: 40, resetsIn: hour)], warnAt: 85)
        let alerts = watch.resetAlerts(
            for: [account(1, "Work", week: 2, resetsIn: 168 * hour), account(2, "Home", week: 1, resetsIn: 168 * hour)],
            warnAt: 85
        )
        #expect(alerts.map(\.title) == ["Work’s weekly limit reset"])
        #expect(watch.resetAlerts(for: [account(1, "Work", week: 3, resetsIn: 168 * hour)], warnAt: 85).isEmpty)
    }

    @Test func switchAlertsNameBothAccounts() {
        let accounts = [account(1, "Work", week: 90, resetsIn: hour), account(2, "Backup", week: 5, resetsIn: hour, active: false)]
        let alert = UsageAlert.switched(
            from: AccountReference(number: 1, email: "work@example.com"),
            to: AccountReference(number: 2, email: "backup@example.com"),
            accounts: accounts
        )
        #expect(alert.title == "Switched to Backup")
        #expect(alert.body == "Work was near its limit.")
    }
}
