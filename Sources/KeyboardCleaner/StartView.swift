import Combine
import SwiftUI

struct StartView: View {
    @ObservedObject var controller: LockController
    let showAbout: () -> Void
    @AppStorage("lockTrackpad") private var lockTrackpad = false
    @AppStorage("autoUnlockMinutes") private var minutes = 5
    @State private var trusted = AXIsProcessTrusted()
    @State private var countdown: Int?
    private let poll = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack {
                Text("Keyboard Cleaner").font(.title2.bold())
                Spacer()
                Button("About", action: showAbout).buttonStyle(.link)
                    .disabled(controller.isLocked || countdown != nil)
            }
            if trusted { settings } else { permission }
            if let notice = controller.notice {
                Text(notice).font(.callout).foregroundStyle(.orange)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(24)
        .frame(width: 380, alignment: .leading)
        .onReceive(poll) { _ in
            trusted = AXIsProcessTrusted()
            guard let count = countdown else { return }
            if count > 1 {
                countdown = count - 1
            } else {
                countdown = nil
                controller.lock(pointer: lockTrackpad, seconds: Double(minutes) * 60)
            }
        }
    }

    private var permission: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("To block keys, macOS needs you to allow Keyboard Cleaner under Accessibility. Nothing you type is stored, and the app has no network code.")
                .fixedSize(horizontal: false, vertical: true)
            Button("Allow access…") {
                let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
                _ = AXIsProcessTrustedWithOptions([key: true] as CFDictionary)
                // macOS doesn't show its own prompt every time, so open the page directly too.
                NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
            }
            Text("Turn on Keyboard Cleaner in the list. If it isn't there, click + and choose it from Applications.")
                .font(.callout).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var settings: some View {
        VStack(alignment: .leading, spacing: 16) {
            Toggle("Lock trackpad and mouse too", isOn: $lockTrackpad)
            Picker("Unlock automatically after", selection: $minutes) {
                ForEach([1, 2, 5, 10, 15], id: \.self) { Text("\($0) min").tag($0) }
            }
            .fixedSize()
            Text("To unlock, hold ⌘Q for 2 seconds, or hold both ⌘ keys.")
                .foregroundStyle(.secondary)
            if let countdown {
                HStack {
                    Text("Locking in \(countdown)…").monospacedDigit()
                    Spacer()
                    Button("Cancel") { self.countdown = nil }
                }
            } else {
                Button("Start cleaning") {
                    controller.notice = nil
                    countdown = 3
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
            }
        }
        .disabled(controller.isLocked)
    }
}
