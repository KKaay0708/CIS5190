//
//  CIS5190App.swift
//  CIS5190
//
//  Created by Kaitlyn Kwan on 11/28/25.
//

import SwiftUI
import SwiftData

@main
struct CIS5190App: App {
    var body: some Scene {
        WindowGroup {
            ContentView()
        }
        .modelContainer(for: PhotoAsset.self)
    }
}
