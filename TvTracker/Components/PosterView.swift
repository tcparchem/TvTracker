import SwiftUI
import TrackerKit

/// Show artwork in a 2:3 frame, with a neutral placeholder while loading or when there's none.
struct PosterView: View {
    let url: URL?
    var width: CGFloat
    /// A smaller image to show until `url` loads, usually one that's already cached.
    var placeholderURL: URL? = nil

    private var height: CGFloat { (width * 1.5).rounded() }
    private var cornerRadius: CGFloat { max(6, width * 0.1) }

    var body: some View {
        artwork
            .frame(width: width, height: height)
            .clipShape(.rect(cornerRadius: cornerRadius))
            .overlay {
                RoundedRectangle(cornerRadius: cornerRadius)
                    .strokeBorder(.primary.opacity(0.08), lineWidth: 0.5)
            }
            .accessibilityHidden(true)
    }

    @ViewBuilder private var artwork: some View {
        #if DEBUG
            if let showID = url.flatMap(SampleCatalog.artworkShowID(from:)) {
                SampleArtwork(showID: showID, width: width)
            } else {
                remoteImage
            }
        #else
            remoteImage
        #endif
    }

    private var remoteImage: some View {
        AsyncImage(url: url, transaction: Transaction(animation: .easeOut(duration: 0.2))) { phase in
            switch phase {
            case .success(let image):
                image
                    .resizable()
                    .scaledToFill()
            default:
                if let placeholderURL, placeholderURL != url {
                    AsyncImage(url: placeholderURL) { image in
                        image.resizable().scaledToFill()
                    } placeholder: {
                        placeholder
                    }
                } else {
                    placeholder
                }
            }
        }
    }

    private var placeholder: some View {
        Rectangle()
            .fill(.fill.tertiary)
            .overlay {
                Image(systemName: "tv")
                    .font(.system(size: width * 0.32, weight: .light))
                    .foregroundStyle(.tertiary)
            }
    }
}

#Preview {
    HStack {
        PosterView(url: nil, width: 44)
        PosterView(url: nil, width: 110)
    }
}
