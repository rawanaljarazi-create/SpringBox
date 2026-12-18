import SwiftUI

struct RespringOverlayView: View {
    @State private var rotation: Double = 0

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            VStack(spacing: 18) {
                ZStack {
                    ForEach(0..<12, id: \.self) { i in
                        Capsule()
                            .fill(Color.white.opacity(Double(i + 1) / 12.0))
                            .frame(width: 3.5, height: 11)
                            .offset(y: -15)
                            .rotationEffect(.degrees(Double(i) * 30))
                    }
                }
                .rotationEffect(.degrees(rotation))
                .onAppear {
                    withAnimation(.linear(duration: 0.95).repeatForever(autoreverses: false)) {
                        rotation = 360
                    }
                }

                Text("Respringing SpringBoard…")
                    .font(.system(size: 13, weight: .medium, design: .rounded))
                    .foregroundColor(.white.opacity(0.55))
            }
        }
        .transition(.opacity)
    }
}
