import SwiftUI

struct RootView: View {
    @EnvironmentObject private var store: ConfigStore

    var body: some View {
        Group {
            if let connection = store.connection {
                DashboardContainerView(connection: connection)
            } else {
                SetupView()
            }
        }
        .animation(.default, value: store.connection == nil)
    }
}
