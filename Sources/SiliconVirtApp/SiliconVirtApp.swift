import SwiftUI
import SiliconVirtKit

@main
struct SiliconVirtApp: App {
    @State private var model = AppModel()

    var body: some Scene {
        WindowGroup("SiliconVirt") {
            ContentView()
                .environment(model)
                .frame(minWidth: 1040, minHeight: 680)
        }
        .windowToolbarStyle(.unified(showsTitle: true))
        .commands {
            MachineCommands(model: model)
        }

        Settings {
            DiagnosticsView()
                .environment(model)
        }
    }
}
