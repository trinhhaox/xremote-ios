import SwiftUI

@main
struct XremoteApp: App {
    @State private var store = HostStore()

    init() {
        UserDefaults.standard.register(defaults: [SettingKey.pointerSpeed: 1.4, SettingKey.copiesClipboard: true, SettingKey.showsMouse: true])
    }

    var body: some Scene {
        WindowGroup {
            HostListView()
                .environment(store)
                .tint(Color("Brand"))
        }
    }
}
