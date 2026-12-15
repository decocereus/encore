import SwiftUI

enum PanelMetrics {
    static let width: CGFloat = 360
    static let pillHeight: CGFloat = 96
    static let drawerHeight: CGFloat = 620
    static let radius: CGFloat = 22
    /// Room around the shape for the glass edge and shadow.
    static let margin: CGFloat = 12
}

/// The whole player: a glass pill that grows downward into the drawer.
struct EncoreView: View {
    let model: AppModel
    @Namespace private var namespace
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack(alignment: .top) {
            if model.expanded {
                Drawer(model: model, namespace: namespace)
                    .transition(.opacity)
            } else {
                CompactPlayer(model: model, namespace: namespace)
                    .transition(.opacity)
            }
        }
        .frame(width: PanelMetrics.width,
               height: model.expanded ? PanelMetrics.drawerHeight : PanelMetrics.pillHeight,
               alignment: .top)
        .clipShape(.rect(cornerRadius: PanelMetrics.radius))
        .glassEffect(.regular, in: .rect(cornerRadius: PanelMetrics.radius))
        .padding(PanelMetrics.margin)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .animation(reduceMotion ? .easeInOut(duration: 0.2) : .spring(response: 0.42, dampingFraction: 0.86),
                   value: model.expanded)
        .animation(.easeInOut(duration: reduceMotion ? 0.1 : 0.25), value: model.tab)
        .animation(.easeInOut(duration: 0.2), value: model.toast?.id)
        // The heart shows the playing song's rating, fetched once per song.
        .task(id: "\(model.player.state.videoId) \(model.player.state.signedIn)") {
            let state = model.player.state
            guard state.signedIn, !state.videoId.isEmpty else { return }
            await model.loadLikeStatus(for: state.videoId)
        }
        // Which playlists hold which songs, for the save glyph and every Save to Playlist menu.
        .task(id: "\(model.profiles.currentID) \(model.player.state.signedIn)") {
            guard model.player.state.signedIn else { return }
            await model.loadPlaylists()
        }
    }
}

// MARK: - Compact

private struct CompactPlayer: View {
    let model: AppModel
    let namespace: Namespace.ID
    @State private var showingVolume = false

