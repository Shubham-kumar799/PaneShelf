import AppKit
import PaneShelfCore
import SwiftUI

struct ShortcutRecorderView: View {
    @Binding var shortcut: HotKeyShortcut?
    let canClear: Bool
    let onRecordingChanged: (Bool) -> Void

    @State private var isRecording = false
    @State private var validationHint: String?
    @State private var keyMonitor: Any?

    var body: some View {
        VStack(alignment: .trailing, spacing: 4) {
            HStack(spacing: 6) {
                Button {
                    if isRecording {
                        stopRecording()
                    } else {
                        startRecording()
                    }
                } label: {
                    Text(buttonTitle)
                        .font(.system(.body, design: isRecording ? .default : .monospaced))
                        .foregroundStyle(isRecording ? Color.accentColor : (shortcut == nil ? Color.secondary : Color.primary))
                        .frame(minWidth: 112)
                }
                .buttonStyle(.bordered)
                .controlSize(.small)

                if shortcut != nil {
                    Button("Clear") {
                        stopRecording()
                        shortcut = nil
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .disabled(!canClear)
                }

                if shortcut != .defaultToggleSidebar {
                    Button("Reset") {
                        stopRecording()
                        shortcut = .defaultToggleSidebar
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }
            }

            if let validationHint {
                Text(validationHint)
                    .font(.caption2)
                    .foregroundStyle(.orange)
            }
        }
        .onDisappear {
            stopRecording()
        }
    }

    private var buttonTitle: String {
        if isRecording {
            return "Press shortcut…"
        }
        return shortcut?.displayString ?? "Not Set"
    }

    private func startRecording() {
        stopRecording()
        validationHint = nil
        isRecording = true
        onRecordingChanged(true)

        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            // Ignore bare modifier key presses.
            if HotKeyShortcut.isModifierKeyCode(event.keyCode) {
                return nil
            }

            let modifiers = HotKeyModifiers(
                nsEventModifierFlags: event.modifierFlags.intersection([.command, .option, .control, .shift])
            )

            // Plain Escape cancels recording.
            if event.keyCode == 53 && modifiers.isEmpty {
                stopRecording()
                return nil
            }

            let candidate = HotKeyShortcut(keyCode: event.keyCode, modifiers: modifiers)
            if candidate.isValid {
                shortcut = candidate
                stopRecording()
            } else {
                NSSound.beep()
                validationHint = "Use ⌘, ⌥, or ⌃ with a key"
            }
            return nil
        }
    }

    private func stopRecording() {
        if let keyMonitor {
            NSEvent.removeMonitor(keyMonitor)
            self.keyMonitor = nil
        }
        if isRecording {
            isRecording = false
            validationHint = nil
            onRecordingChanged(false)
        }
    }
}
