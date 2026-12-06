import Foundation
import SwiftData

/// Opérations sur le planning et les données, partagées entre les écrans.
enum PlanActions {
    /// Duplique un plat (portion et quantités modifiées comprises) à la fin d'une case.
    static func duplicate(_ entry: PlanEntry, date: DayKey, slot: Meal, in context: ModelContext) {
        guard let copy = entry.copy(to: date, meal: slot, order: nextOrder(date: date, slot: slot, in: context)) else { return }
        context.insert(copy)
    }

    /// Déplace un plat vers un autre jour et/ou repas ; il passe à la fin de la case d'arrivée.
    static func move(_ entry: PlanEntry, date: DayKey, slot: Meal, in context: ModelContext) {
        guard entry.date != date || entry.meal != slot else { return }
        entry.order = nextOrder(date: date, slot: slot, in: context)
        entry.date = date
        entry.meal = slot
    }

    /// `x` : portion, ou nombre de pièces pour une recette qui se compte à la pièce.
    static func add(_ recipe: Recipe, x: Double = 1, date: DayKey, slot: Meal, in context: ModelContext) {
        context.insert(PlanEntry(date: date, slot: slot.rawValue, recipe: recipe, x: x, order: nextOrder(date: date, slot: slot, in: context)))
    }

    static func add(_ ingredient: Ingredient, qty: Double, date: DayKey, slot: Meal, in context: ModelContext) {
        context.insert(PlanEntry(date: date, slot: slot.rawValue, ingredient: ingredient, qty: qty,
                                 order: nextOrder(date: date, slot: slot, in: context)))
    }

    static func add(_ free: FreeMeal, date: DayKey, slot: Meal, in context: ModelContext) {
        context.insert(PlanEntry(date: date, slot: slot.rawValue, free: free, order: nextOrder(date: date, slot: slot, in: context)))
    }

    /// Ingrédients seuls enregistrés comme recette : ils laissent place à un seul plat de cette recette,
    /// au rang du premier d'entre eux.
    static func replace(_ entries: [PlanEntry], with recipe: Recipe, in context: ModelContext) {
        guard let first = entries.min(by: { $0.order < $1.order }) else { return }
        context.insert(PlanEntry(date: first.date, slot: first.slot, recipe: recipe, order: first.order))
        entries.forEach(context.delete)
    }

    private static func nextOrder(date: DayKey, slot: Meal, in context: ModelContext) -> Int {
        let slot = slot.rawValue
        let d = FetchDescriptor<PlanEntry>(predicate: #Predicate { $0.date == date && $0.slot == slot })
        return (context.fetchOrLog(d).map(\.order).max() ?? -1) + 1
    }

    /// Passage de la « semaine type » au planning daté : chaque plat est placé à la prochaine
    /// occurrence de son jour (aujourd'hui compris), donc sur les 7 jours à venir.
    static func migrateLegacyDays(in context: ModelContext, today: DayKey = Days.today) {
        let d = FetchDescriptor<PlanEntry>(predicate: #Predicate { $0.date == 0 })
        for e in context.fetchOrLog(d) {
            e.date = Days.next(weekday: e.day, from: today)
        }
    }

    /// Remplace le contenu des jours cibles par celui du jour source.
    static func copy(day source: DayKey, to targets: Set<DayKey>, in context: ModelContext) {
        let days = Array(targets) + [source]
        let entries = context.fetchOrLog(FetchDescriptor<PlanEntry>(predicate: #Predicate { days.contains($0.date) }))
        let model = entries.on(source)
        for d in targets where d != source {
            entries.filter { $0.date == d }.forEach(context.delete)
            for e in model {
                if let copy = e.copy(to: d) { context.insert(copy) }
            }
        }
    }

    /// Supprime un ingrédient : il disparaît aussi des recettes et de la liste de courses.
    static func delete(_ ing: Ingredient, settings: AppSettings, in context: ModelContext) {
        settings.checked.removeAll { $0 == ing.uid }
        context.delete(ing)
    }

    /// L'ingrédient passe de g/ml à la pièce, ou l'inverse : les quantités des recettes, du planning et
    /// des plats ajustés sont converties avec le poids d'une pièce (100 g d'un œuf de 50 g → 2 pièces).
    static func convertQuantities(of ing: Ingredient, from old: Unit, pieceWeight w: Double) {
        guard (old == .pc) != (ing.unit == .pc), w > 0 else { return }
        let factor = ing.unit == .pc ? 1 / w : w
        func convert(_ q: Double) -> Double { (q * factor * 100).rounded() / 100 }
        let items = ing.usages ?? []
        items.forEach { $0.qty = convert($0.qty) }
        (ing.planEntries ?? []).forEach { $0.qty = convert($0.qty) }
        var seen = Set<PersistentIdentifier>()
        for recipe in items.compactMap(\.recipe) where seen.insert(recipe.persistentModelID).inserted {
            for e in recipe.entries ?? [] {
                if let q = e.overrides[ing.uid] { e.overrides[ing.uid] = convert(q) }
            }
        }
    }

    /// Copie la journée type sur `days` (les jours passés sont ignorés). N'efface rien, et ne rajoute pas un plat
    /// déjà présent dans le même repas (même recette, même ingrédient seul ou repas libre du même nom) : appliquer
    /// deux fois ne double rien. Renvoie le nombre de plats ajoutés.
    @discardableResult
    static func applyTemplate(to days: [DayKey], in context: ModelContext, today: DayKey = Days.today) -> Int {
        let template = Days.template
        let model = context.fetchOrLog(FetchDescriptor<PlanEntry>(predicate: #Predicate { $0.date == template }))
            .filter(\.isValid).sorted { ($0.slot, $0.order) < ($1.slot, $1.order) }
        let targets = days.filter { $0 >= today }
        guard !model.isEmpty, !targets.isEmpty else { return 0 }
        var added = 0
        for d in targets {
            var present = context.fetchOrLog(FetchDescriptor<PlanEntry>(predicate: #Predicate { $0.date == d }))
            for t in model where !present.contains(where: { $0.slot == t.slot && $0.isSameDish(as: t) }) {
                let order = (present.filter { $0.slot == t.slot }.map(\.order).max() ?? -1) + 1
                guard let copy = t.copy(to: d, order: order) else { continue }
                context.insert(copy)
                present.append(copy)
                added += 1
            }
        }
        return added
    }

    /// Efface les articles ajoutés à la main déjà cochés (les courses sont faites).
    static func removeCheckedExtras(_ extras: [ShoppingExtra], settings: AppSettings, in context: ModelContext) {
        let checked = Set(settings.checked)
        let done = extras.filter { checked.contains($0.uid) }
        guard !done.isEmpty else { return }
        let uids = Set(done.map(\.uid))
        done.forEach(context.delete)
        settings.checked.removeAll { uids.contains($0) }
    }

    static func ingredient(barcode: String, in context: ModelContext) -> Ingredient? {
        let d = FetchDescriptor<Ingredient>(predicate: #Predicate { $0.barcode == barcode })
        return context.fetchOrLog(d).first
    }

    static func settings(in context: ModelContext) -> AppSettings {
        if let s = context.fetchOrLog(FetchDescriptor<AppSettings>()).first { return s }
        let s = AppSettings()
        context.insert(s)
        return s
    }
}
