import SwiftUI

/// Nombre de pièces d'un plat qui se compte à la pièce (« 2 burgers ») : −/+ et raccourcis 1 · 2 · 3.
/// Nombres entiers uniquement.
struct PieceCountSheet: View {
    var recipe: Recipe
    /// Nombre actuel (modification) ; nil pour un ajout.
    var initial: Int? = nil
    var confirmTitle: String? = nil
    var onDone: (Int) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var count = 1

    var body: some View {
        NavigationStack {
            Form {
                Group {
                    Section {
                        PieceStepper(count: $count)
                    } header: {
                        Text("Nombre de pièces")
                    } footer: {
                        let m = recipe.totals * Double(count)
                        MacroLine.summary(m, unit: " g")
                            .font(.subheadline).foregroundStyle(Color.textSecondary)
                    }
                }
                .listRowBackground(Color.surface)
            }
            .screenBackground()
            .navigationTitle(recipe.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Annuler", role: .cancel) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(confirmTitle ?? (initial == nil ? "Ajouter" : "Enregistrer"), role: .confirm) {
                        onDone(count)
                        dismiss()
                    }
                }
            }
        }
        .presentationDetents([.height(330)])
        .presentationBackground(Color.appBackground)
        .onAppear { count = max(1, initial ?? 1) }
    }
}

/// « − 2 pièces + » puis raccourcis 1 · 2 · 3 : nombre entier de pièces (plat ou ingrédient à la pièce).
struct PieceStepper: View {
    @Binding var count: Int
    @ScaledMetric(relativeTo: .title2) private var stepSize: CGFloat = 44

    private static let shortcuts = [1, 2, 3]

    var body: some View {
        VStack(spacing: 12) {
            HStack(spacing: 12) {
                step("Une pièce de moins", "minus", -1).disabled(count <= 1)
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text("\(count)")
                        .appFont(.inputValue)
                        .contentTransition(.numericText(value: Double(count)))
                    Text(count > 1 ? "pièces" : "pièce")
                        .appFont(.inputUnit).foregroundStyle(Color.textSecondary)
                }
                .frame(maxWidth: .infinity)
                .accessibilityElement(children: .combine)
                step("Une pièce de plus", "plus", 1).disabled(count >= 99)
            }
            .padding(.vertical, 4)

            ShortcutChips(values: Self.shortcuts, selected: count, title: { "\($0)" },
                          accessibilityLabel: { Fmt.pieces(Double($0)) },
                          pick: { n in withAnimation(.snappy) { count = n } })
        }
        .sensoryFeedback(.selection, trigger: count)
    }

    /// Le cercle fait partie du bouton : toute sa surface est tactile, pas seulement le signe « − ».
    private func step(_ label: String, _ icon: String, _ delta: Int) -> some View {
        Button { withAnimation(.snappy) { count += delta } } label: {
            Image(systemName: icon)
                .font(.title3.weight(.semibold))
                .frame(width: stepSize, height: stepSize)
                .background(Color.accentSoft, in: .circle)
                .contentShape(.circle)
        }
        .foregroundStyle(Color.accentColor)
        .buttonStyle(.plain)
        .buttonRepeatBehavior(.enabled)
        .accessibilityLabel(label)
    }
}
