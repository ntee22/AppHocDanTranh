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
    @State private var showFullscreen = false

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

                // The system player draws its own play/pause/scrubber and hides them after
                // a moment, so the picture stays clear. Only fullscreen is added here.
                if playerManager.player != nil {
                    expandButton
                }
            }
            .background(Color.black)
            .overlay { if isScreenCaptured { captureCover } }
            .onReceive(NotificationCenter.default.publisher(for: UIScreen.capturedDidChangeNotification)) { _ in
                isScreenCaptured = ScreenCapture.isCaptured
                if isScreenCaptured { playerManager.pause() }
            }
            // Presenting the fullscreen cover can fire onDisappear: don't pause for that.
            .onDisappear { if !showFullscreen { playerManager.pause() } }
            .fullScreenCover(isPresented: $showFullscreen) {
                if let player = playerManager.player {
                    FullscreenPlayerView(player: player, watermarkID: playerManager.watermarkID) {
                        showFullscreen = false
                    }
                    // Dragging it down uncovers the lesson page, not a blank sheet.
                    .presentationBackground(.clear)
                }
            }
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

    // MARK: - Fullscreen

    private var expandButton: some View {
        VStack {
            Spacer()
            HStack {
                Spacer()
                if let player = playerManager.player {
                    MuteButton(player: player, size: 32)
                }
                Button {
                    showFullscreen = true
                } label: {
                    Image(systemName: "arrow.up.left.and.arrow.down.right")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundColor(.white)
                        .frame(width: 32, height: 32)
                        .background(Circle().fill(Color.black.opacity(0.5)))
                }
                .accessibilityLabel("Toàn màn hình")
            }
            .padding(.trailing, 10)
            .padding(.bottom, 60)   // clears the system scrubber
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
    private var statusObserver: AnyCancellable?

    func loadVideo(songId: String) async {
        isLoading = true
        errorMessage = nil

        do {
            let grant = try await PlaybackServiceProvider.current.grant(songId: songId, kind: .video)
            watermarkID = grant.watermarkID
            let newPlayer = VideoManager.shared.createSecurePlayer(with: grant.url)
            setupPlayerObserver(newPlayer)
            PlaybackCoordinator.shared.register("video") { [weak self] in self?.pause() }
            statusObserver = newPlayer.publisher(for: \.timeControlStatus)
                .receive(on: DispatchQueue.main)
                .sink { status in
                    if status == .playing { PlaybackCoordinator.shared.didStartPlaying("video") }
                }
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

// MARK: - Mute

private struct MuteButton: View {
    let player: AVPlayer
    let size: CGFloat
    @State private var isMuted = false

    var body: some View {
        Button {
            player.isMuted.toggle()
        } label: {
            Image(systemName: isMuted ? "speaker.slash.fill" : "speaker.wave.2.fill")
                .font(.system(size: 13, weight: .bold))
                .foregroundColor(.white)
                .frame(width: size, height: size)
                .background(Circle().fill(Color.black.opacity(0.5)))
        }
        .accessibilityLabel(isMuted ? "Bật tiếng" : "Tắt tiếng")
        // Follow the player, so the system's own mute control stays in step.
        .onReceive(player.publisher(for: \.isMuted).receive(on: DispatchQueue.main)) { isMuted = $0 }
    }
}

// MARK: - Fullscreen player

/// Same player, full screen, still carrying the buyer's watermark and the recording cover.
private struct FullscreenPlayerView: View {
    let player: AVPlayer
    let watermarkID: String
    let onClose: () -> Void

    @State private var isCaptured = ScreenCapture.isCaptured
    @State private var tagPosition = CGPoint(x: 90, y: 110)
    /// Gesture state snaps back by itself, also when the system cancels the drag.
    @GestureState(resetTransaction: Transaction(animation: .spring(duration: 0.25)))
    private var dragOffset: CGFloat = 0

    /// Swipe down to close, as in the system's own video player. Mostly-sideways drags are
    /// left alone so scrubbing still works.
    private var swipeToClose: some Gesture {
        DragGesture(minimumDistance: 20, coordinateSpace: .global)
            .updating($dragOffset) { value, offset, _ in
                let down = value.translation.height
                offset = down > abs(value.translation.width) ? down : 0
            }
            .onEnded { value in
                let down = value.translation.height
                guard down > abs(value.translation.width) else { return }
                if down > 120 || value.predictedEndTranslation.height > 300 { onClose() }
            }
    }

    var body: some View {
        GeometryReader { geo in
            ZStack {
                Color.black.ignoresSafeArea()
                VideoPlayer(player: player)
                    .ignoresSafeArea()

                Text(watermarkID)
                    .font(.system(size: 12, weight: .medium, design: .monospaced))
                    .foregroundColor(.white.opacity(0.4))
                    .padding(8)
                    .background(RoundedRectangle(cornerRadius: 6).fill(Color.black.opacity(0.3)))
                    .position(tagPosition)
                    .allowsHitTesting(false)

                VStack {
                    HStack {
                        Button(action: onClose) {
                            Image(systemName: "xmark")
                                .font(.system(size: 15, weight: .bold))
                                .foregroundColor(.white)
                                .frame(width: 40, height: 40)
                                .background(Circle().fill(Color.black.opacity(0.5)))
                        }
                        .accessibilityLabel("Đóng")
                        MuteButton(player: player, size: 40)
                        Spacer()
                    }
                    .padding(.leading, 16)
                    .padding(.top, 8)
                    Spacer()
                }

                if isCaptured {
                    VStack(spacing: 12) {
                        Image(systemName: "record.circle").font(.system(size: 36))
                        Text("Không thể xem khi đang quay màn hình")
                            .font(.callout)
                            .multilineTextAlignment(.center)
                    }
                    .foregroundColor(.white)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color.black.ignoresSafeArea())
                }
            }
            .task(id: geo.size) {
                // Move the tag every few seconds so it can't be cropped out of a recording.
                while !Task.isCancelled {
                    let w = geo.size.width, h = geo.size.height
                    let spots = [CGPoint(x: 100, y: 120), CGPoint(x: w - 100, y: 120),
                                 CGPoint(x: 100, y: h * 0.45), CGPoint(x: w - 100, y: h * 0.45),
                                 CGPoint(x: w / 2, y: h - 160)]
                    withAnimation(.easeInOut(duration: 3)) { tagPosition = spots.randomElement() ?? tagPosition }
                    try? await Task.sleep(nanoseconds: 8_000_000_000)
                }
            }
        }
        .offset(y: dragOffset)
        .simultaneousGesture(swipeToClose)
        .onReceive(NotificationCenter.default.publisher(for: UIScreen.capturedDidChangeNotification)) { _ in
            isCaptured = ScreenCapture.isCaptured
            if isCaptured { player.pause() }
        }
    }
}

#Preview {
    SecureVideoPlayer(songId: "su_thanh_hoa", isPortrait: true)
        .frame(height: 693)
}
