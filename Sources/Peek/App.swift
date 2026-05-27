import AppKit
import PeekCore
import SwiftUI

@main
struct PeekApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var delegate
    @StateObject private var poller = Poller(interval: 60)
    private let notifier = Notifier()
    @State private var didConfigure = false

    var body: some Scene {
        MenuBarExtra {
            PeekPanel(poller: poller)
        } label: {
            MenuBarLabel(poller: poller)
                .task { configure() }
        }
        .menuBarExtraStyle(.window)
    }

    @MainActor private func configure() {
        guard !didConfigure else { return }
        didConfigure = true
        notifier.requestAuthorization()
        poller.onEvents = { [notifier] events in notifier.notify(events) }
        poller.start()
    }
}

struct MenuBarLabel: View {
    @ObservedObject var poller: Poller

    var body: some View {
        let sections = Sections(prs: poller.prs, ignoredIDs: poller.ignoredIDs)
        let count = sections.actionableCount
        HStack(spacing: 3) {
            Image(systemName: count > 0 ? "circle.circle.fill" : "circle.circle")
            if count > 0 {
                Text("\(count)")
                    .font(.system(size: 11, weight: .semibold, design: .rounded))
                    .monospacedDigit()
            }
        }
    }
}
