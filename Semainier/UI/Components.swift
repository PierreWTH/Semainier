import SwiftUI

/// « G 50 · P 32 · L 10 » : la lettre porte la couleur de la macro, le chiffre reste en couleur texte.
struct MacroLine: View {
    var m: Macros
    var unit = ""

    var body: some View { Self.text(m, unit: unit) }

    static func text(_ m: Macros, unit: String = "") -> Text {
        Text("\(letter(.carbs)) \(Fmt.n0(m.c)) · \(letter(.protein)) \(Fmt.n0(m.p)) · \(letter(.fat)) \(Fmt.n0(m.f))\(unit)")
            .monospacedDigit()
    }

    /// « 165 kcal · G 0 · P 41 · L 3 g »
    static func summary(_ m: Macros, unit: String = "") -> Text {
        Text("\(Fmt.kcal(m.kcal)) · \(text(m, unit: unit))")
    }

    static func letter(_ macro: Macro) -> Text {
        Text(macro.letter).bold().foregroundStyle(macro.textColor)
    }
}

/// « 165 kcal · G 0 · P 41 · L 3 g » en petit, sous un ingrédient.
struct IngredientMacros: View {
    var m: Macros

    var body: some View {
        MacroLine.summary(m, unit: " g")
            .font(.footnote).foregroundStyle(Color.textSecondary)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Pastille de quantité d'un ingrédient de plat déplié. Toute la ligne est touchable (au moins 44 pt de haut).
/// Un point signale une quantité modifiée pour ce plat.
struct QuantityChip: View {
    var text: String
    var modified = false
    @ScaledMetric(relativeTo: .footnote) private var size: CGFloat = 13.5

    var body: some View {
        HStack(spacing: 5) {
            if modified {
                Circle().fill(Color.accentColor).frame(width: 5, height: 5)
                    .accessibilityLabel("Modifiée")
            }
            quantity
        }
        .font(.system(size: size, weight: .semibold, design: .rounded))
        .monospacedDigit()
        .foregroundStyle(Color.accentColor)
        .padding(.horizontal, 10)
        .frame(minWidth: 54, minHeight: 28)
        .background(Color.accentSoft, in: .rect(cornerRadius: 8))
    }

    /// Le nombre en Semibold, l'unité (« g », « pièces ») en Regular.
    private var quantity: Text {
        let q = QuantityParts(text)
        guard let unit = q.unit else { return Text(q.number) }
        return Text("\(Text(q.number)) \(Text(unit).fontWeight(.regular))")
    }
}

/// « 250 g » → nombre « 250 » et unité « g », pour les styler séparément.
struct QuantityParts {
    var number: String
    var unit: String?

    init(_ text: String) {
        if let i = text.firstIndex(of: " ") {
            number = String(text[..<i])
            unit = String(text[text.index(after: i)...])
        } else {
            number = text
        }
    }
}

/// Cercle de sélection : contour 1,5 pt `textTertiary`, ou accent plein avec une coche.
struct CheckCircle: View {
    var on: Bool
    var size: CGFloat = 24
    @ScaledMetric private var scale: CGFloat = 1

    var body: some View {
        ZStack {
            if on {
                Circle().fill(Color.accentColor)
                Image(systemName: "checkmark")
                    .font(.system(size: size * scale * 0.5, weight: .bold))
                    .foregroundStyle(Color.onAccent)
            } else {
                Circle().strokeBorder(Color.textTertiary, lineWidth: 1.5)
            }
        }
        .frame(width: size * scale, height: size * scale)
        .accessibilityHidden(true)
    }
}

/// Les trois macros de la carte total, une ligne par colonne : « G 259 / 310 g », puis la barre de 4 pt.
/// Aux tailles d'accessibilité, les colonnes passent en lignes.
struct MacroBars: View {
    var totals: Macros
    var targets: Macros
    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .footnote) private var letterSize: CGFloat = 13
    @ScaledMetric(relativeTo: .caption) private var unitSize: CGFloat = 12

    var body: some View {
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 12)) : AnyLayout(HStackLayout(alignment: .top, spacing: 14))
        layout {
            bar(.carbs, totals.c, targets.c)
            bar(.protein, totals.p, targets.p)
            bar(.fat, totals.f, targets.f)
        }
    }

    private func bar(_ macro: Macro, _ v: Double, _ t: Double) -> some View {
        let over = Threshold.exceeds(v, target: t)
        return VStack(alignment: .leading, spacing: 5) {
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(macro.letter).font(.system(size: letterSize, weight: .bold)).foregroundStyle(macro.textColor)
                Text(Fmt.n0(v)).appFont(.cardMacroValue)
                    .foregroundStyle(over ? Color.overTarget : v > 0 ? Color.textPrimary : Color.textTertiary)
                    .contentTransition(.numericText(value: v))
                Text("/ \(Fmt.n0(t)) g").font(.system(size: unitSize)).foregroundStyle(Color.textSecondary)
            }
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .monospacedDigit()
            TargetBar(value: v, target: t, color: macro.barColor, track: .totalCardTrack, height: 4)
                .animation(.snappy, value: v)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        // Le libellé visible n'est plus qu'une lettre : VoiceOver lit le nom complet.
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(macro.label) \(Fmt.n0(v)) sur \(Fmt.n0(t)) grammes")
        .accessibilityValue(over ? "objectif dépassé" : "")
    }
}

extension String {
    var capitalizedFirst: String { prefix(1).uppercased() + dropFirst() }
}

