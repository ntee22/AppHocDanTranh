//
//  PremiumSongPlayerView.swift
//  Dan Thanh Guzheng
//
//  What a buyer sees after unlocking a premium song: the full video and the backing beat.
//
import SwiftUI
import AVKit
import Combine

struct PremiumSongPlayerView: View {
    let song: PremiumSong
    @AppStorage("appLanguage") private var appLanguage: String = "vi"
    private var isEnglish: Bool { appLanguage == "en" }

    private enum Tab: Hashable { case video, beat }
    @State private var tab: Tab = .video

    var body: some View {
        ZStack {
            PaperBackground()
            VStack(spacing: 16) {
                Picker("", selection: $tab) {
                    Text(isEnglish ? "Video" : "Video").tag(Tab.video)
                    Text(isEnglish ? "Backing beat" : "Nhạc beat").tag(Tab.beat)
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, 24)
                .padding(.top, 8)

                switch tab {
                case .video:
                    SecureVideoPlayer(songId: song.id, isPortrait: true)
                        .aspectRatio(9.0 / 16.0, contentMode: .fit)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                        .padding(.horizontal, 24)
                case .beat:
                    BeatPlayerView(song: song)
                }
                Spacer(minLength: 0)
            }
            .readableContentWidth()
        }
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .principal) {
                OverlineLabel(text: song.title)
            }
        }
    }
}

// MARK: - Beat

/// Audio-only: the beat is an MP4 with a still image, so no video layer is shown.
private struct BeatPlayerView: View {
    let song: PremiumSong
    @AppStorage("appLanguage") private var appLanguage: String = "vi"
    private var isEnglish: Bool { appLanguage == "en" }

    @StateObject private var model = BeatPlayerModel()

    var body: some View {
        VStack(spacing: 20) {
            Image(systemName: "waveform")
                .font(.system(size: 56))
                .foregroundColor(Color.woodDark)
                .padding(.top, 40)
            Text(isEnglish ? "Play along with the beat" : "Đánh theo nhạc beat")
                .font(.system(size: 16, weight: .semibold))
                .foregroundColor(Color.inkDark)

            if model.isLoading {
                ProgressView()
            } else if let message = model.errorMessage {
                Text(message)
                    .font(.system(size: 13))
                    .foregroundColor(Color.inkMuted)
                    .multilineTextAlignment(.center)
                Button(isEnglish ? "Retry" : "Thử lại") {
                    Task { await model.load(songId: song.id) }
                }
            } else {
                Button {
                    model.toggle()
                } label: {
                    Image(systemName: model.isPlaying ? "pause.fill" : "play.fill")
                        .font(.title)
                        .foregroundColor(Color.paper)
                        .frame(width: 64, height: 64)
                        .background(Circle().fill(Color.woodDark))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 24)
        .task { await model.load(songId: song.id) }
        .onDisappear { model.pause() }
    }
}

@MainActor
private final class BeatPlayerModel: ObservableObject {
    @Published var isLoading = false
    @Published var isPlaying = false
    @Published var errorMessage: String?
    private var player: AVPlayer?

    func load(songId: String) async {
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }
        do {
            let grant = try await PlaybackServiceProvider.current.grant(songId: songId, kind: .beat)
            let newPlayer = VideoManager.shared.createSecurePlayer(with: grant.url)
            player = newPlayer
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func toggle() {
        guard let player else { return }
        if isPlaying { player.pause() } else { player.play() }
        isPlaying.toggle()
    }

    func pause() {
        player?.pause()
        isPlaying = false
    }
}