    var body: some View {
        let player = model.player
        let state = player.state
        HStack(spacing: 12) {
            Button(action: showTrack) {
                RemoteImage(url: state.artURL, cornerRadius: 13)
                    .matchedGeometryEffect(id: "art", in: namespace)
                    .frame(width: 72, height: 72)
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(state.hasTrack ? "Now Playing" : "Open Library")

            VStack(spacing: 0) {
                HStack(spacing: 4) {
                    if showingVolume {
                        VolumeSlider(player: player)
                    } else {
                        trackTitle
                    }
                    if model.expanded {
                        CollapseButton(model: model)
                    } else {
                        GlyphButton(symbol: "chevron.down", label: "Open Library", size: 28) {
                            model.tab = .library
                            model.expanded = true
                        }
                    }
                }
                .frame(height: 30)
                Scrubber(player: player, compact: true)
                    .padding(.trailing, 6)
                    .frame(height: 12)
                HStack(spacing: 0) {
                    let shortcuts = model.expanded && model.tab == .upNext
                    Transport(player: player, compact: true, shortcuts: shortcuts)
                    Spacer(minLength: 4)
                    LikeButton(model: model)
                        .keyboardShortcut(shortcuts ? KeyboardShortcut("l", modifiers: []) : nil)
                    SaveMenu(model: model)
                    GlyphButton(symbol: showingVolume ? "checkmark" : "speaker.wave.2.fill",
                                label: showingVolume ? "Done adjusting volume" : "Volume", size: 28) {
                        showingVolume.toggle()
                    }
                }
                .frame(height: 30)
            }
        }
        .padding(12)
        .frame(height: PanelMetrics.pillHeight)
        .onChange(of: model.tab) { showingVolume = false }
        .contextMenu { PlayerMenu(model: model) }
    }

    private var trackTitle: some View {
        let state = model.player.state
        return Button(action: showTrack) {
            VStack(alignment: .leading, spacing: 0) {
                Text(state.hasTrack ? state.title : "Nothing playing")
                    .font(.body.weight(.semibold))
                Group {
                    if let app = model.duckedFor {
                        Label("Lowered for \(app)", systemImage: "waveform")
                    } else {
                        Text(state.hasTrack ? state.artist : "Open Library")
                    }
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }
            .lineLimit(1)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }

    private func showTrack() {
        model.tab = model.player.state.hasTrack ? .nowPlaying : .library
        model.expanded = true
    }
}

private struct CollapseButton: View {
    let model: AppModel

    var body: some View {
        GlyphButton(symbol: "chevron.up", label: "Collapse", size: 28) {
            model.expanded = false
        }
        .keyboardShortcut(.cancelAction)
    }
}

// MARK: - Expanded

private struct Drawer: View {
    let model: AppModel
    let namespace: Namespace.ID

    var body: some View {
        if model.signingIn {
            SignInSheet(model: model)
        } else {
            VStack(spacing: 0) {
                if model.tab != .nowPlaying {
                    CompactPlayer(model: model, namespace: namespace)
                }
                navigation
                Group {
                    switch model.tab {
                    case .nowPlaying: NowPlayingTab(model: model, namespace: namespace)
                    case .upNext: UpNextList(model: model)
                    case .library: LibraryTab(model: model)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .overlay(alignment: .bottom) { ToastView(model: model).padding(.bottom, 12) }
            }
            .background {
                Button("New Playlist") { model.startNewPlaylist(with: nil) }
                    .keyboardShortcut("n", modifiers: .command)
                    .opacity(0)
                    .accessibilityHidden(true)
            }
        }
    }

    private var navigation: some View {
        HStack(spacing: 6) {
            if model.tab == .library, model.form != nil || model.openPlaylist != nil {
                GlyphButton(symbol: "chevron.left", label: "Back", size: 28) {
                    if model.form != nil { model.form = nil } else { model.openPlaylist = nil }
                }
                .keyboardShortcut("[", modifiers: .command)
                Text(model.form != nil && model.openPlaylist != nil ? "Playlist" : "Library")
                    .font(.callout.weight(.semibold))
                Spacer()
            } else {
                AccountMenu(model: model)
                TabBar(model: model)
                if model.tab == .nowPlaying { CollapseButton(model: model) }
            }
        }
        .frame(height: 36)
        .padding(.horizontal, 14)
        .padding(.top, model.tab == .nowPlaying ? 14 : 2)
        .padding(.bottom, 12)
    }
}

private struct AccountMenu: View {
    let model: AppModel

    var body: some View {
        Menu {
            Section("Accounts") {
                ForEach(model.profiles.profiles) { profile in
                    Toggle(profile.name, isOn: Binding(
                        get: { profile.id == model.profiles.currentID },
                        set: { if $0 { model.select(profile) } }))
                }
                Button("Add Account…", action: model.addAccount)
                if !model.player.state.signedIn {
                    Button("Sign In…", action: model.signIn)
                }
            }
            Divider()
            PlayerMenu(model: model)
        } label: {
            Image(systemName: "person.crop.circle")
                .font(.title3)
                .frame(width: 32, height: 32)
                .contentShape(.circle)
        }
        .menuStyle(.button)
        .menuIndicator(.hidden)
        .buttonStyle(.plain)
        .fixedSize()
        .help(model.profiles.current.name)
        .accessibilityLabel("Account and settings")
    }
}

/// Shared by the pill's context menu and the account menu.
struct PlayerMenu: View {
    let model: AppModel

    var body: some View {
        Button("Previous", action: model.player.previous)
        Button("Next", action: model.player.next)
        Divider()
        Button("Settings…", action: model.openSettings)
        Button("Quit Encore") { NSApp.terminate(nil) }
    }
}

private struct TabBar: View {
    let model: AppModel
    @Namespace private var selection

    var body: some View {
        HStack(spacing: 2) {
            ForEach(DrawerTab.allCases) { tab in
                let selected = model.tab == tab
                Button { model.tab = tab } label: {
                    Text(tab.rawValue)
                        .font(.callout.weight(.medium))
                        .lineLimit(1)
                        .foregroundStyle(selected ? .primary : .secondary)
                        .frame(maxWidth: .infinity)
                        .frame(height: 30)
                        .background {
                            if selected {
                                RoundedRectangle(cornerRadius: 9).fill(.primary.opacity(0.14))
                                    .matchedGeometryEffect(id: "tab", in: selection)
                            }
                        }
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .padding(3)
        .background(.primary.opacity(0.09), in: .rect(cornerRadius: 12))
    }
}
