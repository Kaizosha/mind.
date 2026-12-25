import Foundation

/// The names people call apps by, and the bundle identifiers the phone opens them by.
enum AppDirectory {
    /// What this app itself is opened by. A build made under another identifier answers to its own.
    private static let own = Bundle.main.bundleIdentifier ?? "org.kaizosha.mind"

    private static let table: [(name: String, bundle: String, others: [String])] = [
        ("Settings", "com.apple.Preferences", ["preferences", "system settings"]),
        ("Safari", "com.apple.mobilesafari", ["browser"]),
        ("Messages", "com.apple.MobileSMS", ["imessage", "sms", "texts"]),
        ("Phone", "com.apple.mobilephone", ["dialer"]),
        ("Mail", "com.apple.mobilemail", ["email", "apple mail"]),
        ("Photos", "com.apple.mobileslideshow", ["gallery", "camera roll"]),
        ("Camera", "com.apple.camera", []),
        ("Maps", "com.apple.Maps", ["apple maps"]),
        ("Notes", "com.apple.mobilenotes", []),
        ("Reminders", "com.apple.reminders", []),
        ("Calendar", "com.apple.mobilecal", []),
        ("Clock", "com.apple.mobiletimer", ["alarm", "alarms", "timer", "stopwatch"]),
        ("Weather", "com.apple.weather", []),
        ("Music", "com.apple.Music", ["apple music"]),
        ("App Store", "com.apple.AppStore", []),
        ("Files", "com.apple.DocumentsApp", []),
        ("Contacts", "com.apple.MobileAddressBook", []),
        ("FaceTime", "com.apple.facetime", []),
        ("Calculator", "com.apple.calculator", []),
        ("Health", "com.apple.Health", []),
        ("Wallet", "com.apple.Passbook", []),
        ("Podcasts", "com.apple.podcasts", []),
        ("TV", "com.apple.tv", ["apple tv"]),
        ("Books", "com.apple.iBooks", ["ibooks", "apple books"]),
        ("Shortcuts", "com.apple.shortcuts", []),
        ("Translate", "com.apple.Translate", []),
        ("Voice Memos", "com.apple.VoiceMemos", ["recorder"]),
        ("Fitness", "com.apple.Fitness", []),
        ("Home", "com.apple.Home", ["homekit"]),
        ("Find My", "com.apple.findmy", []),
        ("Stocks", "com.apple.stocks", []),
        ("News", "com.apple.news", ["apple news"]),
        ("Tips", "com.apple.tips", []),
        ("Freeform", "com.apple.freeform", []),
        ("Journal", "com.apple.journal", []),
        ("Passwords", "com.apple.Passwords", []),
        ("Watch", "com.apple.Bridge", []),
        ("Measure", "com.apple.measure", []),
        ("Compass", "com.apple.compass", []),
        ("Magnifier", "com.apple.Magnifier", []),
        ("iTunes Store", "com.apple.MobileStore", []),
        ("WhatsApp", "net.whatsapp.WhatsApp", []),
        ("Instagram", "com.burbn.instagram", ["insta"]),
        ("YouTube", "com.google.ios.youtube", []),
        ("Spotify", "com.spotify.client", []),
        ("X", "com.atebits.Tweetie2", ["twitter"]),
        ("Telegram", "ph.telegra.Telegraph", []),
        ("Gmail", "com.google.Gmail", []),
        ("Google Maps", "com.google.Maps", []),
        ("Chrome", "com.google.chrome.ios", ["google chrome"]),
        ("Google", "com.google.GoogleMobile", []),
        ("Google Photos", "com.google.photos", []),
        ("Google Drive", "com.google.Drive", ["drive"]),
        ("TikTok", "com.zhiliaoapp.musically", []),
        ("Snapchat", "com.toyopagroup.picaboo", []),
        ("Facebook", "com.facebook.Facebook", []),
        ("Messenger", "com.facebook.Messenger", []),
        ("Threads", "com.burbn.barcelona", []),
        ("Netflix", "com.netflix.Netflix", []),
        ("Uber", "com.ubercab.UberClient", []),
        ("Discord", "com.hammerandchisel.discord", []),
        ("Slack", "com.tinyspeck.chatlyio", []),
        ("Reddit", "com.reddit.Reddit", []),
        ("Amazon", "com.amazon.Amazon", []),
        ("ChatGPT", "com.openai.chat", []),
        ("Claude", "com.anthropic.claude", []),
        ("LinkedIn", "com.linkedin.LinkedIn", []),
        ("Signal", "org.whispersystems.signal", []),
        ("Zoom", "us.zoom.videomeetings", []),
        ("Teams", "com.microsoft.skype.teams", ["microsoft teams"]),
        ("Outlook", "com.microsoft.Office.Outlook", []),
        ("Shazam", "com.shazam.Shazam", []),
        ("Twitch", "tv.twitch", []),
        ("Duolingo", "com.duolingo.DuolingoMobile", []),
        ("mind", own, []),
    ]

