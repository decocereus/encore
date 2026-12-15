import SwiftUI

struct RemoteImage: View {
    let url: URL?
    var cornerRadius: CGFloat = 8

    var body: some View {
        // Color.clear takes the frame the caller sets, so wide video thumbnails are cropped to it.
        Color.clear
            .overlay {
                AsyncImage(url: url) { phase in
                    if let image = phase.image {
                        image.resizable().scaledToFill()
                    } else {
                        Rectangle().fill(.quaternary)
                            .overlay { Image(systemName: "music.note").foregroundStyle(.tertiary) }
                    }
                }
            }
            .clipShape(.rect(cornerRadius: cornerRadius))
            .accessibilityHidden(true)
    }
}

/// A song in a list. Clicking it plays. `actions` fade in on hover over the trailing edge; they stay in the view
/// tree while hidden so a menu opened from them survives the pointer leaving the row.
struct TrackRow<Actions: View>: View {
    let title: String
    let subtitle: String
    let thumb: URL?
    var isCurrent = false
    let action: () -> Void
    @ViewBuilder var actions: () -> Actions
    @State private var hovering = false
    @State private var actionsWidth: CGFloat = 0

    private var hasActions: Bool { Actions.self != EmptyView.self }

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                RemoteImage(url: thumb, cornerRadius: 6)
                    .frame(width: 40, height: 40)
                VStack(alignment: .leading, spacing: 1) {
                    Text(title).font(.callout.weight(isCurrent ? .semibold : .regular)).lineLimit(1)
                    Text(subtitle).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer(minLength: 0)
                if hovering, hasActions {
                    Color.clear.frame(width: actionsWidth, height: 1)
                } else if isCurrent {
                    Image(systemName: "waveform").font(.caption).foregroundStyle(.secondary)
                        .symbolEffect(.variableColor.iterative, options: .repeating)
                } else if hovering {
                    Image(systemName: "play.fill").font(.caption).foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .overlay(alignment: .trailing) {
            if hasActions {
                actions()
                    .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { actionsWidth = $0 }
                    .padding(.trailing, 4)
                    .opacity(hovering ? 1 : 0)
                    .allowsHitTesting(hovering)
            }
        }
        .background { if hovering { RoundedRectangle(cornerRadius: 10).fill(.primary.opacity(0.07)) } }
        .onHover { hovering = $0 }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("\(title), \(subtitle)")
    }
}

extension TrackRow where Actions == EmptyView {
    init(title: String, subtitle: String, thumb: URL?, isCurrent: Bool = false, action: @escaping () -> Void) {
        self.init(title: title, subtitle: subtitle, thumb: thumb, isCurrent: isCurrent, action: action) { EmptyView() }
    }
}

struct Transport: View {
    let player: PlayerController
    var compact = false
    var shortcuts = true

    var body: some View {
        let size: CGFloat = compact ? 30 : 44
        let font: Font = compact ? .body : .title2
        let playing = player.state.playing
        HStack(spacing: compact ? 0 : 26) {
            GlyphButton(symbol: "backward.fill", label: "Previous", size: size, font: font, action: player.previous)
            GlyphButton(symbol: playing ? "pause.fill" : "play.fill",
                        label: playing ? "Pause" : "Play", size: compact ? 32 : 52,
                        font: compact ? .title3 : .title, action: player.togglePlayPause)
                .disabled(!player.state.hasTrack)
                .keyboardShortcut(shortcuts ? KeyboardShortcut(.space, modifiers: []) : nil)
            GlyphButton(symbol: "forward.fill", label: "Next", size: size, font: font, action: player.next)
        }
    }
}

/// The player's own volume (ducking never moves it), between quiet and loud speaker glyphs.
struct VolumeSlider: View {
    let player: PlayerController

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "speaker.fill").font(.caption2).foregroundStyle(.secondary)
            Slider(value: Binding(get: { player.state.volume }, set: { player.setVolume($0) }), in: 0...100)
                .controlSize(.mini)
                .tint(.primary)
                .accessibilityLabel("Volume")
            Image(systemName: "speaker.wave.3.fill").font(.caption2).foregroundStyle(.secondary)
        }
    }
}

/// Icon-only control drawn on the glass: no chrome of its own, a soft fill on hover.
struct GlyphButton: View {
    let symbol: String
    let label: String
    var size: CGFloat = 32
    var font: Font = .body
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(font)
                .frame(width: size, height: size)
                .background { if hovering { Circle().fill(.primary.opacity(0.1)) } }
                .contentShape(.circle)
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .help(label)
        .accessibilityLabel(label)
    }
}

struct Scrubber: View {
    let player: PlayerController
    var compact = false
    @State private var dragging: Double?
    @State private var hovering = false

    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.5)) { context in
            let state = player.state
            let position = dragging ?? state.position(at: context.date)
            let duration = max(state.duration, 1)
            HStack(spacing: 8) {
                if !compact { Text(formatTime(position)) }
                Slider(value: Binding(get: { position }, set: { dragging = $0 }),
                       in: 0...duration) { editing in
                    if !editing, let target = dragging {
                        player.seek(to: target)
                        dragging = nil
                    }
                }
                .controlSize(compact ? .mini : .small)
                .tint(.primary)
                .accessibilityLabel("Playback position")
                .accessibilityValue(formatTime(position) + " of " + formatTime(state.duration))
                .opacity(compact && !hovering && dragging == nil ? 0 : 1)
                .contentShape(.rect)
                .overlay {
                    if compact && !hovering && dragging == nil {
                        GeometryReader { proxy in
                            Capsule().fill(.primary.opacity(0.24))
                                .overlay(alignment: .leading) {
                                    Capsule().fill(.primary.opacity(0.85))
                                        .frame(width: proxy.size.width * min(1, max(0, position / duration)))
                                }
                        }
                        .frame(height: 2)
                        .allowsHitTesting(false)
                    }
                }
                .onHover { hovering = $0 }
                .overlay(alignment: .trailing) {
                    if compact && (hovering || dragging != nil) {
                        Text(formatTime(position) + " / " + formatTime(state.duration))
                            .padding(.horizontal, 5)
                            .padding(.vertical, 2)
                            .background(.regularMaterial, in: .capsule)
                            .offset(x: -26, y: -16)
                            .allowsHitTesting(false)
                    }
                }
                if !compact { Text(formatTime(state.duration)) }
            }
            .font(.caption.monospacedDigit())
            .foregroundStyle(.secondary)
            .disabled(!state.hasTrack || state.duration <= 0)
        }
        .onChange(of: player.state.videoId) { dragging = nil }
    }
}

extension View {
    /// Fades list content out at its edges instead of slicing rows at the frame.
    func fadingEdges(top: CGFloat = 10, bottom: CGFloat = 28) -> some View {
        mask {
            VStack(spacing: 0) {
                LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: .bottom).frame(height: top)
                Rectangle()
                LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom).frame(height: bottom)
            }
        }
    }
}

func formatTime(_ seconds: Double) -> String {
    guard seconds.isFinite, seconds >= 0 else { return "0:00" }
    let total = Int(seconds)
    return String(format: "%d:%02d", total / 60, total % 60)
}
