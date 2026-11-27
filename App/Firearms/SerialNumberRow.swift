import AppKit
import SwiftUI

/// Serial number hidden until revealed (never remembered between views).
struct SerialNumberRow: View {
    let serial: String
    @State private var revealed = false

    private var masked: String {
        guard serial.count > 4 else { return String(repeating: "•", count: max(serial.count, 4)) }
        return "•••• " + serial.suffix(4)
    }

    var body: some View {
        LabeledContent("Serial number") {
            if serial.isEmpty {
                Text("Not recorded").foregroundStyle(.secondary)
            } else {
                HStack(spacing: 6) {
                    Text(revealed ? serial : masked)
                        .monospaced()
                        .textSelection(.enabled)
                        .accessibilityLabel(revealed ? serial : "Serial number hidden")
                    Button {
                        revealed.toggle()
                    } label: {
                        Image(systemName: revealed ? "eye.slash" : "eye")
                    }
                    .buttonStyle(.borderless)
                    .help(revealed ? "Hide serial number" : "Show serial number")
                    .accessibilityLabel(revealed ? "Hide serial number" : "Show serial number")
                    Button {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(serial, forType: .string)
                    } label: {
                        Image(systemName: "doc.on.doc")
                    }
                    .buttonStyle(.borderless)
                    .help("Copy serial number")
                    .accessibilityLabel("Copy serial number")
                }
            }
        }
    }
}
