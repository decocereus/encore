import SwiftUI

struct NowPlayingTab: View {
    let model: AppModel
    let namespace: Namespace.ID

    var body: some View {
        let player = model.player
        let state = player.state
        if !state.hasTrack {
            EmptyNowPlaying(model: model)
        } else {
            VStack(spacing: 14) {
                Spacer(minLength: 0)
                RemoteImage(url: state.artURL, cornerRadius: 18)
                    .matchedGeometryEffect(id: "art", in: namespace)
                    .frame(width: 266, height: 266)
                    .shadow(color: .black.opacity(0.3), radius: 16, y: 8)
                Spacer(minLength: 0)

                HStack(spacing: 6) {
                    LikeButton(model: model, size: 32, font: .body)
                        .keyboardShortcut("l", modifiers: [])
                    VStack(spacing: 4) {
                        Text(state.title).font(.title2.weight(.semibold)).lineLimit(1)
                        Group {
                            if let app = model.duckedFor {
                                Label("Lowered for \(app)", systemImage: "waveform")
                            } else {
                                Text(state.album.isEmpty ? state.artist : "\(state.artist) · \(state.album)")
                            }
                        }
                        .font(.body)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                    }
                    .frame(maxWidth: .infinity)
                    SaveMenu(model: model, size: 32, font: .body)
                }
                .padding(.horizontal, 18)
                .background { DislikeShortcut(model: model) }

                Scrubber(player: player).padding(.horizontal, 24)
                Transport(player: player)
                VolumeSlider(player: player).padding(.horizontal, 24)
            }
            .padding(.bottom, 24)
        }
    }
}

/// D dislikes the playing song, which also skips it.
private struct DislikeShortcut: View {
    let model: AppModel

    var body: some View {
        if let track = model.currentTrack, model.player.state.signedIn {
            Button("Dislike") { Task { await model.rate(track, .dislike) } }
                .keyboardShortcut("d", modifiers: [])
                .opacity(0)
                .accessibilityHidden(true)
        }
    }
}

struct UpNextList: View {
    let model: AppModel

    var body: some View {
        let state = model.player.state
        let queue = state.queue
        // The "selected" flag lags after skips, so find the current song by title.
        let current = queue.firstIndex { $0.title == state.title } ?? queue.firstIndex(where: \.selected) ?? -1
        let upcoming = Array(queue.dropFirst(current + 1))
        VStack(alignment: .leading, spacing: 4) {
            if upcoming.isEmpty {
                Text("Nothing queued after this song.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(upcoming) { item in
                            TrackRow(title: item.title, subtitle: item.artist, thumb: item.thumb) {
                                model.player.playQueueItem(item)
                            }
                        }
                    }
                    .padding(.horizontal, 10)
                }
                .scrollIndicators(.never)
                .fadingEdges()
            }
        }
        .padding(.bottom, 6)
        .background { DislikeShortcut(model: model) }
    }
}

private struct EmptyNowPlaying: View {
    let model: AppModel

    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: "music.note")
                .font(.system(size: 40, weight: .light))
                .foregroundStyle(.secondary)
                .frame(width: 96, height: 96)
                .background(.primary.opacity(0.06), in: .rect(cornerRadius: 22))
            Text(model.player.pageLoaded ? "Nothing playing" : "Starting YouTube Music…")
                .font(.headline)
            Text("Pick something from your library or search for a song.")
                .font(.callout)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            Button("Open Library") { model.tab = .library }
                .controlSize(.large)
        }
        .padding(.horizontal, 32)
        .frame(maxHeight: .infinity)
    }
}
