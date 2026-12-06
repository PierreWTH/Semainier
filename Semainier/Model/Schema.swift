import Foundation
import SwiftData

/// Version 1 du modèle, celle en place avant le versionnage : identique aux classes de `Models.swift`.
/// Pour faire évoluer le modèle, ajouter une `SchemaV2` (avec ses classes), puis une étape dans `AppMigrationPlan`,
/// sans toucher à celle-ci : c'est ce qui permet d'ouvrir les bases existantes.
nonisolated enum SchemaV1: VersionedSchema {
    static let versionIdentifier = Schema.Version(1, 0, 0)

    static var models: [any PersistentModel.Type] {
        [Ingredient.self, Recipe.self, RecipeItem.self, PlanEntry.self, AppSettings.self]
    }
}

/// Version 2 : ajoute les articles saisis à la main dans la liste de courses (`ShoppingExtra`).
/// Les autres modèles sont inchangés. C'est le schéma courant.
nonisolated enum SchemaV2: VersionedSchema {
    static let versionIdentifier = Schema.Version(2, 0, 0)

    static var models: [any PersistentModel.Type] { SchemaV1.models + [ShoppingExtra.self] }
}

nonisolated enum AppMigrationPlan: SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] { [SchemaV1.self, SchemaV2.self] }
    static var stages: [MigrationStage] { [.lightweight(fromVersion: SchemaV1.self, toVersion: SchemaV2.self)] }
}
