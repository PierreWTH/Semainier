import SwiftData
import SwiftUI

/// Les quatre repas d'une journée (vue Jour, journée type) : en-tête de chaque repas, ses plats à déplier ou modifier,
/// et la ligne « + Ajouter ».
struct DayMeals: View {
    /// Plats de la journée, tous repas confondus.
    var entries: [PlanEntry]
    var add: (Meal) -> Void

    @Environment(\.modelContext) private var context
    @State private var expanded: Set<PersistentIdentifier> = []
    @State private var dishEdit: DishEdit?
    @State private var savingLone: LoneToRecipe?
    private let size = MealSizes()

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            ForEach(Meal.allCases) { s in
                slotSection(s, entries.filter { $0.meal == s })
            }
        }
        .dishEdit($dishEdit)
        .saveLoneAsRecipe($savingLone)
    }

    /// Un repas : en-tête sur deux lignes, puis une seule carte qui contient ses plats et la ligne « + Ajouter ».
    private func slotSection(_ s: Meal, _ list: [PlanEntry]) -> some View {
        let valid = list.filter(\.isValid)
        return VStack(alignment: .leading, spacing: 8) {
            slotHeader(s, valid)

            VStack(alignment: .leading, spacing: 0) {
                let lone = valid.filter { $0.ingredient != nil }
                ForEach(valid) { e in
                    entryRow(e, lone: lone)
                    Rectangle().fill(Color.cardHairline).frame(height: 1).padding(.leading, 14)
                }
                Button { add(s) } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "plus").font(.system(size: size.addIcon, weight: .semibold))
                        Text("Ajouter").font(.system(size: size.add, weight: .semibold))
                    }
                    .foregroundStyle(Color.accentColor)
                    .padding(.leading, 14)
                    .frame(maxWidth: .infinity, minHeight: size.addRow, alignment: .leading)
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Ajouter un plat")
            }
            .background(Color.surface, in: .rect(cornerRadius: 14))
            .clipShape(.rect(cornerRadius: 14))
        }
    }

    /// « PETIT-DÉJEUNER ……… 636 kcal », puis « G 86 · P 25 · L 20 g » et la barre de répartition.
    private func slotHeader(_ s: Meal, _ list: [PlanEntry]) -> some View {
        let m = list.map(\.totals).sum
        return VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline) {
                Text(s.name)
                    .font(.system(size: size.slotName, weight: .semibold))
                    .tracking(size.slotName * 0.06)
                    .textCase(.uppercase)
                    .foregroundStyle(Color.textSecondary)
                Spacer()
                if m.kcal > 0 {
                    HStack(alignment: .firstTextBaseline, spacing: 3) {
                        Text(Fmt.n0(m.kcal)).fontWeight(.semibold).foregroundStyle(Color.textPrimary)
                        Text("kcal").foregroundStyle(Color.textSecondary)
                    }
                    .font(.system(size: size.slotKcal))
                    .monospacedDigit()
                } else {
                    Text("—").font(.system(size: size.slotKcal)).foregroundStyle(Color.textTertiary)
                }
            }
            if !list.isEmpty {
                // Récap du repas : répartition des kcal entre G / P / L.
                HStack(spacing: 10) {
                    MacroLine(m: m, unit: " g")
                        .font(.system(size: size.slotMacros)).foregroundStyle(Color.textSecondary)
                        .lineLimit(1).fixedSize()
                    SplitBar(g: m.c, p: m.p, l: m.f, height: 3)
                }
            }
        }
        .padding(.horizontal, 4)
    }

    /// `lone` : les ingrédients seuls du repas, qu'un appui long sur l'un d'eux propose d'enregistrer comme recette.
    private func entryRow(_ e: PlanEntry, lone: [PlanEntry]) -> some View {
        let open = expanded.contains(e.persistentModelID)
        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 0) {
                Button { tap(e) } label: { entryLabel(e, open: open) }
                    .buttonStyle(.plain)
                    .accessibilityHint(e.isFree ? "Modifier le repas libre" : e.ingredient != nil ? "Modifier la quantité" : open ? "Masquer les ingrédients" : "Afficher les ingrédients")

                // Plat à la pièce : « 2 pièces » en pastille, toucher pour changer le nombre.
                if let r = e.recipe, r.byPiece {
                    Button { dishEdit = .pieces(e) } label: { QuantityChip(text: Fmt.pieces(e.x)) }
                        .buttonStyle(.plain)
                        .padding(.leading, 8)
                        .accessibilityLabel("\(Fmt.pieces(e.x)), modifier le nombre")
                }

                Button("Retirer \(e.title)", systemImage: "xmark") {
                    withAnimation(.snappy) { context.delete(e) }
                }
                .labelStyle(.iconOnly)
                .font(.system(size: size.cross, weight: .bold))
                .foregroundStyle(Color.textTertiary)
                .frame(width: 40, height: 40)
                .contentShape(.rect.inset(by: -2))
                .buttonStyle(.borderless)
            }
            .padding(EdgeInsets(top: 0, leading: 14, bottom: 0, trailing: 2))
            // Repas libre : ligne sur fond sable, pour le reconnaître dans la carte du repas.
            // Rectangle explicite : un simple fond reprendrait les coins arrondis de la carte.
            // Toujours présent, pour que l'aperçu de l'appui long garde le fond de la ligne.
            .background { Rectangle().fill(e.isFree ? Color.freeMealBackground : Color.surface) }
            .contextMenu {
                if e.ingredient != nil && lone.count >= 2 {
                    Button(LoneToRecipe.title(lone.count), systemImage: LoneToRecipe.icon) {
                        savingLone = LoneToRecipe(entries: lone)
                    }
                }
            }

            if open, let r = e.recipe {
                recipeItems(e, r)
                    // Fondu seul : la carte s'agrandit ou se réduit, la liste ne glisse plus par-dessus le titre.
                    .transition(.opacity)
            }
        }
    }

    /// Repas libre ou ingrédient seul : leur saisie. Plat : se déplie.
    private func tap(_ e: PlanEntry) {
        if e.isFree {
            dishEdit = .freeMeal(e)
        } else if e.ingredient != nil {
            dishEdit = .quantity(e)
        } else {
            withAnimation(.snappy) { expanded.toggle(e.persistentModelID) }
        }
    }

    /// Nom du plat (avec « ×1,5 » et le chevron d'un plat), puis sa ligne de détail.
    private func entryLabel(_ e: PlanEntry, open: Bool) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                if e.isFree {
                    Image(systemName: FreeMealStyle.icon)
                        .font(.system(size: size.dishMeta, weight: .semibold))
                        .foregroundStyle(Color.freeMeal)
                        .accessibilityHidden(true)
                }
                Text(e.title).lineLimit(1).truncationMode(.tail)
                // À la pièce : le nombre est dans la pastille à droite, pas en « ×2 ».
                if let r = e.recipe, !r.byPiece, e.x != 1 {
                    Text(Fmt.x(e.x)).foregroundStyle(Color.accentColor).fixedSize()
                }
                // Plat (recette) : chevron pour montrer qu'il se déplie. Ingrédient seul : rien.
                if e.recipe != nil {
                    Image(systemName: "chevron.down")
                        .font(.system(size: size.chevron, weight: .bold))
                        .foregroundStyle(Color.textTertiary)
                        .rotationEffect(.degrees(open ? 180 : 0))
                        .accessibilityHidden(true)
                }
            }
            .font(.system(size: size.dishName, weight: .semibold))
            entryDetail(e)
                .font(.system(size: size.dishMeta)).foregroundStyle(Color.textSecondary)
                .lineLimit(1)
        }
        .monospacedDigit()
        .frame(maxWidth: .infinity, minHeight: 36, alignment: .leading)
        .padding(.vertical, 8)
        .contentShape(.rect)
    }

    /// « ≈ 1 200 kcal · estimé » (repas libre), « 150 g · 540 kcal · G… » (ingrédient seul), « 540 kcal · G… » (plat).
    private func entryDetail(_ e: PlanEntry) -> Text {
        let t = e.totals
        if let m = e.free {
            // Les macros remplacent « estimé » quand elles sont précisées.
            return Text("\(Text(FreeMealStyle.kcal(m)).foregroundStyle(Color.freeMeal)) · \(m.hasMacros ? MacroLine.text(t) : Text("estimé"))")
        } else if let g = e.ingredient {
            return Text("\(Fmt.cook(e.qty * e.x, unit: g.unit)) · \(MacroLine.summary(t))")
        }
        return MacroLine.summary(t)
    }

    /// Ingrédients d'un plat déplié, sur fond plus clair.
    private func recipeItems(_ e: PlanEntry, _ r: Recipe) -> some View {
        let items = r.sortedItems.filter { $0.ingredient != nil }
        return VStack(spacing: 0) {
            ForEach(items) { it in
                if let g = it.ingredient {
                    itemRow(e, it, g)
                    if it.persistentModelID != items.last?.persistentModelID {
                        Rectangle().fill(Color.cardHairline).frame(height: 1).padding(.leading, 26)
                    }
                }
            }
        }
        .padding(.vertical, 2)
        .background { Rectangle().fill(Color.expandedBackground) }
        .overlay(alignment: .top) { Color.cardHairline.frame(height: 1) }
    }

    /// Un ingrédient du plat déplié. Toute la ligne ouvre la saisie ; la quantité en pastille montre que c'est modifiable.
    private func itemRow(_ e: PlanEntry, _ it: RecipeItem, _ g: Ingredient) -> some View {
        let q = e.qty(for: it) * e.x
        return Button { dishEdit = .line(e, it) } label: {
            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(g.name).font(.system(size: size.ingName))
                    MacroLine.summary(g.macros(qty: q))
                        .font(.system(size: size.ingMeta)).foregroundStyle(Color.textSecondary)
                        .monospacedDigit()
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Spacer(minLength: 8)
                QuantityChip(text: Fmt.cook(q, unit: g.unit), modified: e.isOverridden(it))
            }
            .frame(minHeight: 32)
            .padding(EdgeInsets(top: 6, leading: 26, bottom: 6, trailing: 10))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityHint("Modifier la quantité pour ce plat")
    }
}
