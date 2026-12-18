import SwiftUI

@main
struct MyApp: App {
    var body: some Scene {
        WindowGroup("番茄钟") {
            rootView
        }
        #if os(macOS)
        .windowResizability(.contentSize)
        .defaultSize(width: 480, height: 840)
        #endif
    }

    @ViewBuilder
    private var rootView: some View {
        #if os(macOS)
        ContentView()
            .frame(
                minWidth: 400,
                idealWidth: 480,
                maxWidth: .infinity,
                minHeight: 700,
                idealHeight: 840,
                maxHeight: .infinity
            )
        #else
        ContentView()
        #endif
    }
}