/// Petit message temporaire en bas de l'écran.
@Observable
final class Toast {
    var message: String?
    private var task: Task<Void, Never>?

    func show(_ text: String) {
        message = text
        task?.cancel()
        task = Task {
            try? await Task.sleep(for: .seconds(2.2))
            if !Task.isCancelled { message = nil }
        }
    }
}

struct ToastOverlay: ViewModifier {
    @Environment(Toast.self) private var toast

    func body(content: Content) -> some View {
        content.overlay(alignment: .bottom) {
            if let m = toast.message {
                Text(m)
                    .font(.subheadline.weight(.semibold))
                    .padding(.horizontal, 18).padding(.vertical, 11)
                    .glassEffect(.regular, in: .capsule)
                    .padding(.bottom, 90)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.snappy, value: toast.message)
    }
}

/// Message d'erreur d'un formulaire d'édition (nom manquant…).
struct FormError: View {
    var text: String

    var body: some View {
        Text(text).foregroundStyle(Color.overTarget).font(.subheadline.weight(.semibold))
    }
}

/// Lance `action` une fois la sheet présentée (ou refermée) : un focus donné pendant l'animation n'ouvre pas le clavier.
func afterPresentation(_ delay: Duration = .milliseconds(500), _ action: @escaping () -> Void) {
    Task {
        try? await Task.sleep(for: delay)
        action()
    }
}

/// Grand nombre à saisir suivi de son unité (« 150 g », « ≈ 800 kcal »), entouré d'accent quand il a le focus.
/// Ligne de formulaire à part entière : le contour reste concentrique à la case, 6 pt sur les quatre côtés.
struct LargeNumberField: View {
    @Binding var text: String
    var unit: String
    var keyboard: UIKeyboardType = .decimalPad
    var focused: FocusState<Bool>.Binding
    /// Signe avant le nombre (« ≈ » d'un repas libre).
    var prefix: Text? = nil

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            if let prefix { prefix.appFont(.inputUnit) }
            TextField("0", text: $text)
                .keyboardType(keyboard)
                .focused(focused)
                .appFont(.inputValue)
            Text(unit).appFont(.inputUnit).foregroundStyle(Color.textSecondary)
        }
        .padding(.horizontal, 10).padding(.vertical, 4)
        .overlay(ConcentricRectangle()
            .stroke(focused.wrappedValue ? Color.accentColor : .clear, lineWidth: 2)
            .padding(1))
        .listRowInsets(EdgeInsets(top: 6, leading: 6, bottom: 6, trailing: 6))
    }
}

/// Rangée de raccourcis (1 · 2 · 3 pièces, 500 · 800 kcal…) ; celui qui vaut la valeur actuelle est plein.
struct ShortcutChips<Value: Hashable>: View {
    var values: [Value]
    var selected: Value?
    var title: (Value) -> String
    var accessibilityLabel: (Value) -> String
    var pick: (Value) -> Void

    var body: some View {
        HStack(spacing: 8) {
            ForEach(values, id: \.self) { v in
                let on = selected == v
                Button { pick(v) } label: {
                    Text(title(v))
                        .font(.system(.subheadline, design: .rounded).weight(.semibold))
                        .monospacedDigit()
                        .lineLimit(1).minimumScaleFactor(0.8)
                        .frame(maxWidth: .infinity, minHeight: 36)
                        .foregroundStyle(on ? Color.onAccent : Color.accentColor)
                        .background(on ? Color.accentColor : Color.accentSoft, in: .rect(cornerRadius: Radius.chip))
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(accessibilityLabel(v))
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
    }
}

/// Habillage d'une feuille de saisie : fond de l'appli, titre en ligne, « Annuler » à gauche et le bouton qui valide
/// à droite. `action` ferme elle-même la feuille (un éditeur la garde ouverte tant qu'un champ manque).
private struct FormSheetChrome: ViewModifier {
    var title: String
    var confirmTitle: String
    var canConfirm: Bool
    var action: () -> Void
    @Environment(\.dismiss) private var dismiss

    func body(content: Content) -> some View {
        content
            .screenBackground()
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Annuler", role: .cancel) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(confirmTitle, role: .confirm, action: action).disabled(!canConfirm)
                }
            }
    }
}

extension View {
    /// Voir `FormSheetChrome`. À poser sur la racine de la `NavigationStack` de la feuille.
    func formSheet(_ title: String, confirm confirmTitle: String, enabled: Bool = true,
                   action: @escaping () -> Void) -> some View {
        modifier(FormSheetChrome(title: title, confirmTitle: confirmTitle, canConfirm: enabled, action: action))
    }
}

/// Feuille courte à hauteur fixe (`height`, prévue pour la taille de texte par défaut) qui s'agrandit
/// d'autant que son formulaire déborde : avec un texte agrandi, le bas ne passe plus sous le clavier.
/// À poser sur le `Form` de la feuille.
private struct FittedSheetHeight: ViewModifier {
    var height: CGFloat
    @State private var extra: CGFloat = 0

    func body(content: Content) -> some View {
        content
            // Sans la marge du bas : elle compte le clavier, que la feuille laisse déjà en dessous d'elle.
            .onScrollGeometryChange(for: CGFloat.self) { g in
                g.contentSize.height + g.contentInsets.top - g.containerSize.height
            } action: { _, overflow in
                if overflow > 1 { extra += overflow }
            }
            .presentationDetents([.height(height + extra)])
    }
}

extension View {
    func fittedSheetHeight(_ height: CGFloat) -> some View { modifier(FittedSheetHeight(height: height)) }
}
