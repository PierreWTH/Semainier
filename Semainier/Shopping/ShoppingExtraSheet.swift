import SwiftData
import SwiftUI

/// Ajout d'un article à la liste de courses, hors planning : un nom, une quantité facultative et un rayon.
struct ShoppingExtraSheet: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(Toast.self) private var toast
    @State private var name = ""
    @State private var quantity = ""
    @State private var aisle: Aisle = .other
    /// Rayon choisi à la main : on ne le remplace plus par celui d'un ingrédient du même nom.
    @State private var aisleChosen = false
    @FocusState private var nameFocused: Bool

    private var trimmedName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        NavigationStack {
            Form {
                Group {
                    Section("Article") {
                        TextField("Ex. Papier toilette", text: $name)
                            .focused($nameFocused)
                            .submitLabel(.done)
                            .onSubmit(add)
                        TextField("Quantité (facultatif), ex. 2 paquets", text: $quantity)
                    }
                    Section {
                        Picker("Rayon", selection: Binding(get: { aisle }, set: { aisle = $0; aisleChosen = true })) {
                            ForEach(Aisle.allCases) { Text($0.rawValue).tag($0) }
                        }
                    } footer: {
                        Text("Coché, l'article part avec « Tout décocher ».")
                    }
                }
                .listRowBackground(Color.surface)
            }
            .formSheet("Nouvel article", confirm: "Ajouter", enabled: !trimmedName.isEmpty, action: add)
        }
        .presentationDetents([.medium])
        .presentationBackground(Color.appBackground)
        .onChange(of: trimmedName) { _, n in
            guard !aisleChosen else { return }
            aisle = knownAisle(n) ?? .other
        }
        .onAppear { nameFocused = true }
    }

    /// Rayon d'un ingrédient qui porte ce nom, s'il existe.
    private func knownAisle(_ n: String) -> Aisle? {
        guard !n.isEmpty else { return nil }
        return context.fetchOrLog(FetchDescriptor<Ingredient>())
            .first { $0.name.compare(n, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame }?.aisle
    }

    private func add() {
        guard !trimmedName.isEmpty else { return }
        let q = quantity.trimmingCharacters(in: .whitespacesAndNewlines)
        context.insert(ShoppingExtra(name: trimmedName, quantity: q, aisle: aisle))
        toast.show("Article ajouté")
        dismiss()
    }
}
