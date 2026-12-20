import SwiftUI

@main
struct XremoteApp: App {
    @State private var store = HostStore()
    @State private var tailscale = TailscaleControl()
    @AppStorage(SettingKey.language) private var language = AppLanguageChoice.system

    init() {
        UserDefaults.standard.register(defaults: [SettingKey.pointerSpeed: 1.4, SettingKey.copiesClipboard: true, SettingKey.showsMouse: true])
    }

    var body: some Scene {
        WindowGroup {
            HostListView()
                .environment(store)
                .environment(tailscale)
                .onOpenURL(perform: tailscale.handle)
                .tint(Color("Brand"))
                .environment(\.locale, language.locale ?? .autoupdatingCurrent)
        }
    }
}
