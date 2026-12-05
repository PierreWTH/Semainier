extension Set {
    /// Retire `element` s'il y est, l'ajoute sinon.
    nonisolated mutating func toggle(_ element: Element) {
        if remove(element) == nil { insert(element) }
    }
}
