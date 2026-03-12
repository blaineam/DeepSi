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
        // Track app launch for rating prompt 
        AppStoreRatingManager.shared.incrementLaunchCount()
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
        }
    }
}
