import SwiftUI

/// Shown in the unlikely case the on-device database can't be opened.
struct StoreUnavailableView: View {
    let error: any Error

    var body: some View {
        ContentUnavailableView {
            Label("Couldn't Open Your Shows", systemImage: "externaldrive.badge.exclamationmark")
        } description: {
            Text("Your library couldn't be loaded. Restart the app, or free up storage on this device and try again.")
        } actions: {
            Text(error.localizedDescription)
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
    }
}

#Preview {
    StoreUnavailableView(error: CocoaError(.fileReadCorruptFile))
}
