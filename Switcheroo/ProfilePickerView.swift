import SwiftUI

enum PickerAppearance: String, CaseIterable {
    case clear = "Clear", regular = "Regular", solid = "Solid"
    static let radius: CGFloat = 28
}

private struct PickerSurface: ViewModifier {
    let appearance: PickerAppearance
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    private let shape = RoundedRectangle(cornerRadius: PickerAppearance.radius, style: .continuous)

    @ViewBuilder func body(content: Content) -> some View {
        if reduceTransparency || appearance == .solid {
            content.background(Color(nsColor: .windowBackgroundColor), in: shape)
                .overlay(shape.strokeBorder(.primary.opacity(0.12), lineWidth: 1))
        } else if #available(macOS 26, *) {
            content.glassEffect(appearance == .clear ? .clear : .regular, in: shape)
        } else {
            content.background(appearance == .clear ? Material.ultraThin : .regular, in: shape)
        }
    }
}

struct ProfileIcon: View {
    let name: String
    var body: some View {
        let colors: [Color] = [.indigo, .teal, .pink, .orange, .blue, .purple, .green]
        let index = name.utf8.reduce(0) { ($0 + Int($1)) % colors.count }
        let secret = name == SafariRouter.privateName
        ZStack {
            Circle().fill((secret ? Color.gray : colors[index]).gradient)
            if secret { Image(systemName: "eyeglasses") }
            else { Text(String(name.prefix(1)).uppercased()).font(.headline) }
        }
        .foregroundStyle(.white).frame(width: 28, height: 28).accessibilityHidden(true)
    }
}

struct ProfilePickerView: View {
    @ObservedObject var app: AppDelegate
    @State private var hovered: Int?
    var body: some View {
        VStack(spacing: 12) {
            if let link = app.current {
                HStack(spacing: 10) {
                    Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 35, height: 35)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(link.source).font(.subheadline).foregroundStyle(.secondary)
                        Text(link.host).font(.title3.weight(.semibold)).lineLimit(1)
                    }
                    Spacer()
                    if app.queue.count > 1 { Text("+\(app.queue.count - 1)").monospacedDigit() }
                    Button("Copy URL", systemImage: "doc.on.doc") { app.copyLink() }.help("Copy URL")
                    Button("Settings", systemImage: "gearshape") { app.showSettings() }.help("Settings")
                    Button("Dismiss", systemImage: "xmark.circle.fill") { app.dismiss() }.help("Dismiss (Esc)")
                }.buttonStyle(.plain).labelStyle(.iconOnly)
                if let preview = app.preview {
                    PreviewView(preview: preview)
                } else {
                    Text(link.url.absoluteString).lineLimit(1).truncationMode(.middle)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .foregroundStyle(.secondary).font(.callout).help(link.url.absoluteString)
                }
                if let message = app.error ?? app.scanError {
                    Text(message).foregroundStyle(.orange).font(.callout).fixedSize(horizontal: false, vertical: true)
                }
                if app.needsAutomation {
                    Button("Open Automation…") { app.openPrivacySettings(automation: true) }
                }
                if app.profiles.isEmpty {
                    Spacer()
                    if app.scanning { ProgressView() }
                    else {
                        if app.hasSafariAccess {
                            Button("Refresh profiles") { app.refresh() }.buttonStyle(.borderedProminent)
                        } else {
                            SafariAccessGuide(app: app)
                        }
                        Button("Let Safari choose the profile") { app.openNormally() }
                            .buttonStyle(.link)
                            .help("Open this link using Safari’s own profile rules")
                    }
                    Spacer()
                } else {
                    ScrollViewReader { scroll in
                        ScrollView {
                            LazyVGrid(columns: [GridItem(.adaptive(minimum: app.preview == nil ? 260 : 176))], spacing: 5) {
                                ForEach(Array(app.profiles.enumerated()), id: \.offset) { index, name in
                                    profile(name, index: index).id(index)
                                }
                            }
                        }
                        .onChange(of: app.selected) { _, new in scroll.scrollTo(new) }
                        .onAppear { if app.selected > 0 { scroll.scrollTo(app.selected) } }
                    }
                    .frame(maxHeight: app.preview == nil ? .infinity : 95)
                }
                HStack {
                    Button {
                        app.togglePreview()
                    } label: {
                        Label(app.preview == nil ? "Preview" : "Hide preview", systemImage: "eye")
                        Text(app.preview == nil ? "Space" : "⌘P").foregroundStyle(.secondary).font(.caption)
                    }
                    Spacer()
                    if link.handoff?.move == true { Text("Move tab").font(.caption) }
                    if app.preview == nil && !app.profiles.isEmpty {
                        Text("↑ ↓  Choose     ↵  Open").font(.caption).foregroundStyle(.secondary)
                    }
                    Button("Refresh", systemImage: "arrow.clockwise") {
                        app.error = nil
                        app.needsAutomation = false
                        app.refresh()
                    }.labelStyle(.iconOnly).help("Refresh profiles")
                }
            }
        }
        .disabled(app.busy)
        .padding(20)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .modifier(PickerSurface(appearance: app.appearance))
    }

    private func profile(_ name: String, index: Int) -> some View {
        let active = app.selected == index
        return Button {
            app.open(index)
        } label: {
            HStack(spacing: 10) {
                ProfileIcon(name: name)
                Text(name).font(.body.weight(.medium)).lineLimit(1).help(name)
                if app.suggestion == name {
                    Image(systemName: "sparkles").help("Suggested for this link")
                }
                Spacer(minLength: 4)
                if index < 9 {
                    Text((app.preview == nil ? "" : "⌘") + "\(index + 1)").font(.callout.monospacedDigit())
                        .padding(.horizontal, 6).padding(.vertical, 2)
                        .background(.primary.opacity(0.09), in: RoundedRectangle(cornerRadius: 5))
                }
            }
            .padding(.horizontal, 10).frame(height: 42)
            .background(active ? Color.accentColor.opacity(0.20) : Color.primary.opacity(hovered == index ? 0.11 : 0.045),
                        in: RoundedRectangle(cornerRadius: 13))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(app.scanning)
        .onHover { hovering in hovered = hovering ? index : nil }
    }
}
