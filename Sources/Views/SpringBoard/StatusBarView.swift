import SwiftUI
import UIKit

struct StatusBarView: View {
    @EnvironmentObject var sb: SpringBoardState
    var onTapLeft: () -> Void
    var onTapRight: () -> Void

    @State private var batteryLevel: Float = UIDevice.current.batteryLevel
    @State private var batteryState: UIDevice.BatteryState = UIDevice.current.batteryState

    private let timer = Timer.publish(every: 15, on: .main, in: .common).autoconnect()

    var body: some View {
        TimelineView(.periodic(from: .now, by: 15)) { context in
            HStack(spacing: 0) {
                // Left: Time + Zeppelin custom carrier
                Button(action: onTapLeft) {
                    HStack(spacing: 6) {
                        Text(formatTime(context.date))
                            .font(.system(size: 15, weight: .semibold, design: .rounded))
                            .monospacedDigit()

                        if sb.isTweakInstalled("com.springbox.tweak.zeppelin") && sb.settings.zeppelinEnabled && !sb.settings.carrierText.isEmpty {
                            Text(sb.settings.carrierText)
                                .font(.system(size: 12, weight: .medium))
                                .opacity(0.9)
                                .lineLimit(1)
                        }
                    }
                    .foregroundColor(.white)
                    .padding(.vertical, 6)
                    .padding(.horizontal, 4)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                Spacer()

                // Right: Signal + Wi-Fi + Live Battery (tap opens Control Center)
                Button(action: onTapRight) {
                    HStack(spacing: 6) {
                        Image(systemName: "cellularbars")
                            .font(.system(size: 13, weight: .semibold))
                        Image(systemName: "wifi")
                            .font(.system(size: 13, weight: .semibold))
                        batteryPill
                    }
                    .foregroundColor(.white)
                    .padding(.vertical, 6)
                    .padding(.horizontal, 4)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 22)
            .padding(.top, 6)
            .shadow(color: .black.opacity(0.35), radius: 2, y: 1)
        }
        .onAppear {
            UIDevice.current.isBatteryMonitoringEnabled = true
            refreshBattery()
        }
        .onReceive(timer) { _ in
            refreshBattery()
        }
    }

    private var batteryPercent: Int {
        let lvl = batteryLevel < 0 ? 0.87 : batteryLevel
        return max(1, min(100, Int(round(lvl * 100))))
    }

    private var isCharging: Bool {
        batteryState == .charging || batteryState == .full
    }

    private var batteryPill: some View {
        HStack(spacing: 3) {
            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: 4)
                    .stroke(Color.white.opacity(0.65), lineWidth: 1.2)
                    .frame(width: 26, height: 13)
                RoundedRectangle(cornerRadius: 2.5)
                    .fill(isCharging ? Color.green : (batteryPercent <= 20 ? Color.red : Color.white))
                    .frame(width: max(3, CGFloat(batteryPercent) / 100.0 * 22.0), height: 9)
                    .padding(.leading, 2)
                Text("\(batteryPercent)")
                    .font(.system(size: 8.5, weight: .bold))
                    .foregroundColor(batteryPercent > 50 ? .black : .white)
                    .frame(width: 26, height: 13)
            }
            if isCharging {
                Image(systemName: "bolt.fill")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundColor(.green)
            }
        }
    }

    private func refreshBattery() {
        batteryLevel = UIDevice.current.batteryLevel
        batteryState = UIDevice.current.batteryState
    }

    private func formatTime(_ date: Date) -> String {
        let df = DateFormatter()
        df.dateFormat = "h:mm"
        return df.string(from: date)
    }
}