    private static let byName: [String: String] = {
        var names: [String: String] = [:]
        for entry in table {
            names[fold(entry.name)] = entry.bundle
            for other in entry.others {
                names[fold(other)] = entry.bundle
            }
        }
        return names
    }()

    private static let byBundle: [String: String] = Dictionary(
        table.map { ($0.bundle.lowercased(), $0.name) }, uniquingKeysWith: { first, _ in first }
    )

    /// The bundle identifier for what the model called an app. Something already shaped like one is passed
    /// through, so the model can open apps this list has never heard of.
    static func bundle(for name: String) -> String? {
        let asked = name.trimmed
        guard !asked.isEmpty else { return nil }
        if asked.contains("."), !asked.contains(" "), asked.count > 5 {
            return asked
        }
        var folded = fold(asked)
        if let known = byName[folded] {
            return known
        }
        for ending in ["app", "application"] where folded.hasSuffix(ending) {
            folded.removeLast(ending.count)
            if let known = byName[folded] {
                return known
            }
        }
        return nil
    }

    /// A request that is only to have an app open. What it captures is what the app is called. A pattern is
    /// never changed once it is made, though Swift cannot see that for itself.
    nonisolated(unsafe) private static let opening = #/(?:please )?(?:open|launch)(?: up)?(?: the| my)? ([^,.;!?]+?)(?: app)?(?: please)?[.!]?/#

    /// The app to open, when that is all the words ask for. Only an app's own name counts: "timer" is one
    /// part of Clock, and what else a word may mean is for the model to make out. So is Home, which can be
    /// the app or the Home Screen.
    static func opened(by words: String) -> String? {
        guard let asked = words.lowercased().trimmed.wholeMatch(of: opening)?.1 else { return nil }
        return table.first { $0.name.lowercased() == asked && $0.name != "Home" && $0.name != "mind" }?.name
    }

    /// Longer words that begin by naming an app: "Open Settings and …", "Open the Clock app, …". What they
    /// capture is what the app is called, and what follows it.
    nonisolated(unsafe) private static let beginning = #/(?:please )?(?:open|launch)(?: up)?(?: the| my)? ([^,.;!?]+?)(?: app)?(?:,|\.| and| then) +(\S.*)/#

    /// The same for words that say where the work is: "In Calculator, …", "In the Clock app …".
    nonisolated(unsafe) private static let within = #/(?:please )?in (?:the |my )?([^,.;!?]+?)(?: app,?|,) +(\S.*)/#

    /// What a question begins with. "In Settings, how do I …" may want an answer in words, and no app at all.
    private static let questions: Set<String> = ["what", "which", "who", "when", "where", "why", "how", "is", "are", "do", "does", "can"]

    /// Apps that `begun(by:)` leaves to the model, which often knows a shorter way into them than their
    /// first screen: an address or a search that goes straight to its page.
    private static let reachedByAddress: Set<String> = ["Safari", "Chrome", "Google", "Maps", "Google Maps"]

    /// The app that longer words begin with, when they go on to ask for something in it. A model's first
    /// step for such words is to open that app, so it can be opened before the model is asked. As for
    /// `opened(by:)`, only an app's own name counts, at the very beginning.
    static func begun(by words: String) -> String? {
        let said = words.lowercased().trimmed
        let asked: Substring
        if let opens = said.wholeMatch(of: beginning) {
            asked = opens.1
        } else if let inside = said.wholeMatch(of: within), !questions.contains(String(inside.2.prefix { $0.isLetter })) {
            asked = inside.1
        } else {
            return nil
        }
        return table.first {
            $0.name.lowercased() == asked && $0.name != "Home" && $0.name != "mind" && !reachedByAddress.contains($0.name)
        }?.name
    }

    /// The app that is the Home Screen. Whatever iOS itself puts up, such as a question about a permission, is its too.
    static let homeScreen = "com.apple.springboard"

    /// What to call an app in a sentence: its name when it is known, and the last part of its identifier when not.
    static func name(for bundle: String) -> String {
        if let known = byBundle[bundle.lowercased()] {
            return known
        }
        if bundle == homeScreen {
            return "Home Screen"
        }
        return bundle.split(separator: ".").last.map(String.init) ?? bundle
    }

    private static func fold(_ name: String) -> String {
        String(name.lowercased().filter { $0.isLetter || $0.isNumber })
    }
}
