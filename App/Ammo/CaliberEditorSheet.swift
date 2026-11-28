import ArmoryKit
import SwiftData
import SwiftUI

struct CaliberEditorSheet: View {
    let caliberID: UUID?
    var onCreate: ((Caliber) -> Void)?
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \Caliber.name) private var calibers: [Caliber]
    @State private var name = ""
    @State private var targetText = ""
    @State private var colorIndex = 0
    @State private var loaded = false

    private var existing: Caliber? { calibers.first { $0.id == caliberID } }
    private var trimmed: String { name.trimmingCharacters(in: .whitespaces) }
    private var duplicate: Bool { calibers.contains { $0.id != caliberID && $0.name.caseInsensitiveCompare(trimmed) == .orderedSame } }
    private var target: Int? { targetText.isEmpty ? 0 : Int(targetText.filter(\.isNumber)) }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(caliberID == nil ? "New Caliber" : "Edit Caliber")
                .font(.title3.weight(.semibold))
                .padding([.horizontal, .top], 20)
            Form {
                TextField("Name", text: $name, prompt: Text("e.g. 9mm, .22 LR, 12 GA"))
                if duplicate {
                    Text("You already have a caliber with this name.").font(.caption).foregroundStyle(.red)
                }
                TextField("Stock target", text: $targetText, prompt: Text("Rounds you want on hand"))
                Text("You'll be warned when stock drops below this. Leave empty for no target.")
                    .font(.caption).foregroundStyle(.secondary)
                Picker("Color", selection: $colorIndex) {
                    ForEach(CaliberPalette.colors.indices, id: \.self) { i in
                        Label { Text(CaliberPalette.names[i]) } icon: {
                            Image(systemName: "circle.fill").foregroundStyle(CaliberPalette.color(i))
                        }
                        .tag(i)
                    }
                }
            }
            .formStyle(.grouped)
            HStack {
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }.keyboardShortcut(.cancelAction)
                Button(caliberID == nil ? "Add Caliber" : "Save") { save() }
                    .keyboardShortcut(.defaultAction)
                    .disabled(trimmed.isEmpty || duplicate || target == nil)
            }
            .padding(20)
        }
        .frame(width: 420)
        .onAppear(perform: load)
    }

    private func load() {
        guard !loaded else { return }
        loaded = true
        if let c = existing {
            name = c.name
            targetText = c.targetRounds > 0 ? "\(c.targetRounds)" : ""
            colorIndex = c.colorIndex
        } else {
            colorIndex = calibers.count % CaliberPalette.colors.count
        }
    }

    private func save() {
        let c = existing ?? Caliber()
        c.name = trimmed
        c.targetRounds = target ?? 0
        c.colorIndex = colorIndex
        if existing == nil { context.insert(c) }
        context.saveOrAlert()
        if existing == nil { onCreate?(c) }
        dismiss()
    }
}
