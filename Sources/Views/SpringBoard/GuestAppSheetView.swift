import SwiftUI
import UIKit

struct GuestVCWrapper: UIViewControllerRepresentable {
    let viewController: UIViewController
    func makeUIViewController(context: Context) -> UIViewController { viewController }
    func updateUIViewController(_ uiViewController: UIViewController, context: Context) {}
}

struct GuestAppLaunchSheetView: View {
    @EnvironmentObject var sb: SpringBoardState
    let record: GuestAppRecord
    let result: LCGuestLaunchResult

    var body: some View {
        NavigationStack {
            if let vc = result.guestViewController {
                GuestVCWrapper(viewController: vc)
                    .ignoresSafeArea()
                    .toolbar {
                        ToolbarItem(placement: .topBarLeading) {
                            Button("Close") {
                                sb.activeGuestRecord = nil
                                sb.activeGuestLaunchResult = nil
                            }
                        }
                    }
            } else {
                List {
                    Section("Guest App Bundle") {
                        LabeledContent("Name", value: record.displayName)
                        LabeledContent("Bundle ID", value: record.bundleId)
                        LabeledContent("Version", value: record.version)
                        LabeledContent("Path", value: record.appBundleRelPath)
                        LabeledContent("dlopen Status", value: result.dlopenSucceeded ? "LOADED" : "BLOCKED")
                    }

                    Section("Mach-O Static Patch Report") {
                        ForEach(Array(record.patchDiagnostics.enumerated()), id: \.offset) { _, line in
                            Text(line)
                                .font(.system(size: 11.5, design: .monospaced))
                        }
                    }

                    Section("In-Process dlopen Log") {
                        ForEach(Array(result.logs.enumerated()), id: \.offset) { _, line in
                            Text(line)
                                .font(.system(size: 11.5, design: .monospaced))
                                .foregroundColor(line.hasPrefix("✘") ? .red : (line.hasPrefix("✔") ? .green : .primary))
                        }
                    }

                    Section {
                        Button(role: .destructive) {
                            sb.removeGuestApp(bundleId: record.bundleId)
                        } label: {
                            Label("Uninstall Guest App from /var/jb/Applications", systemImage: "trash")
                        }
                    }
                }
                .navigationTitle(record.displayName)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) {
                        Button("Close") {
                            sb.activeGuestRecord = nil
                            sb.activeGuestLaunchResult = nil
                        }
                    }
                }
            }
        }
    }
}
