import SwiftUI

/// Saisie d'un repas libre : un nom, les kcal estimées (raccourcis 500 · 800 · 1 000 · 1 500),
/// et les macros en option.
struct FreeMealSheet: View {
    /// Repas à modifier ; nil pour en ajouter un.
    var initial: FreeMeal? = nil
    /// Nom proposé à l'ouverture (ex. le texte cherché dans « Ajouter »).
    var suggestedName = ""
    var onDone: (FreeMeal) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var kcalText = ""
    @State private var p = ""
    @State private var c = ""
    @State private var f = ""
    @State private var showsMacros = false
    @FocusState private var kcalFocused: Bool

    private static let shortcuts: [Double] = [500, 800, 1000, 1500]

    private var kcal: Double? { Fmt.parse(kcalText).flatMap { $0 > 0 ? $0 : nil } }

    private var meal: FreeMeal? {
        guard let kcal else { return nil }
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return FreeMeal(name: trimmed.isEmpty ? FreeMeal.defaultName : trimmed, kcal: kcal,
                        p: Fmt.parse(p) ?? 0, c: Fmt.parse(c) ?? 0, f: Fmt.parse(f) ?? 0)
    }

    var body: some View {
        NavigationStack {
            Form {
                Group {
                    Section("Nom") {
                        TextField(FreeMeal.defaultName, text: $name)
                            .submitLabel(.next)
                            .onSubmit { kcalFocused = true }
                    }

                    Section {
                        LargeNumberField(text: $kcalText, unit: "kcal", keyboard: .numberPad, focused: $kcalFocused,
                                         prefix: Text("≈").fontWeight(.semibold).foregroundStyle(Color.freeMeal))

                        ShortcutChips(values: Self.shortcuts, selected: kcal, title: { Fmt.n0($0) },
                                      accessibilityLabel: { "\(Fmt.n0($0)) kilocalories" },
                                      pick: { kcalText = Fmt.input($0) })
                            .sensoryFeedback(.selection, trigger: kcal)
                    } header: {
                        Text("Calories estimées")
                    } footer: {
                        Text("Une estimation suffit : elle compte dans le total du jour, pas dans la liste de courses.")
                    }

                    Section {
                        DisclosureGroup("Préciser les macros", isExpanded: $showsMacros.animation(.snappy)) {
                            NumberField(label: "Glucides (g)", text: $c, color: Color.carbsText)
                            NumberField(label: "Protéines (g)", text: $p, color: Color.proteinText)
                            NumberField(label: "Lipides (g)", text: $f, color: Color.fatText)
                        }
                    } footer: {
                        if showsMacros, let hint = macrosHint { Text(hint) }
                    }
                }
                .listRowBackground(Color.surface)
            }
            .screenBackground()
            .navigationTitle(FreeMeal.defaultName)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Annuler", role: .cancel) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(initial == nil ? "Ajouter" : "Enregistrer", role: .confirm) {
                        if let meal { onDone(meal) }
                        dismiss()
                    }
                    .disabled(meal == nil)
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationBackground(Color.appBackground)
        .onAppear {
            if let initial {
                name = initial.name == FreeMeal.defaultName ? "" : initial.name
                kcalText = Fmt.input(initial.kcal)
                if initial.hasMacros {
                    p = Fmt.input(initial.p); c = Fmt.input(initial.c); f = Fmt.input(initial.f)
                    showsMacros = true
                }
            } else {
                name = suggestedName
            }
            kcalFocused = true
        }
    }

    /// « Ces macros font ≈ 1 050 kcal. » quand elles s'écartent nettement de l'estimation.
    private var macrosHint: String? {
        let fromMacros = Macros(p: Fmt.parse(p) ?? 0, c: Fmt.parse(c) ?? 0, f: Fmt.parse(f) ?? 0).kcalFromMacros
        guard fromMacros > 0 else { return "Facultatif. Sans macros, seules les kcal comptent." }
        guard let kcal, abs(fromMacros - kcal) / kcal > 0.15 else { return nil }
        return "Ces macros font ≈ \(Fmt.kcal(fromMacros))."
    }
}

/// Signes communs du repas libre dans les vues Jour et Semaine.
enum FreeMealStyle {
    static let icon = "takeoutbag.and.cup.and.straw"

    /// « ≈ 1 200 kcal »
    static func kcal(_ m: FreeMeal) -> String { "≈ " + Fmt.kcal(m.kcal) }
}
