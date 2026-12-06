import Foundation
import SwiftData

/// Liste de courses : quantité totale de chaque ingrédient sur les jours choisis, portions ajustées et quantités
/// modifiées d'un plat comprises, puis les articles ajoutés à la main. Les repas libres n'y figurent pas.
struct ShoppingList {
    struct Line: Identifiable {
        /// uid de l'ingrédient, ou de l'article ajouté à la main : sert aussi de clé de coche.
        var uid: String
        var name: String
        var aisle: Aisle
        /// « 250 g », « 1,2 kg », « 3 pièces », ou la quantité libre d'un article ajouté (vide si non précisée).
        var text: String
        /// Quantité calculée d'un ingrédient (0 pour un article ajouté).
        var qty: Double = 0
        /// Article ajouté à la main (nil pour un ingrédient du planning).
        var extra: ShoppingExtra?
        var id: String { uid }

        init(ingredient g: Ingredient, qty: Double) {
            uid = g.uid
            name = g.name
            aisle = g.aisle
            text = Fmt.shop(qty, unit: g.unit)
            self.qty = qty
        }

        init(extra: ShoppingExtra) {
            uid = extra.uid
            name = extra.name
            aisle = extra.aisle
            text = extra.quantity
            self.extra = extra
        }
    }

    /// Une ligne par ingrédient, puis une par article ajouté, sans ordre particulier.
    let lines: [Line]

    init(entries: [PlanEntry], days: Set<DayKey>, extras: [ShoppingExtra] = []) {
        var byID: [PersistentIdentifier: Ingredient] = [:]
        var raw: [(key: PersistentIdentifier, qty: Double)] = []
        for e in entries where days.contains(e.date) {
            for (g, q) in e.shoppingLines {
                byID[g.persistentModelID] = g
                raw.append((g.persistentModelID, q))
            }
        }
        lines = Nutrition.aggregate(raw).compactMap { id, q in
            guard q > 0, let g = byID[id] else { return nil }
            return Line(ingredient: g, qty: q)
        } + extras.map(Line.init(extra:))
    }

    var isEmpty: Bool { lines.isEmpty }

    /// Rayons non vides, dans l'ordre du magasin. Dans chacun : ce qui reste à acheter d'abord, puis par nom.
    /// `checkedKeys` : uid des lignes déjà dans le panier.
    func byAisle(checkedKeys: Set<String>) -> [(aisle: Aisle, lines: [Line])] {
        Aisle.allCases.compactMap { aisle in
            let items = lines.filter { $0.aisle == aisle }.sorted {
                let a = checkedKeys.contains($0.uid), b = checkedKeys.contains($1.uid)
                if a != b { return !a }
                return $0.name.localizedStandardCompare($1.name) == .orderedAscending
            }
            return items.isEmpty ? nil : (aisle, items)
        }
    }

    /// Texte à copier ou partager : ce qui reste à acheter, par rayon.
    /// « Liste de courses (7 prochains jours) », puis « Épicerie », « - Riz : 500 g »…
    func text(checkedKeys: Set<String>, days: String) -> String {
        var out = "Liste de courses (\(days))\n"
        for (aisle, items) in byAisle(checkedKeys: checkedKeys) {
            let todo = items.filter { !checkedKeys.contains($0.uid) }
            guard !todo.isEmpty else { continue }
            out += "\n\(aisle.rawValue)\n" + todo.map { $0.text.isEmpty ? "- \($0.name)" : "- \($0.name) : \($0.text)" }
                .joined(separator: "\n") + "\n"
        }
        return out.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// « 7 prochains jours », ou « Lun 26, Mar 27 » (décalages depuis aujourd'hui).
    static func daysText(_ shopDays: [Int], today: DayKey = Days.today) -> String {
        shopDays.count == 7 ? "7 prochains jours"
            : shopDays.sorted().map { Days.shortLabel(Days.adding($0, to: today)) }.joined(separator: ", ")
    }
}
