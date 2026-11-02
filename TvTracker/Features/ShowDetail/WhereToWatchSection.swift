import SwiftUI
import TrackerKit

/// Where the show streams in the user's region, from JustWatch through TMDB.
struct WhereToWatchSection: View {
    let show: TrackedShow
    let imdbID: String
    let whereToWatch: WhereToWatch

    @Environment(ShowLibrary.self) private var library

    var body: some View {
        Section {
            Group {
                switch whereToWatch.state(forIMDbID: imdbID) {
                case nil, .loading:
                    HStack(spacing: 10) {
                        ProgressView()
                        Text("Finding streaming services…").foregroundStyle(.secondary)
                    }
                case .notListed:
                    noOffers
                case .failed(let error):
                    VStack(alignment: .leading, spacing: 6) {
                        Text(error.localizedDescription).foregroundStyle(.secondary)
                        Button("Try Again") { Task { await whereToWatch.load(imdbID: imdbID) } }
                    }
                case .loaded(let availability) where availability.isEmpty:
                    noOffers
                case .loaded(let availability):
                    offers(availability)
                }
            }
            .task(id: imdbID) { await whereToWatch.load(imdbID: imdbID) }
        } header: {
            Text("Where to Watch")
        } footer: {
            Text("Offers in \(regionName), from JustWatch through TMDB. Touch and hold a service to watch on it.")
        }
    }

    private var noOffers: some View {
        Text("No streaming offers in \(regionName).")
            .foregroundStyle(.secondary)
            .accessibilityIdentifier("noStreamingOffers")
    }

    @ViewBuilder
    private func offers(_ availability: WatchAvailability) -> some View {
        ForEach(availability.stream) { provider in
            ProviderRow(provider: provider, detail: String(localized: "Subscription"), show: show)
        }
        ForEach(availability.free) { provider in
            ProviderRow(provider: provider, detail: String(localized: "Free"), show: show)
        }
        if !availability.purchase.isEmpty {
            LabeledContent("Buy or Rent", value: availability.purchase.map(\.name).formatted(.list(type: .and)))
        }
        if let link = availability.link {
            Link(destination: link) {
                Label("All Offers", systemImage: "arrow.up.right.square")
            }
            .accessibilityIdentifier("allOffersLink")
        }
    }

    private var regionName: String {
        Locale.current.localizedString(forRegionCode: whereToWatch.region) ?? whereToWatch.region
    }
}

/// One streaming service, with an action that makes it the show's platform.
private struct ProviderRow: View {
    let provider: WatchProvider
    let detail: String
    let show: TrackedShow

    @Environment(ShowLibrary.self) private var library

    var body: some View {
        HStack(spacing: 12) {
            logo
            VStack(alignment: .leading, spacing: 2) {
                Text(provider.name)
                Text(detail).font(.subheadline).foregroundStyle(.secondary)
            }
            Spacer()
            if isPlatform {
                Image(systemName: "checkmark")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(.tint)
                    .accessibilityLabel(Text("Your platform"))
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("provider-\(provider.id)")
        .contextMenu {
            Button("Watch on \(provider.name)", systemImage: "play.tv", action: choose)
                .disabled(isPlatform)
        }
        .accessibilityAction(named: Text("Watch on \(provider.name)"), choose)
    }

    private var logo: some View {
        AsyncImage(url: provider.logoURL) { image in
            image.resizable().scaledToFit()
        } placeholder: {
            Image(systemName: "play.tv")
                .font(.body)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(.fill.tertiary)
        }
        .frame(width: 36, height: 36)
        .clipShape(.rect(cornerRadius: 8))
        .accessibilityHidden(true)
    }

    private var isPlatform: Bool {
        show.displayPlatformName == provider.name
    }

    private func choose() {
        library.setCustomPlatformName(provider.name, for: show)
    }
}
