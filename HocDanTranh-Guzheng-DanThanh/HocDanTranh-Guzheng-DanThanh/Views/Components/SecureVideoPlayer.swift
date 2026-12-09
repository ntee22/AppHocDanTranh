//
//  SecureVideoPlayer.swift
//  Dan Thanh Guzheng
//
//  Secure AVPlayer-based video player with watermark and portrait orientation support
//

import SwiftUI
import AVKit
import Combine

/// Secure video player (Cloudflare/AVPlayer) with dynamic watermark overlay.
/// For YouTube free videos use `YouTubePlayerView` instead.
struct SecureVideoPlayer: View {

    /// Premium song to play; the signed URL and watermark ID come from `PlaybackService`.
    let songId: String
    /// `true` if the video was recorded in portrait (9:16). Determines aspect ratio.
    var isPortrait: Bool = true

    @StateObject private var playerManager = SecurePlayerManager()
    @State private var watermarkPosition: CGPoint = .zero
    @State private var playerSize: CGSize = .zero
    @State private var isScreenCaptured = ScreenCapture.isCaptured

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                // Video Player
                if let player = playerManager.player {
                    VideoPlayer(player: player)
                        .onAppear {
                            initializeWatermarkPosition(in: geometry.size)
                            startWatermarkAnimation()
                        }
                } else if playerManager.isLoading {
                    loadingView
                } else if playerManager.errorMessage != nil {
                    errorView
                }

                // Dynamic Watermark Overlay
                if playerManager.player != nil {
                    watermarkOverlay
                        .position(watermarkPosition)
                        .allowsHitTesting(false)
                }

                // Custom Controls
                if playerManager.player != nil {
                    customControls
                }
            }
            .background(Color.black)
            .overlay { if isScreenCaptured { captureCover } }
            .onReceive(NotificationCenter.default.publisher(for: UIScreen.capturedDidChangeNotification)) { _ in
                isScreenCaptured = ScreenCapture.isCaptured
                if isScreenCaptured { playerManager.pause() }
            }
            .onDisappear { playerManager.pause() }
            .onChange(of: geometry.size) { _, newSize in
                // The player can resize (e.g. iPhone Duo fold/unfold) —
                // re-anchor so the watermark never ends up outside it.
                initializeWatermarkPosition(in: newSize)
            }
        }
        .task {
            await playerManager.loadVideo(songId: songId)
        }
    }

    // MARK: - Capture cover

    /// iOS has no DRM, so a recording can only be detected: hide the picture and pause.
    private var captureCover: some View {
        VStack(spacing: 12) {
            Image(systemName: "record.circle")
                .font(.system(size: 36))
            Text("Không thể xem khi đang quay màn hình")
                .font(.callout)
                .multilineTextAlignment(.center)
        }
        .foregroundColor(.white)
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.black)
    }

    // MARK: - Watermark Overlay

    private var watermarkOverlay: some View {
        Text(playerManager.watermarkID)
            .font(.system(size: 12, weight: .medium, design: .monospaced))
            .foregroundColor(.white.opacity(0.4))
            .padding(8)
            .background(
                RoundedRectangle(cornerRadius: 6)
                    .fill(Color.black.opacity(0.3))
            )
            .shadow(color: .black.opacity(0.5), radius: 2)
    }

    // MARK: - Custom Controls

    private var customControls: some View {
        VStack {
            Spacer()

            HStack(spacing: 24) {
                Button {
                    playerManager.togglePlayPause()
                } label: {
                    Image(systemName: playerManager.isPlaying ? "pause.fill" : "play.fill")
                        .font(.title2)
                        .foregroundColor(.white)
                        .frame(width: 44, height: 44)
                        .background(Circle().fill(Color.primaryTeal))
                }

                Spacer()
            }
            .padding()
        }
    }

    // MARK: - Loading View

    private var loadingView: some View {
        VStack(spacing: 16) {
            ProgressView()
                .tint(.primaryTeal)
                .scaleEffect(1.5)

            Text(L10n.loadingLesson)
                .font(.caption)
                .foregroundColor(.white)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.black)
    }

    // MARK: - Error View

    private var errorView: some View {
        VStack(spacing: 16) {
            Image(systemName: "exclamationmark.triangle")
                .font(.system(size: 40))
                .foregroundColor(.red.opacity(0.8))

            Text(playerManager.errorMessage ?? L10n.failedToLoadVideo)
                .font(.caption)
                .foregroundColor(.white)
                .multilineTextAlignment(.center)

            Button(L10n.retry) {
                Task {
                    await playerManager.loadVideo(songId: songId)
                }
            }
            .font(.buttonText)
            .foregroundColor(.white)
            .padding(.horizontal, 20)
            .padding(.vertical, 10)
            .background(Capsule().fill(Color.primaryTeal))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.black)
    }

    // MARK: - Watermark Animation

    private func initializeWatermarkPosition(in size: CGSize) {
        playerSize = size
        watermarkPosition = CGPoint(x: size.width - 100, y: 40)
    }

    private func startWatermarkAnimation() {
        Timer.scheduledTimer(withTimeInterval: 8.0, repeats: true) { _ in
            guard let player = playerManager.player,
                  player.timeControlStatus == .playing else { return }

            withAnimation(.easeInOut(duration: 3.0)) {
                let w = playerSize.width
                let h = playerSize.height
                let positions: [CGPoint] = [
                    CGPoint(x: 100, y: 40),
                    CGPoint(x: w - 100, y: 40),
                    CGPoint(x: 100, y: h * 0.4),
                    CGPoint(x: w - 100, y: h * 0.4),
                ]
                watermarkPosition = positions.randomElement() ?? watermarkPosition
            }
        }
    }
}

// MARK: - Screen capture state

enum ScreenCapture {
    /// True while the screen is being recorded, mirrored or AirPlayed.
    static var isCaptured: Bool {
        UIApplication.shared.connectedScenes
            .compactMap { ($0 as? UIWindowScene)?.screen }
            .contains { $0.isCaptured }
    }
}

// MARK: - Secure Player Manager

@MainActor
class SecurePlayerManager: ObservableObject {
    @Published var player: AVPlayer?
    @Published var isLoading = false
    @Published var isPlaying = false
    @Published var errorMessage: String?
    @Published var watermarkID = ""

    func loadVideo(songId: String) async {
        isLoading = true
        errorMessage = nil

        do {
            let grant = try await PlaybackServiceProvider.current.grant(songId: songId, kind: .video)
            watermarkID = grant.watermarkID
            let newPlayer = VideoManager.shared.createSecurePlayer(with: grant.url)
            setupPlayerObserver(newPlayer)
            player = newPlayer
            isLoading = false
        } catch {
            isLoading = false
            errorMessage = error.localizedDescription
        }
    }

    func pause() {
        player?.pause()
        isPlaying = false
    }

    func togglePlayPause() {
        guard let player = player else { return }

        if player.timeControlStatus == .playing {
            player.pause()
            isPlaying = false
        } else {
            player.play()
            isPlaying = true
        }
    }

    private func setupPlayerObserver(_ player: AVPlayer) {
        player.addPeriodicTimeObserver(
            forInterval: CMTime(seconds: 0.5, preferredTimescale: 600),
            queue: .main
        ) { [weak self] _ in
            self?.isPlaying = player.timeControlStatus == .playing
        }
    }
}

#Preview {
    SecureVideoPlayer(songId: "su_thanh_hoa", isPortrait: true)
        .frame(height: 693)
}
