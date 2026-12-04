import Foundation
import Testing

struct AppBundleTests {
    @Test func runsAsAMenuBarAppWithNoDockIcon() {
        #expect(Bundle.main.object(forInfoDictionaryKey: "LSUIElement") as? Bool == true)
    }

    @Test func checksForUpdatesOnGitHub() {
        let feed = Bundle.main.object(forInfoDictionaryKey: "SUFeedURL") as? String
        #expect(feed == "https://github.com/acarr/anelli/releases/latest/download/appcast.xml")
    }
}
