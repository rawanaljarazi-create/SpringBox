import SwiftUI

@main
struct SpringBoxApp: App {
    @StateObject private var springBoard = SpringBoardState()
    @StateObject private var sileo = SileoStore()

    var body: some Scene {
        WindowGroup {
            SpringBoardView()
                .environmentObject(springBoard)
                .environmentObject(sileo)
                .statusBarHidden(false)
        }
    }
}
