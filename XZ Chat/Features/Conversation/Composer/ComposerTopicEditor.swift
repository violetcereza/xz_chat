import SwiftUI

struct ComposerTopicEditor: View {
    @State private var editedTopic: String
    @FocusState private var isFocused: Bool
    @Environment(\.dismiss) private var dismiss

    let onSave: (String) -> Void

    init(topic: String, onSave: @escaping (String) -> Void) {
        _editedTopic = State(initialValue: topic)
        self.onSave = onSave
    }

    var body: some View {
        NavigationStack {
            TextField("general chat", text: $editedTopic)
                .textFieldStyle(.roundedBorder)
                .focused($isFocused)
                .submitLabel(.done)
                .onSubmit(save)
                .accessibilityLabel("Topic")
                .padding()
                .frame(maxHeight: .infinity, alignment: .top)
                .navigationTitle("Topic")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel") { dismiss() }
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Done", action: save)
                    }
                }
        }
        .onAppear { isFocused = true }
    }

    private func save() {
        onSave(editedTopic)
        dismiss()
    }
}
