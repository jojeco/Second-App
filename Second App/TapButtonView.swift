//
//  TapButtonView.swift
//  Second App
//
//  The main tap target, extracted verbatim from ContentView.
//

import SwiftUI

struct TapButtonView: View {
    let action: () -> Void
    var label: String = "Tap Me!"
    // Button is a circle, so corner radius is half the diameter.
    private let diameter: CGFloat = 150

    var body: some View {
        Button(action: action) {
            Text(label)
                .font(.title)
                .fontWeight(.bold)
                .padding()
                .frame(width: diameter, height: diameter)
                .background(Color.blue)
                .foregroundColor(.white)
                .cornerRadius(diameter / 2)
                .shadow(radius: 10)
        }
        .padding()
    }
}
