import AppKit
import PeekCore
import SwiftUI

struct PRRow: View {
    let pr: PullRequest
    let poller: Poller
    let isIgnored: Bool
    var focusBinding: FocusState<String?>.Binding
    @State private var hovered = false

    private var focused: Bool { focusBinding.wrappedValue == pr.id }

    var body: some View {
        Button(action: open) { rowContent }
            .buttonStyle(.plain)
            .focusable()
            .focused(focusBinding, equals: pr.id)
            .focusEffectDisabled()
            .onHover { hovered = $0 }
            .animation(.easeInOut(duration: 0.12), value: hovered)
            .animation(.easeInOut(duration: 0.12), value: focused)
            .contextMenu { menuContent }
            .accessibilityLabel("\(pr.title), \(pr.repository) #\(pr.number)")
            .accessibilityHint(
                isIgnored
                    ? "Ignored. Press return to open."
                    : "Press return to open. Right-click to ignore.")
    }

    private var rowContent: some View {
        HStack(alignment: .top, spacing: 10) {
            StatusDot(pr: pr).padding(.top, 5)
            titleAndMeta
            Spacer(minLength: 0)
            trailingButton
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 9)
        .background(rowBackground)
        .overlay(rowBorder)
        .opacity(isIgnored ? 0.55 : 1)
        .contentShape(Rectangle())
    }

    private var titleAndMeta: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(pr.title)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(isIgnored ? .secondary : .primary)
                .lineLimit(2)
                .multilineTextAlignment(.leading)
            HStack(spacing: 5) {
                Text("\(pr.repository) #\(pr.number)")
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
                if pr.isDraft { Pill(text: "draft", tint: .gray) }
                if pr.mergeable == .conflicting { Pill(text: "conflict", tint: .red) }
                ciPill
            }
        }
    }

    @ViewBuilder private var ciPill: some View {
        switch pr.checksState {
        case .failure, .error: Pill(text: "ci ✗", tint: .red)
        case .pending: Pill(text: "ci…", tint: .yellow)
        case .success: Pill(text: "ci ✓", tint: .green)
        case .none: EmptyView()
        }
    }

    private var rowBackground: some View {
        let bgOpacity: Double = focused ? 0.12 : (hovered ? 0.09 : 0.04)
        return RoundedRectangle(cornerRadius: 9)
            .fill(.white.opacity(bgOpacity))
    }

    private var rowBorder: some View {
        RoundedRectangle(cornerRadius: 9)
            .stroke(borderColor, lineWidth: 0.5)
    }

    private var borderColor: Color {
        if focused { return Color(red: 0.65, green: 0.55, blue: 1.0).opacity(0.45) }
        if hovered { return .white.opacity(0.12) }
        return .white.opacity(0.06)
    }

    @ViewBuilder private var trailingButton: some View {
        let active = hovered || focused
        HStack(spacing: 4) {
            if isIgnored {
                ActionButton(systemName: "bell", help: "Unignore") {
                    poller.unignore(pr.id)
                }
            } else {
                ActionButton(systemName: "bell.slash", help: "Ignore") {
                    poller.ignore(pr.id)
                }
                .opacity(active ? 1 : 0)
                .allowsHitTesting(active)
            }
            Image(systemName: "arrow.up.right")
                .font(.system(size: 9, weight: .semibold))
                .foregroundStyle(.tertiary)
                .frame(width: 12)
                .opacity(active ? 1 : 0)
        }
    }

    @ViewBuilder private var menuContent: some View {
        Button("Open in browser") { open() }
        Button("Copy link") { copyURL() }
        Divider()
        if isIgnored {
            Button("Unignore") { poller.unignore(pr.id) }
        } else {
            Button("Ignore") { poller.ignore(pr.id) }
        }
    }

    private func open() {
        if let url = URL(string: pr.url) { NSWorkspace.shared.open(url) }
    }
    private func copyURL() {
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(pr.url, forType: .string)
    }
}

private struct ActionButton: View {
    let systemName: String
    let help: String
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 9, weight: .semibold))
                .foregroundStyle(.secondary)
                .frame(width: 18, height: 18)
                .background(.white.opacity(0.08), in: Circle())
        }
        .buttonStyle(.plain)
        .help(help)
    }
}

private struct StatusDot: View {
    let pr: PullRequest
    var body: some View {
        Circle()
            .fill(color)
            .frame(width: 7, height: 7)
            .shadow(color: color.opacity(0.7), radius: 3)
    }
    private var color: Color {
        if pr.isDraft { return .gray }
        switch pr.reviewDecision {
        case .approved: return .green
        case .changesRequested: return .red
        case .reviewRequired, .none: return .yellow
        }
    }
}

private struct Pill: View {
    let text: String
    let tint: Color
    var body: some View {
        Text(text)
            .font(.system(size: 9, weight: .semibold))
            .padding(.horizontal, 5).padding(.vertical, 1.5)
            .background(tint.opacity(0.18), in: Capsule())
            .overlay(Capsule().stroke(tint.opacity(0.3), lineWidth: 0.5))
            .foregroundStyle(tint)
    }
}
