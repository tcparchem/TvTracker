import SwiftUI

#if DEBUG
    import UIKit

    extension Notification.Name {
        /// Posted when the user shakes the device. Debug builds only.
        static let deviceDidShake = Notification.Name("TvTracker.deviceDidShake")
    }

    extension UIWindow {
        // Shake events travel up the responder chain to the window, also when a text field has focus.
        override open func motionEnded(_ motion: UIEvent.EventSubtype, with event: UIEvent?) {
            if motion == .motionShake {
                NotificationCenter.default.post(name: .deviceDidShake, object: nil)
            }
            super.motionEnded(motion, with: event)
        }
    }

    /// Opens the developer menu when the device is shaken.
    private struct ShakeToOpenDeveloperMenu: ViewModifier {
        @State private var isPresented = false

        func body(content: Content) -> some View {
            content
                .onReceive(NotificationCenter.default.publisher(for: .deviceDidShake)) { _ in
                    isPresented = true
                }
                .sheet(isPresented: $isPresented) {
                    DeveloperMenuView()
                }
        }
    }
#endif

extension View {
    /// Shake the device to open the developer menu. Does nothing in release builds.
    func developerMenuOnShake() -> some View {
        #if DEBUG
            modifier(ShakeToOpenDeveloperMenu())
        #else
            self
        #endif
    }
}
