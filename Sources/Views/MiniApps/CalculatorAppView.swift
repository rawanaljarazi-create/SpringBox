import SwiftUI

struct CalculatorAppView: View {
    @EnvironmentObject var sb: SpringBoardState

    @State private var display = "0"
    @State private var storedValue: Double? = nil
    @State private var pendingOp: String? = nil
    @State private var shouldReset = false

    private let rows: [[String]] = [
        ["C", "±", "%", "÷"],
        ["7", "8", "9", "×"],
        ["4", "5", "6", "−"],
        ["1", "2", "3", "+"],
        ["0", ".", "="]
    ]

    var body: some View {
        VStack(spacing: 12) {
            HStack {
                Spacer()
                Button("Close") { sb.activeApp = nil }
                    .font(.subheadline.bold())
                    .foregroundColor(.orange)
            }
            .padding(.top, 52)
            .padding(.horizontal, 20)

            Spacer()

            HStack {
                Spacer()
                Text(display)
                    .font(.system(size: 68, weight: .light, design: .rounded))
                    .foregroundColor(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.45)
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 8)

            ForEach(rows, id: \.self) { row in
                HStack(spacing: 12) {
                    ForEach(row, id: \.self) { key in
                        Button {
                            tap(key)
                        } label: {
                            Text(key)
                                .font(.system(size: 28, weight: .medium))
                                .foregroundColor(foreground(for: key))
                                .frame(maxWidth: key == "0" ? .infinity : 76, minHeight: 74, maxHeight: 74)
                                .background(background(for: key))
                                .clipShape(Capsule())
                        }
                    }
                }
                .padding(.horizontal, 16)
            }
        }
        .padding(.bottom, 42)
        .background(Color.black.ignoresSafeArea())
    }

    private func background(for key: String) -> Color {
        if ["÷", "×", "−", "+", "="].contains(key) { return .orange }
        if ["C", "±", "%"].contains(key) { return Color(.systemGray) }
        return Color(hex: "27272A")
    }

    private func foreground(for key: String) -> Color {
        ["C", "±", "%"].contains(key) ? .black : .white
    }

    private func tap(_ key: String) {
        switch key {
        case "C":
            display = "0"
            storedValue = nil
            pendingOp = nil
            shouldReset = false
        case "±":
            if let v = Double(display) { display = format(-v) }
        case "%":
            if let v = Double(display) { display = format(v / 100.0) }
        case "÷", "×", "−", "+":
            storedValue = Double(display)
            pendingOp = key
            shouldReset = true
        case "=":
            guard let lhs = storedValue, let rhs = Double(display), let op = pendingOp else { return }
            let result: Double
            switch op {
            case "+": result = lhs + rhs
            case "−": result = lhs - rhs
            case "×": result = lhs * rhs
            case "÷": result = rhs == 0 ? 0 : lhs / rhs
            default: result = rhs
            }
            display = format(result)
            storedValue = nil
            pendingOp = nil
            shouldReset = true
        case ".":
            if shouldReset {
                display = "0."
                shouldReset = false
            } else if !display.contains(".") {
                display += "."
            }
        default:
            if shouldReset || display == "0" {
                display = key
                shouldReset = false
            } else {
                display += key
            }
        }
    }

    private func format(_ value: Double) -> String {
        if value.truncatingRemainder(dividingBy: 1) == 0 && abs(value) < 1e12 {
            return String(Int(value))
        }
        return String(format: "%.6g", value)
    }
}
