import UIKit
import Combine

class ThumbnailLoader: ObservableObject {
    @Published var image: UIImage?
    /// No cover could be found; views show a placeholder instead of spinning forever.
    @Published var failed = false

    func load(for item: VideoItem) {
        guard image == nil else { return }

        if let stored = item.thumbnailURL, let url = URL(string: stored) {
            fetchImage(from: url)
            return
        }

        switch item.source {

        case .youtube:
            guard let id = extractYouTubeID(from: item.url),
                  let url = URL(string: "https://img.youtube.com/vi/\(id)/mqdefault.jpg")
            else { return fail() }
            fetchImage(from: url)

        case .tiktok:
            // TikTok's oEmbed no longer returns a cover, so don't hit the network:
            // show the "Video TikTok" placeholder straight away.
            fail()
        }
    }

    private func fetchImage(from url: URL) {
        URLSession.shared.dataTask(with: url) { [weak self] data, _, _ in
            guard let data, let img = UIImage(data: data) else { self?.fail(); return }
            DispatchQueue.main.async { self?.image = img }
        }.resume()
    }

    private func fail() {
        DispatchQueue.main.async { self.failed = true }
    }

    private func extractYouTubeID(from url: String) -> String? {
        // ?v=VIDEO_ID  (standard watch URL)
        if let range = url.range(of: "v=") {
            let after = url[range.upperBound...]
            let id = String(after.prefix(11))
            if id.count == 11 { return id }
        }
        // youtu.be/VIDEO_ID  (short URL, strip any query params)
        if let range = url.range(of: "youtu.be/") {
            let after = url[range.upperBound...]
            let id = String(after.prefix(11))
            if id.count == 11 { return id }
        }
        // /shorts/VIDEO_ID
        if let range = url.range(of: "/shorts/") {
            let after = url[range.upperBound...]
            let id = String(after.prefix(11))
            if id.count == 11 { return id }
        }
        return nil
    }
}
