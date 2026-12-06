import Foundation
import SwiftData
import SwiftUI
import UniformTypeIdentifiers

/// Sauvegarde JSON de toutes les données, au format du brief.
/// À l'import, accepte aussi le format de la maquette HTML (plan en { d0: [{ s, r, x }] }).
nonisolated struct Backup: Codable {
    struct Targets: Codable {
        var kcal, p, c, f: Double
        static let defaults = Targets(kcal: Macros.defaultTargets.kcal, p: Macros.defaultTargets.p,
                                      c: Macros.defaultTargets.c, f: Macros.defaultTargets.f)
    }
    struct Ing: Codable {
        var id: String
        var name: String
        var unit: String
        var kcal, p, c, f: Double
        var aisle: String
        var barcode: String?
        var pieceWeight: Double?
        // Clé « rayon » gardée : les sauvegardes existantes doivent rester lisibles.
        private enum CodingKeys: String, CodingKey {
            case id, name, unit, kcal, p, c, f, aisle = "rayon", barcode, pieceWeight
        }
    }
    struct Item: Codable { var ing: String; var qty: Double }
    struct Rec: Codable {
        var id: String
        var name: String
        var items: [Item]
        /// Se compte à la pièce (absent = à la portion).
        var byPiece: Bool?
        /// Se prépare à l'avance (absent = non).
        var batch: Bool?
        /// Ingrédients de la recette illisibles dans le fichier, ignorés (non sauvegardé).
        var unreadableItems = 0

        private enum CodingKeys: String, CodingKey { case id, name, items, byPiece, batch }

        init(id: String, name: String, items: [Item], byPiece: Bool? = nil, batch: Bool? = nil) {
            self.id = id
            self.name = name
            self.items = items
            self.byPiece = byPiece
            self.batch = batch
        }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            id = try c.decode(String.self, forKey: .id)
            name = try c.decode(String.self, forKey: .name)
            items = try Backup.lossy(c, .items, dropped: &unreadableItems) ?? []
            byPiece = try c.decodeIfPresent(Bool.self, forKey: .byPiece)
            batch = try c.decodeIfPresent(Bool.self, forKey: .batch)
        }
    }
    /// `recipe` pour une recette, ou `ing` + `qty` pour un ingrédient seul.
    struct Entry: Codable {
        var id: String
        /// Date du plat (« 2026-10-15 »), ou `Backup.templateDate` pour la journée type.
        var date: String?
        /// Anciennes sauvegardes (semaine type, 0 = lundi) : placées sur les 7 prochains jours.
        var day: Int?
        var slot: Int
        var recipe: String?
        var ing: String?
        var qty: Double?
        var x: Double
        /// Quantités modifiées pour ce plat (uid de l'ingrédient → quantité pour 1 portion).
        var overrides: [String: Double]?
        /// Repas libre : nom et valeurs estimées.
        var free: String?
        var kcal, p, c, f: Double?
    }

    /// Article ajouté à la main à la liste de courses.
    struct Extra: Codable {
        var id: String
        var name: String
        var quantity: String?
        var aisle: String
        private enum CodingKeys: String, CodingKey { case id, name, quantity, aisle = "rayon" }
    }

    /// Valeur de `Entry.date` des plats de la journée type.
    static let templateDate = "journee-type"

    var v = 1
    var targets: Targets
    var ingredients: [Ing]
    var recipes: [Rec]
    var plan: [Entry]
    var shopDays: [Int]
    var checked: [String: Bool]
    var extras: [Extra] = []
    /// Éléments illisibles du fichier, ignorés au décodage (non sauvegardé).
    var unreadable = Skipped()

    /// Éléments d'une sauvegarde laissés de côté à l'import.
    struct Skipped: Equatable {
        var ingredients = 0, recipes = 0, items = 0, plan = 0, extras = 0

        var isEmpty: Bool { ingredients + recipes + items + plan + extras == 0 }

        /// « 2 plats du planning et 1 ingrédient de recette n'ont pas pu être importés… », nil si rien n'a été ignoré.
        var message: String? {
            func count(_ n: Int, _ one: String, _ many: String) -> String? { n > 0 ? "\(n) \(n > 1 ? many : one)" : nil }
            let parts = [count(ingredients, "ingrédient", "ingrédients"), count(recipes, "recette", "recettes"),
                         count(items, "ingrédient de recette", "ingrédients de recettes"),
                         count(plan, "plat du planning", "plats du planning"),
                         count(extras, "article de courses", "articles de courses")].compactMap { $0 }
            guard let last = parts.last else { return nil }
            let list = parts.count > 1 ? parts.dropLast().joined(separator: ", ") + " et " + last : last
            let verb = ingredients + recipes + items + plan + extras > 1 ? "n'ont pas pu être importés" : "n'a pas pu être importé"
            return "\(list) \(verb) : illisible ou lié à un élément absent du fichier. Le reste de la sauvegarde est en place."
        }
    }

    /// Élément de liste décodé sans faire échouer toute la liste s'il est illisible.
    private struct Lossy<T: Decodable>: Decodable {
        let value: T?
        init(from decoder: Decoder) throws { value = try? T(from: decoder) }
    }

    /// Liste décodée élément par élément : les illisibles sont comptés dans `dropped` et ignorés.
    fileprivate static func lossy<T: Decodable, K: CodingKey>(_ c: KeyedDecodingContainer<K>, _ key: K,
                                                            dropped: inout Int) throws -> [T]? {
        guard let list = try c.decodeIfPresent([Lossy<T>].self, forKey: key) else { return nil }
        let values = list.compactMap(\.value)
        dropped += list.count - values.count
        return values
    }

    private struct MockEntry: Codable { var id: String?; var s: Int; var r: String; var x: Double }
    private enum CodingKeys: String, CodingKey { case v, targets, ingredients, recipes, plan, shopDays, checked, extras }

    init(targets: Targets, ingredients: [Ing], recipes: [Rec], plan: [Entry], shopDays: [Int], checked: [String: Bool],
         extras: [Extra] = []) {
        self.extras = extras
        self.targets = targets
        self.ingredients = ingredients
        self.recipes = recipes
        self.plan = plan
        self.shopDays = shopDays
        self.checked = checked
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        v = try c.decodeIfPresent(Int.self, forKey: .v) ?? 1
        targets = try c.decodeIfPresent(Targets.self, forKey: .targets) ?? .defaults
        ingredients = try Self.lossy(c, .ingredients, dropped: &unreadable.ingredients) ?? []
        recipes = try Self.lossy(c, .recipes, dropped: &unreadable.recipes) ?? []
        unreadable.items = recipes.reduce(0) { $0 + $1.unreadableItems }
        shopDays = try c.decodeIfPresent([Int].self, forKey: .shopDays) ?? Array(0..<7)
        checked = try c.decodeIfPresent([String: Bool].self, forKey: .checked) ?? [:]
        extras = try Self.lossy(c, .extras, dropped: &unreadable.extras) ?? []
        var badEntries = 0
        if let entries: [Entry] = try? Self.lossy(c, .plan, dropped: &badEntries) {
            plan = entries
            unreadable.plan = badEntries
        } else if let days = try? c.decode([String: [MockEntry]].self, forKey: .plan) {
            plan = days.flatMap { key, list in
                let day = Int(key.dropFirst()) ?? 0
                return list.map { Entry(id: $0.id ?? UUID().uuidString, day: day, slot: $0.s, recipe: $0.r, x: $0.x) }
            }
        } else {
            plan = []
        }
    }

    private static func isoOrTemplate(_ d: DayKey) -> String { d == Days.template ? templateDate : Days.iso(d) }

    @MainActor static func make(from context: ModelContext) -> Backup {
        let s = PlanActions.settings(in: context)
        let ings = context.fetchOrLog(FetchDescriptor<Ingredient>())
        let recs = context.fetchOrLog(FetchDescriptor<Recipe>())
        let entries = context.fetchOrLog(FetchDescriptor<PlanEntry>())
        let extras = context.fetchOrLog(FetchDescriptor<ShoppingExtra>(sortBy: [SortDescriptor(\.created)]))
        return Backup(
            targets: Targets(kcal: s.targetKcal, p: s.targetP, c: s.targetC, f: s.targetF),
            ingredients: ings.map { Ing(id: $0.uid, name: $0.name, unit: $0.unitRaw, kcal: $0.kcal, p: $0.p, c: $0.c, f: $0.f, aisle: $0.rayonRaw, barcode: $0.barcode,
                                     pieceWeight: $0.pieceWeight > 0 ? $0.pieceWeight : nil) },
            recipes: recs.map { r in
                Rec(id: r.uid, name: r.name, items: r.sortedItems.compactMap { it in
                    it.ingredient.map { Item(ing: $0.uid, qty: it.qty) }
                }, byPiece: r.byPiece ? true : nil, batch: r.batch ? true : nil)
            },
            plan: entries.compactMap { e in
                switch e.kind {
                case .recipe(let r):
                    Entry(id: e.uid, date: Self.isoOrTemplate(e.date), slot: e.slot, recipe: r.uid, x: e.x,
                          overrides: e.overrides.isEmpty ? nil : e.overrides)
                case .ingredient(let i, let q):
                    Entry(id: e.uid, date: Self.isoOrTemplate(e.date), slot: e.slot, ing: i.uid, qty: q, x: e.x)
                case .freeMeal(let m):
                    Entry(id: e.uid, date: Self.isoOrTemplate(e.date), slot: e.slot, x: 1, free: m.name,
                          kcal: m.kcal, p: m.p, c: m.c, f: m.f)
                case .empty:
                    nil
                }
            },
            shopDays: s.shopDays,
            checked: Dictionary(uniqueKeysWithValues: s.checked.map { ($0, true) }),
            extras: extras.map { Extra(id: $0.uid, name: $0.name, quantity: $0.quantity.isEmpty ? nil : $0.quantity,
                                       aisle: $0.rayonRaw) }
        )
    }

    /// Remplace toutes les données par celles de la sauvegarde.
    /// Remplace toutes les données par celles de la sauvegarde. Ce qui ne peut pas être importé est ignoré et compté.
    /// En cas d'échec, rien n'est modifié.
    @discardableResult
    @MainActor func restore(into context: ModelContext, today: DayKey = Days.today) throws -> Skipped {
        // Enregistre d'abord les modifications en cours : un échec plus loin peut alors tout annuler sans rien perdre.
        try context.save()
        do {
            return try replaceAll(in: context, today: today)
        } catch {
            context.rollback()
            throw error
        }
    }

    @MainActor private func replaceAll(in context: ModelContext, today: DayKey) throws -> Skipped {
        var skipped = unreadable
        // Suppression objet par objet plutôt qu'en lot, pour que les vues ouvertes soient notifiées.
        try context.fetch(FetchDescriptor<PlanEntry>()).forEach(context.delete)
        try context.fetch(FetchDescriptor<RecipeItem>()).forEach(context.delete)
        try context.fetch(FetchDescriptor<Recipe>()).forEach(context.delete)
        try context.fetch(FetchDescriptor<Ingredient>()).forEach(context.delete)
        try context.fetch(FetchDescriptor<ShoppingExtra>()).forEach(context.delete)

        var ings: [String: Ingredient] = [:]
        for i in ingredients {
            let ing = Ingredient(name: i.name, unit: Unit(rawValue: i.unit) ?? .g, kcal: i.kcal, p: i.p, c: i.c, f: i.f,
                                 aisle: Aisle(rawValue: i.aisle) ?? .other, barcode: i.barcode)
            ing.uid = i.id
            ing.pieceWeight = i.pieceWeight ?? 0
            context.insert(ing)
            ings[i.id] = ing
        }
        var recs: [String: Recipe] = [:]
        for r in recipes {
            let rec = Recipe(name: r.name)
            rec.byPiece = r.byPiece ?? false
            rec.batch = r.batch ?? false
            rec.uid = r.id
            context.insert(rec)
            for (n, it) in r.items.enumerated() {
                guard let ing = ings[it.ing] else { skipped.items += 1; continue }
                let item = RecipeItem(ingredient: ing, qty: it.qty, order: n)
                context.insert(item)
                item.recipe = rec
            }
            recs[r.id] = rec
        }
        for (n, e) in plan.enumerated() {
            let date: DayKey
            if e.date == Self.templateDate {
                date = Days.template
            } else if let iso = e.date, let k = Days.parseISO(iso) {
                date = k
            } else if let d = e.day, (0..<7).contains(d) {
                date = Days.next(weekday: d, from: today)
            } else {
                skipped.plan += 1
                continue
            }
            let slot = min(3, max(0, e.slot)), x = e.x > 0 ? e.x : 1
            let entry: PlanEntry
            if let id = e.recipe, let rec = recs[id] {
                entry = PlanEntry(date: date, slot: slot, recipe: rec, x: x, order: n)
                entry.overrides = e.overrides ?? [:]
            } else if let id = e.ing, let ing = ings[id], let qty = e.qty, qty > 0 {
                entry = PlanEntry(date: date, slot: slot, ingredient: ing, qty: qty, x: x, order: n)
            } else if let name = e.free, let kcal = e.kcal, kcal > 0 {
                entry = PlanEntry(date: date, slot: slot,
                                  free: FreeMeal(name: name, kcal: kcal, p: e.p ?? 0, c: e.c ?? 0, f: e.f ?? 0), order: n)
            } else {
                skipped.plan += 1
                continue
            }
            entry.uid = e.id
            context.insert(entry)
        }

        for (n, x) in extras.enumerated() {
            let extra = ShoppingExtra(name: x.name, quantity: x.quantity ?? "", aisle: Aisle(rawValue: x.aisle) ?? .other)
            extra.uid = x.id
            // Garde l'ordre d'ajout du fichier.
            extra.created = Date(timeIntervalSinceReferenceDate: Double(n))
            context.insert(extra)
        }

        let s = PlanActions.settings(in: context)
        s.targets = Macros(kcal: targets.kcal > 0 ? targets.kcal : Macros.defaultTargets.kcal, p: targets.p, c: targets.c, f: targets.f)
        s.syncKcalWithMacros()
        s.shopDays = shopDays.filter { (0..<7).contains($0) }
        s.checked = checked.filter(\.value).map(\.key)
        try context.save()
        return skipped
    }
}

struct BackupFile: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }
    var data: Data

    init(_ backup: Backup) throws {
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        data = try enc.encode(backup)
    }

    init(configuration: ReadConfiguration) throws {
        data = configuration.file.regularFileContents ?? Data()
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}
