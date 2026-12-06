import Foundation
import SwiftData
import Testing
@testable import Semainier

/// Changement d'unité d'un ingrédient, coches de la liste de courses, import tolérant.
@MainActor
struct DataChangeTests {
    let context: ModelContext

    init() throws {
        let schema = Schema(versionedSchema: SchemaV2.self)
        let container = try ModelContainer(for: schema, configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        context = ModelContext(container)
    }

    @Test func switchingToPiecesConvertsQuantities() throws {
        let egg = Ingredient(name: "Œuf", unit: .g, kcal: 140, p: 12, c: 1, f: 10, aisle: .dairyEggs)
        context.insert(egg)
        let omelette = Recipe(name: "Omelette")
        context.insert(omelette)
        let item = RecipeItem(ingredient: egg, qty: 150, order: 0)
        context.insert(item)
        item.recipe = omelette
        let planned = PlanEntry(date: 20261014, slot: 0, recipe: omelette)
        planned.overrides[egg.uid] = 100
        context.insert(planned)
        let alone = PlanEntry(date: 20261015, slot: 0, ingredient: egg, qty: 50)
        context.insert(alone)

        egg.unit = .pc
        PlanActions.convertQuantities(of: egg, from: .g, pieceWeight: 50)
        #expect(item.qty == 3)
        #expect(planned.overrides[egg.uid] == 2)
        #expect(alone.qty == 1)

        egg.unit = .g
        PlanActions.convertQuantities(of: egg, from: .pc, pieceWeight: 50)
        #expect(item.qty == 150 && alone.qty == 50)
    }

    @Test func gramsToMillilitresKeepsQuantities() {
        let milk = Ingredient(name: "Lait", unit: .ml, kcal: 46, p: 3, c: 5, f: 1.5, aisle: .dairyEggs)
        context.insert(milk)
        let alone = PlanEntry(date: 20261014, slot: 0, ingredient: milk, qty: 250)
        context.insert(alone)
        PlanActions.convertQuantities(of: milk, from: .g, pieceWeight: 30)
        #expect(alone.qty == 250)
    }

    @Test func itemsLeavingTheListAreUnchecked() {
        let s = AppSettings()
        s.checked = ["lait", "œufs"]
        s.uncheckMissing(from: ["œufs", "pain"])
        #expect(s.checked == ["œufs"])
    }

    @Test func importSkipsUnreadableAndDanglingElements() throws {
        let json = """
        {"ingredients": [{"id": "a", "name": "Skyr", "unit": "g", "kcal": 64, "p": 11, "c": 4, "f": 0.2, "rayon": "Épicerie"},
                         {"id": "b", "name": "Cassé"}],
         "recipes": [{"id": "r", "name": "Bol", "items": [{"ing": "a", "qty": 150}, {"ing": "zz", "qty": 10}, {"qty": 3}]}],
         "plan": [{"id": "1", "date": "2026-10-14", "slot": 2, "recipe": "r", "x": 1},
                  {"id": "2", "date": "2026-10-14", "slot": 3, "recipe": "absente", "x": 1},
                  {"id": "3", "slot": "midi"}],
         "shopDays": [0], "checked": {}}
        """
        let backup = try JSONDecoder().decode(Backup.self, from: Data(json.utf8))
        #expect(backup.unreadable == Backup.Skipped(ingredients: 1, recipes: 0, items: 1, plan: 1))

        let skipped = try backup.restore(into: context)
        #expect(skipped == Backup.Skipped(ingredients: 1, recipes: 0, items: 2, plan: 2))
        #expect(try context.fetch(FetchDescriptor<PlanEntry>()).count == 1)
        #expect(try context.fetch(FetchDescriptor<RecipeItem>()).count == 1)
        #expect(skipped.message == "1 ingrédient, 2 ingrédients de recettes et 2 plats du planning n'ont pas pu être importés : illisible ou lié à un élément absent du fichier. Le reste de la sauvegarde est en place.")
        #expect(Backup.Skipped().message == nil)
    }

    @Test func extrasJoinTheListAndLeaveOnceChecked() throws {
        let coffee = ShoppingExtra(name: "Café", quantity: "2 paquets", aisle: .grocery)
        let paper = ShoppingExtra(name: "Papier toilette", aisle: .other)
        context.insert(coffee)
        context.insert(paper)
        let list = ShoppingList(entries: [], days: [], extras: [coffee, paper])
        #expect(list.byAisle(checkedKeys: []).map(\.aisle) == [.grocery, .other])
        #expect(list.text(checkedKeys: [], days: "7 prochains jours")
                == "Liste de courses (7 prochains jours)\n\nÉpicerie\n- Café : 2 paquets\n\nAutre\n- Papier toilette")

        let s = AppSettings()
        s.checked = [coffee.uid, "lait"]
        PlanActions.removeCheckedExtras([coffee, paper], settings: s, in: context)
        try context.save()
        #expect(try context.fetch(FetchDescriptor<ShoppingExtra>()).map(\.name) == ["Papier toilette"])
        #expect(s.checked == ["lait"])
    }

    @Test func extrasSurviveBackup() throws {
        context.insert(ShoppingExtra(name: "Café", quantity: "2 paquets", aisle: .grocery))
        context.insert(ShoppingExtra(name: "Éponges", aisle: .other))
        try context.save()
        let data = try JSONEncoder().encode(Backup.make(from: context))
        try JSONDecoder().decode(Backup.self, from: data).restore(into: context)
        let restored = try context.fetch(FetchDescriptor<ShoppingExtra>(sortBy: [SortDescriptor(\.created)]))
        #expect(restored.map(\.name) == ["Café", "Éponges"])
        #expect(restored[0].quantity == "2 paquets" && restored[0].aisle == .grocery)
    }
}
