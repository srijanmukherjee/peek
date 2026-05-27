import AppKit
import PeekCore
import SwiftUI

struct PeekPanel: View {
    @ObservedObject var poller: Poller
    @State private var showIgnored = false
    @State private var query: String = ""
    @FocusState private var focusedID: String?

    var body: some View {
        let sections = Sections(prs: poller.prs, ignoredIDs: poller.ignoredIDs, query: query)
        VStack(alignment: .leading, spacing: 0) {
            if !query.isEmpty {
                searchBar
            }
            ScrollView(.vertical, showsIndicators: false) {
                VStack(alignment: .leading, spacing: 16) {
                    if let err = poller.lastError {
                        ErrorBanner(message: err)
                    }
                    SectionView(
                        title: "Recent activity",
                        tint: .purple,
                        prs: sections.recent,
                        poller: poller,
                        focusBinding: $focusedID)
                    SectionView(
                        title: "Needs your review",
                        tint: .yellow,
                        prs: sections.needsMyReview,
                        poller: poller,
                        focusBinding: $focusedID)
                    SectionView(
                        title: "Ready to merge",
                        tint: .green,
                        prs: sections.readyToMerge,
                        poller: poller,
                        focusBinding: $focusedID)
                    SectionView(
                        title: "Your open PRs",
                        tint: .blue,
                        prs: sections.myOpen,
                        poller: poller,
                        focusBinding: $focusedID)
                    if sections.recent.isEmpty && sections.needsMyReview.isEmpty
                        && sections.readyToMerge.isEmpty && sections.myOpen.isEmpty
                    {
                        if poller.lastPollAt == nil {
                            LoadingState()
                        } else {
                            EmptyState()
                        }
                    }
                    if !sections.ignored.isEmpty {
                        DisclosureGroup(isExpanded: $showIgnored) {
                            VStack(spacing: 6) {
                                ForEach(sections.ignored) { pr in
                                    PRRow(
                                        pr: pr, poller: poller, isIgnored: true,
                                        focusBinding: $focusedID)
                                }
                            }
                            .padding(.top, 6)
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: "bell.slash")
                                    .font(.system(size: 9))
                                Text("Ignored")
                                    .font(.system(size: 10, weight: .semibold))
                                    .tracking(0.5)
                                    .textCase(.uppercase)
                                Text("\(sections.ignored.count)")
                                    .font(.system(size: 10, weight: .semibold))
                                    .padding(.horizontal, 6).padding(.vertical, 1)
                                    .background(.gray.opacity(0.18), in: Capsule())
                            }
                            .foregroundStyle(.secondary)
                        }
                    }
                }
                .padding(14)
            }
            footer
        }
        .frame(width: 360, height: 520)
        .background(VisualEffect(material: .hudWindow, blending: .behindWindow).ignoresSafeArea())
        .contentShape(Rectangle())
        .simultaneousGesture(TapGesture().onEnded { focusedID = nil })
        .overlay(hiddenShortcuts)
        .focusable()
        .focusEffectDisabled()
        .onKeyPress(phases: .down) { press in
            handleKey(press)
        }
        .onAppear {
            poller.setFastMode(true)
            Task { await poller.refreshNow() }
        }
        .onDisappear {
            poller.setFastMode(false)
        }
    }

    private func handleKey(_ press: KeyPress) -> KeyPress.Result {
        let first = press.characters.unicodeScalars.first?.value
        // backspace (0x7F or 0x08) or forward-delete
        if press.key == .delete || press.key == .deleteForward
            || first == 0x7F || first == 0x08
        {
            if !query.isEmpty {
                query.removeLast()
                return .handled
            }
            return .ignored
        }
        if press.key == .escape || first == 0x1B {
            if !query.isEmpty {
                query = ""
                return .handled
            }
            return .ignored
        }
        if press.modifiers.subtracting(.shift).isEmpty {
            let chars = press.characters
            if !chars.isEmpty,
                chars.allSatisfy({
                    $0.isLetter || $0.isNumber || $0 == " " || $0 == "-" || $0 == "/" || $0 == "_"
                        || $0 == "#" || $0 == "@" || $0 == "."
                })
            {
                query.append(chars)
                return .handled
            }
        }
        return .ignored
    }

    private var searchBar: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(.secondary)
            Text(query)
                .font(.system(size: 12, weight: .medium, design: .rounded))
                .foregroundStyle(.primary)
            Spacer()
            Text("esc")
                .font(.system(size: 9, weight: .semibold))
                .foregroundStyle(.tertiary)
                .padding(.horizontal, 5).padding(.vertical, 1.5)
                .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 4))
                .overlay(
                    RoundedRectangle(cornerRadius: 4).stroke(.white.opacity(0.12), lineWidth: 0.5))
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(.ultraThinMaterial.opacity(0.5))
        .overlay(Divider(), alignment: .bottom)
    }

    private var hiddenShortcuts: some View {
        Group {
            Button("") { Task { await poller.refreshNow() } }
                .keyboardShortcut("r")
        }
        .frame(width: 0, height: 0)
        .opacity(0)
        .allowsHitTesting(false)
    }

    private var footer: some View {
        HStack(spacing: 12) {
            if let t = poller.lastPollAt {
                HStack(spacing: 5) {
                    Circle().fill(.green).frame(width: 5, height: 5)
                    Text("Updated \(t, style: .relative) ago")
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                }
            }
            Spacer()
            Button("Quit") { NSApplication.shared.terminate(nil) }
                .buttonStyle(.plain)
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(.secondary)
                .keyboardShortcut("q")
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(.ultraThinMaterial.opacity(0.4))
        .overlay(Divider(), alignment: .top)
    }
}

