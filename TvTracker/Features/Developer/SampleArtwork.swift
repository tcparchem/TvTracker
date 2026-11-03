#if DEBUG
    import SwiftUI

    /// Made-up poster art for the sample shows, so previews, UI tests and screenshots look like a real library.
    /// `PosterView` draws it for `SampleCatalog.artworkURL(forShowID:)`. It uses no network and no bundled images.
    struct SampleArtwork: View {
        let showID: Int
        let width: CGFloat

        private var style: Style { Style.forShow(showID) }
        /// Small thumbnails show only the motif, because the title would not be legible.
        private var showsTitle: Bool { width >= 80 }

        var body: some View {
            ZStack {
                LinearGradient(colors: [style.top, style.bottom], startPoint: .top, endPoint: .bottom)
                RadialGradient(
                    colors: [.white.opacity(0.28), .clear],
                    center: .init(x: 0.5, y: showsTitle ? 0.36 : 0.45),
                    startRadius: 0,
                    endRadius: width * 0.7
                )
                Image(systemName: style.symbol)
                    .font(.system(size: width * (showsTitle ? 0.42 : 0.5), weight: .medium))
                    .symbolRenderingMode(.hierarchical)
                    .foregroundStyle(style.ink)
                    .shadow(color: .black.opacity(0.25), radius: width * 0.04, y: width * 0.02)
                    .offset(y: showsTitle ? -width * 0.16 : 0)
                if showsTitle {
                    VStack(spacing: width * 0.03) {
                        Spacer()
                        Text(style.title.uppercased())
                            .font(.system(size: width * 0.12, weight: .heavy, design: .serif))
                            .kerning(width * 0.008)
                            .multilineTextAlignment(.center)
                            .lineLimit(2)
                            .minimumScaleFactor(0.6)
                        Rectangle()
                            .frame(width: width * 0.2, height: max(1, width * 0.012))
                            .opacity(0.7)
                    }
                    .foregroundStyle(style.ink)
                    .padding(.horizontal, width * 0.08)
                    .padding(.bottom, width * 0.12)
                }
            }
            .environment(\.colorScheme, .light)
            .dynamicTypeSize(.large)
        }
    }

    extension SampleArtwork {
        struct Style {
            let title: String
            let symbol: String
            let top: Color
            let bottom: Color
            var ink: Color = .white

            static func forShow(_ id: Int) -> Style {
                switch id {
                case 1001:
                    Style(title: "Northern Lights", symbol: "sparkles", top: Color(0x0B1D3A), bottom: Color(0x23B59A))
                case 1002:
                    Style(title: "Signal Fire", symbol: "flame.fill", top: Color(0x2B0A0A), bottom: Color(0xE8601C))
                case 1003:
                    Style(
                        title: "The Quiet Hours", symbol: "moon.stars.fill", top: Color(0x15132E),
                        bottom: Color(0x6A5ACD))
                case 1004:
                    Style(
                        title: "Harbor City", symbol: "building.2.fill", top: Color(0x0C1E2E), bottom: Color(0x3B82C4))
                case 1005:
                    Style(
                        title: "Paper Moons", symbol: "moon.fill", top: Color(0xF6EEDC), bottom: Color(0xD4AE72),
                        ink: Color(0x3A2A14))
                case 1006:
                    Style(
                        title: "Glass Orchard", symbol: "leaf.fill", top: Color(0x0D3326), bottom: Color(0x6DBE7A))
                case 1007:
                    Style(
                        title: "Lantern Street", symbol: "lightbulb.fill", top: Color(0x24153A),
                        bottom: Color(0xF0A93B))
                case 1008:
                    Style(
                        title: "Copper Coast", symbol: "water.waves", top: Color(0x10324A), bottom: Color(0xD27A3A))
                case 1009:
                    Style(
                        title: "Ember Falls", symbol: "mountain.2.fill", top: Color(0x1C1A22), bottom: Color(0xD9482B))
                default:
                    Style(title: "Sample", symbol: "tv", top: Color(0x3A3A40), bottom: Color(0x75757F))
                }
            }
        }
    }

    extension Color {
        /// A color from a hexadecimal RGB value, for example `0x0B1D3A`.
        fileprivate init(_ rgb: UInt32) {
            self.init(
                red: Double((rgb >> 16) & 0xFF) / 255,
                green: Double((rgb >> 8) & 0xFF) / 255,
                blue: Double(rgb & 0xFF) / 255
            )
        }
    }

    #Preview {
        ScrollView(.horizontal) {
            HStack {
                ForEach(1001...1009, id: \.self) { id in
                    VStack {
                        SampleArtwork(showID: id, width: 110).frame(width: 110, height: 165)
                        SampleArtwork(showID: id, width: 44).frame(width: 44, height: 66)
                    }
                    .clipShape(.rect(cornerRadius: 10))
                }
            }
            .padding()
        }
    }
#endif
