import InterfaceKit
import SwiftUI

/// What is shown before anything has been asked: on Home while nothing is kept there, and in a
/// conversation that is new.
struct Welcome: View {
    @Environment(Hub.self) private var hub
    /// The screen it stands on, which begins the names its rows are found by.
    var prefix: String
    /// A line beneath the things to try.
    var footnote: String?
    /// Asks one of the things to try.
    var ask: (String) -> Void

    static let ideas = [
        "Set a timer for ten minutes",
        "What is on my calendar today?",
        "Find coffee near me in Maps",
        "What is on the screen in Safari?",
    ]

    var body: some View {
        ScrollView {
            VStack(spacing: InterfaceLayout.sectionSpacing) {
                VStack(spacing: 10) {
                    Text("What should I do?")
                        .font(.system(.largeTitle, design: .serif))
                        .multilineTextAlignment(.center)
                    Text(verbatim: status)
                        .font(.system(.footnote, design: .monospaced))
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .accessibilityIdentifier("\(prefix).status")
                }
                .padding(.top, 36)
                .padding(.horizontal, InterfaceLayout.contentInset)

                VStack(spacing: InterfaceLayout.rowSpacing) {
                    if hub.pilotChecked, hub.pilot == nil, PilotStarter.canOpen {
                        KitRow(
                            title: hub.startingPilot ? "Starting the Pilot" : "Start the Pilot",
                            value: nil,
                            destination: .externalApplication,
                            identifier: "\(prefix).startPilot"
                        ) {
                            guard !hub.startingPilot else { return }
                            Task { await hub.startPilot() }
                        }
                    }
                    ForEach(Array(Self.ideas.enumerated()), id: \.offset) { index, idea in
                        KitRow(title: idea, value: nil, destination: .externalApplication, identifier: "\(prefix).idea.\(index)") {
                            ask(idea)
                        }
                    }
                }
                .padding(.horizontal, InterfaceLayout.groupedContentInset)
                .frame(maxWidth: InterfaceLayout.readableContentWidth)

                if let footnote {
                    Text(verbatim: footnote)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, InterfaceLayout.contentInset)
                        .accessibilityIdentifier("\(prefix).footnote")
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.bottom, InterfaceLayout.sectionSpacing)
        }
        .scrollBounceBehavior(.basedOnSize)
    }

    /// One line, in the kit's small type, about what it has to work with.
    private var status: String {
        let pilot: String
        if hub.startingPilot {
            pilot = "starting the pilot"
        } else if !hub.pilotChecked {
            pilot = "looking for the pilot"
        } else {
            pilot = hub.pilot == nil ? "the pilot is not running" : "pilot ready"
        }
        return pilot + " · " + hub.preferences.modelTitle.lowercased()
    }
}