private struct SectionView: View {
    let title: String
    let tint: Color
    let prs: [PullRequest]
    let poller: Poller
    let focusBinding: FocusState<String?>.Binding

    var body: some View {
        if prs.isEmpty {
            EmptyView()
        } else {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 6) {
                    Circle().fill(tint).frame(width: 6, height: 6)
                        .shadow(color: tint.opacity(0.6), radius: 3)
                    Text(title)
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .tracking(0.5)
                        .textCase(.uppercase)
                    Spacer()
                    Text("\(prs.count)")
                        .font(.system(size: 10, weight: .semibold))
                        .padding(.horizontal, 7).padding(.vertical, 2)
                        .background(tint.opacity(0.18))
                        .foregroundStyle(tint)
                        .clipShape(Capsule())
                        .overlay(Capsule().stroke(tint.opacity(0.3), lineWidth: 0.5))
                }
                VStack(spacing: 6) {
                    ForEach(prs) { pr in
                        PRRow(
                            pr: pr, poller: poller, isIgnored: false,
                            focusBinding: focusBinding)
                    }
                }
            }
        }
    }
}

private struct LoadingState: View {
    var body: some View {
        VStack(spacing: 10) {
            ProgressView().controlSize(.small)
            Text("Fetching PRs…")
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 40)
    }
}

private struct EmptyState: View {
    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: "sparkles")
                .font(.system(size: 22))
                .foregroundStyle(.tertiary)
            Text("All clear")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.secondary)
            Text("No active PRs right now.")
                .font(.system(size: 10))
                .foregroundStyle(.tertiary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 32)
    }
}

private struct ErrorBanner: View {
    let message: String
    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(.red)
            Text(message)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(3)
        }
        .padding(10)
        .background(.red.opacity(0.1), in: RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(.red.opacity(0.25), lineWidth: 0.5))
    }
}

/// NSVisualEffectView wrapper → true window vibrancy / glass.
struct VisualEffect: NSViewRepresentable {
    let material: NSVisualEffectView.Material
    let blending: NSVisualEffectView.BlendingMode

    func makeNSView(context: Context) -> NSVisualEffectView {
        let v = NSVisualEffectView()
        v.material = material
        v.blendingMode = blending
        v.state = .active
        v.isEmphasized = true
        return v
    }
    func updateNSView(_ v: NSVisualEffectView, context: Context) {
        v.material = material
        v.blendingMode = blending
    }
}
