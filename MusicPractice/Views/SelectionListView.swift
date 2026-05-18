import SwiftUI

struct SelectionListView: View {
    @Binding var selections: [Selection]
    @Binding var activeSelectionId: UUID?
    @Binding var isRenaming: Bool
    let sampleRate: Double
    let onActivate: (Selection?) -> Void
    let onDelete: (Selection) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SectionHeader(title: "Selections")

            if selections.isEmpty {
                EmptySelectionsPlaceholder()
            } else {
                List {
                    ForEach($selections) { $selection in
                        SelectionRow(
                            selection: $selection,
                            sampleRate: sampleRate,
                            isActive: selection.id == activeSelectionId,
                            isRenaming: $isRenaming,
                            onActivate: {
                                let newId = activeSelectionId == selection.id ? nil : selection.id
                                activeSelectionId = newId
                                onActivate(newId == nil ? nil : selection)
                            },
                            onDelete: { onDelete(selection) }
                        )
                    }
                }
                .listStyle(.sidebar)
            }
        }
    }
}

struct SectionHeader: View {
    let title: String

    var body: some View {
        Text(title)
            .font(.headline)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
    }
}

struct EmptySelectionsPlaceholder: View {
    var body: some View {
        VStack(spacing: 8) {
            Text("No selections")
                .foregroundStyle(.secondary)
            Text("Drag on the waveform to create one")
                .font(.caption)
                .foregroundStyle(.tertiary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding()
    }
}

struct SelectionRow: View {
    @Binding var selection: Selection
    let sampleRate: Double
    let isActive: Bool
    @Binding var isRenaming: Bool
    let onActivate: () -> Void
    let onDelete: () -> Void

    @State private var isEditing = false
    @FocusState private var isTextFieldFocused: Bool

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                if isEditing {
                    TextField("Name", text: $selection.name)
                        .textFieldStyle(.roundedBorder)
                        .focused($isTextFieldFocused)
                        .onSubmit { isEditing = false }
                        .onChange(of: isTextFieldFocused) { _, focused in
                            if !focused { isEditing = false }
                        }
                        .onAppear { isTextFieldFocused = true }
                } else {
                    Text(selection.name)
                        .font(.body)
                        .fontWeight(isActive ? .semibold : .regular)
                        .onTapGesture(count: 2) { isEditing = true }
                }

                HStack(spacing: 4) {
                    Text(TimeFormatter.format(selection.startTime(sampleRate: sampleRate)))
                    Text("→")
                    Text(TimeFormatter.format(selection.endTime(sampleRate: sampleRate)))
                    Text("(\(TimeFormatter.format(selection.duration(sampleRate: sampleRate))))")
                        .foregroundStyle(.tertiary)
                }
                .font(.caption)
                .monospacedDigit()
                .foregroundStyle(.secondary)
            }

            Spacer()

            Image(systemName: isActive ? "repeat.circle.fill" : "repeat.circle")
                .foregroundStyle(isActive ? .blue : .secondary)

            Button(action: onDelete) {
                Image(systemName: "trash")
                    .foregroundStyle(.red.opacity(0.7))
            }
            .buttonStyle(.plain)
        }
        .padding(.vertical, 4)
        .contentShape(Rectangle())
        .onTapGesture { onActivate() }
        .listRowBackground(
            isActive
                ? RoundedRectangle(cornerRadius: 6)
                    .fill(Color.accentColor.opacity(0.15))
                    .overlay(alignment: .leading) {
                        RoundedRectangle(cornerRadius: 2)
                            .fill(Color.accentColor)
                            .frame(width: 3)
                    }
                : nil
        )
        .cornerRadius(6)
        .onChange(of: isEditing) { _, editing in
            isRenaming = editing
        }
        .contextMenu {
            Button("Rename") { isEditing = true }
            Button("Delete", role: .destructive, action: onDelete)
        }
    }
}
