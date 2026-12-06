import SwiftData
import SwiftUI

/// Journée type : des plats rangés sur une date fictive (`Days.template`), qu'on recopie sur les jours choisis
/// d'une semaine.
enum DayTemplate {
    /// Jours de la semaine où elle s'applique (0 = lundi), tous par défaut.
    static var weekdays: Set<Int> {
        get { Set((UserDefaults.standard.string(forKey: Prefs.templateDays) ?? "0123456").compactMap(\.wholeNumberValue)) }
        set { UserDefaults.standard.set(newValue.sorted().map(String.init).joined(), forKey: Prefs.templateDays) }
    }

    /// Applique la journée type aux jours de `week` cochés ; renvoie le nombre de plats ajoutés.
    static func apply(to week: [DayKey], in context: ModelContext) -> Int {
        let on = weekdays
        return PlanActions.applyTemplate(to: week.filter { on.contains(Days.weekdayIndex($0)) }, in: context)
    }

    /// « 12 plats ajoutés », ou rien à faire.
    static func result(_ added: Int) -> String {
        switch added {
        case 0: "Rien à ajouter : la semaine contient déjà la journée type"
        case 1: "1 plat ajouté"
        default: "\(added) plats ajoutés"
        }
    }
}

/// Éditeur de la journée type : les jours où elle s'applique, puis ses repas, remplis comme une journée normale.
/// Les modifications sont enregistrées au fur et à mesure ; « Appliquer » remplit la semaine affichée.
struct DayTemplateSheet: View {
    /// Semaine affichée dans le planning.
    var week: [DayKey]

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(Toast.self) private var toast
    @Query(filter: PlanEntry.inTemplate) private var entries: [PlanEntry]
    @State private var weekdays = DayTemplate.weekdays
    @State private var adding: SlotRef?

    private var sorted: [PlanEntry] { entries.sorted { ($0.slot, $0.order) < ($1.slot, $1.order) } }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 8) {
                    weekdayPicker
                    Text(footer)
                        .font(.footnote).foregroundStyle(Color.textSecondary)
                        .padding(.horizontal, 4)
                    DayMeals(entries: sorted, add: { adding = SlotRef(date: Days.template, meal: $0) })
                        .padding(.top, 16)
                }
                .padding(.horizontal).padding(.bottom)
            }
            .screenBackground()
            .navigationTitle("Journée type")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Fermer", role: .close) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Appliquer") {
                        let added = withAnimation { DayTemplate.apply(to: week, in: context) }
                        toast.show(DayTemplate.result(added))
                        dismiss()
                    }
                    .disabled(entries.isEmpty || weekdays.isEmpty)
                }
            }
            .sheet(item: $adding) { ref in RecipePickerSheet(ref: ref) }
        }
        .presentationBackground(Color.appBackground)
        .onChange(of: weekdays) { DayTemplate.weekdays = weekdays }
    }

    private var footer: String {
        let range = week.first.flatMap { a in week.last.map { Days.shortRangeText(a, $0) } } ?? ""
        return "« Appliquer » ajoute ces plats aux jours cochés de la semaine affichée (\(range)), sans rien effacer "
            + "ni doubler un plat déjà prévu. Les jours passés sont ignorés."
    }

    /// Lun … Dim à cocher, comme les jours des courses.
    private var weekdayPicker: some View {
        HStack(spacing: 4) {
            ForEach(0..<7, id: \.self) { d in
                let on = weekdays.contains(d)
                Button { weekdays.toggle(d) } label: {
                    Text(Week.short[d]).font(.footnote.weight(.semibold))
                        .lineLimit(1).minimumScaleFactor(0.7)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .foregroundStyle(on ? Color.accentColor : Color.textSecondary)
                        .background(on ? Color.accentSoft : .clear, in: .rect(cornerRadius: Radius.dayChip))
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Week.days[d])
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .padding(6)
        .background(Color.surface, in: .rect(cornerRadius: Radius.dishCard))
        .sensoryFeedback(.selection, trigger: weekdays)
    }
}
