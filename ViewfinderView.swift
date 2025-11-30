//
//  ViewfinderView.swift
//  CIS5190
//
//  Created by Kaitlyn Kwan on 11/30/25.
//

import SwiftUI

struct ViewfinderView: View {
    @Binding var image: Image?

    var body: some View {
        ZStack {
            if let image {
                image
                    .resizable()
                    .scaledToFill()
                    .clipped()
            } else {
                Color.black
                    .overlay(
                        ProgressView()
                            .controlSize(.large)
                    )
            }
        }
        .accessibilityLabel("View Finder")
        .accessibilityAddTraits([.isImage])
    }
}
