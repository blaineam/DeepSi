//
//  DeepsiApp.swift
//  Deepsi
//
//  Created by blaine on 5/21/23.
//

import SwiftUI
import StoreKit

@main
struct DeepsiApp: App {
    init() {
        #if DEBUG
        // Hermetic XCUITest mode (UITestMode.swift): volatile settings, no
        // animations, and no rating bookkeeping.
        UITestMode.prepareForLaunch()
        if UITestMode.isActive { return }
        #endif
        // Track app launch for rating prompt 
        AppStoreRatingManager.shared.incrementLaunchCount()
        ProStore.shared.start()
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
        }
    }
}
