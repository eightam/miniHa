import SwiftUI

@main
struct MiniHAApp: App {
    @StateObject private var store = ConfigStore()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(store)
                .onOpenURL { url in
                    store.handlePayload(url.absoluteString)
                }
        }
    }
}
