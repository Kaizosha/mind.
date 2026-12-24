import InterfaceKit
import SwiftUI

/// Asks the person about a step that cannot be taken back. It is laid out as the kit's own question
/// sheets are, with one difference that matters here: both answers are buttons, and closing the sheet any
/// other way is a refusal.
struct ApprovalSheet: View {
    var approval: Approval
    var decide: (Bool) -> Void

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 12) {
                    Text(approval.app.isEmpty ? approval.action : "\(approval.action) in \(approval.app)")
                        .font(.system(.title3, design: .serif))
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("approval.action")
                    Text("it is not done until you allow it. saying “no” refuses it too.")
                        .font(.system(.footnote, design: .monospaced))
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity)
                .padding(.horizontal, InterfaceLayout.contentInset)
                .padding(.vertical, InterfaceLayout.groupedContentInset)
            }
            .scrollBounceBehavior(.basedOnSize)
            .navigationTitle("Allow This?")
            .navigationBarTitleDisplayMode(.inline)
            .safeAreaBar(edge: .bottom) {
                VStack(spacing: InterfaceLayout.rowSpacing) {
                    InterfaceSegmentAction("Allow", symbol: "checkmark", identifier: "approval.allow") {
                        decide(true)
                    }
                    InterfaceSegmentAction("Don’t Allow", symbol: "xmark", role: .cancel, identifier: "approval.refuse") {
                        decide(false)
                    }
                }
                .frame(maxWidth: 480)
                .padding(.horizontal, InterfaceLayout.contentInset)
                .padding(.vertical, InterfaceLayout.groupedContentInset)
            }
        }
    }
}
