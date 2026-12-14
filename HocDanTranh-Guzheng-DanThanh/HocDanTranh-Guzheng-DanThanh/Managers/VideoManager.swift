//
//  VideoManager.swift
//  Dan Thanh Guzheng
//
//  Builds the AVPlayer used for premium playback (URLs come from PlaybackService)
//

import Foundation
import AVFoundation

/// Manager responsible for preparing secure players
class VideoManager {
    
    static let shared = VideoManager()
    
    private init() {}
    
    // MARK: - Public Methods
    
    /// Create an AVPlayer configured for secure playback
    /// - Parameter url: The video URL
    /// - Returns: Configured AVPlayer instance
    func createSecurePlayer(with url: URL) -> AVPlayer {
        let playerItem = AVPlayerItem(url: url)
        
        // Configure for security
        playerItem.preferredForwardBufferDuration = 2.0 // Limit buffer
        
        let player = AVPlayer(playerItem: playerItem)
        player.allowsExternalPlayback = false // Disable AirPlay
        
        return player
    }
    
    // MARK: - Error Handling
    
    enum VideoError: LocalizedError {
        case invalidURL
        case networkError
        case unauthorized
        
        var errorDescription: String? {
            switch self {
            case .invalidURL:
                return "Invalid video URL"
            case .networkError:
                return "Network connection error"
            case .unauthorized:
                return "You don't have access to this video"
            }
        }
    }
}
