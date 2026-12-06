import SwiftData
import SwiftUI
import UIKit

struct DayView: View {
    @Binding var day: DayKey
    /// Semaine affichée dans le bandeau, signalée au planning (bouton du jour). Le bandeau défile seul,
    /// sans changer `day`.
    @Binding var stripWeek: DayKey?
    /// Change quand le bandeau doit revenir sur la semaine du jour affiché (bouton du jour).
    var recenter: Int
    var index: PlanIndex
    var ns: Namespace.ID
    var add: (Meal) -> Void
    /// Carte total sortie de l'écran : la bulle du haut prend alors le relais avec le total du jour.
    @Binding var totalCardHidden: Bool

    @Environment(AppSettings.self) private var settings
    @Environment(Toast.self) private var toast
    @Environment(\.dynamicTypeSize) private var typeSize
    /// Kcal sous la date, dans le bandeau des jours.
    @ScaledMetric(relativeTo: .caption2) private var kcalSize: CGFloat = 10.5
    private let size = MealSizes()
    /// Semaine affichée dans le bandeau, propre à cette vue : elle repart de la semaine du jour à chaque ouverture.
    /// Partagée avec le planning, elle pouvait recevoir, à la fermeture du bandeau, la première semaine de sa plage
    /// (un an plus tôt), qui revenait à l'ouverture suivante.
    @State private var shownWeek: DayKey?

    var body: some View {
        let dayEntries = index.entries(on: day)
        let t = dayEntries.map(\.totals).sum
        let target = settings.targetKcal

        VStack(alignment: .leading, spacing: 0) {
            strip(target)
                .padding(.bottom, 12)

            totalCard(t, target)
                .onScrollVisibilityChange(threshold: 0.2) { visible in
                    withAnimation(.snappy) { totalCardHidden = !visible }
                }

            if dayEntries.isEmpty {
                VStack(spacing: 2) {
                    Text("Rien de prévu pour \(Days.weekday(day).lowercased()).")
                    Text("Ajouter un plat, ou copier une journée depuis la semaine.")
                }
                .font(.subheadline).foregroundStyle(Color.textSecondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                .padding(.top, 16)
            }

            DayMeals(entries: dayEntries, add: add)
                .padding(.top, 24)
        }
        .contentShape(.rect)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("jour-\(day)")
        .sensoryFeedback(.selection, trigger: day)
    }

    /// Carte total en verre : kcal du jour sur l'objectif, puis les trois macros.
    private func totalCard(_ t: Macros, _ target: Double) -> some View {
        let over = Threshold.exceeds(t.kcal, target: target)
        return VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(Fmt.n0(t.kcal)).appFont(.cardTotal)
                    .foregroundStyle(t.kcal == 0 ? Color.textTertiary : over ? Color.overTarget : Color.textPrimary)
                    .contentTransition(.numericText(value: t.kcal))
                Text("/ \(Fmt.kcal(target))").font(.system(size: size.totalUnit)).foregroundStyle(Color.textSecondary)
            }
            .monospacedDigit()
            TargetBar(value: t.kcal, target: target, color: .kcalFill, track: .totalCardTrack, height: 6)
                .animation(.snappy, value: t.kcal)
                .padding(.top, 8)
            MacroBars(totals: t, targets: settings.targets)
                .padding(.top, 12)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .totalCardStyle()
    }

    /// Début de la semaine d'aujourd'hui (lundi ou aujourd'hui, selon le réglage).
    private var homeWeek: DayKey { Days.weekStart(Days.today, fromMonday: settings.weekFromMonday) }

    /// Début de la semaine du bandeau qui contient `d`.
    private func week(of d: DayKey) -> DayKey { Days.weekStart(containing: d, home: homeWeek) }

    /// Bandeau qui défile par semaine entière, un an avant et après la semaine d'aujourd'hui.
    /// Toucher une puce ouvre ce jour ; faire défiler seul ne change pas le jour affiché.
    private func strip(_ target: Double) -> some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal) {
                LazyHStack(spacing: 0) {
                    // Identifiées par leur premier jour dans le ForEach lui-même : un `.id()` posé sur la page n'existe
                    // que pour les pages déjà construites, et l'iPhone ne trouvait pas la semaine du jour.
                    ForEach((-52...52).map { Days.adding($0 * 7, to: homeWeek) }, id: \.self) { start in
                        Grid(horizontalSpacing: 5) {
                            GridRow {
                                ForEach(Days.range(from: start, count: 7), id: \.self) { d in stripChip(d, target) }
                            }
                        }
                        // Marge d'écran dans chaque page : les semaines voisines arrivent depuis le bord de l'écran.
                        .padding(.horizontal, Spacing.margin)
                        .containerRelativeFrame(.horizontal)
                    }
                }
                .scrollTargetLayout()
            }
            .scrollTargetBehavior(.paging)
            // Jamais vide, dès la première mise en page : sans semaine choisie, celle du jour affiché (une ancre
            // `defaultScrollAnchor` ralentissait le passage à la vue Jour). Sert aussi à suivre le défilement du doigt.
            .scrollPosition(id: Binding(get: { shownWeek ?? week(of: day) }, set: { if let w = $0 { shownWeek = w } }))
            .scrollIndicators(.hidden)
            .padding(.horizontal, -Spacing.margin)
            // Placement explicite dès que la largeur est connue (mise en page réelle des pages) : la liaison seule
            // peut croire le bandeau en place alors qu'il s'est posé sur la première page.
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width in
                guard width > 0 else { return }
                let w = shownWeek ?? week(of: day)
                DispatchQueue.main.async { proxy.scrollTo(w) }
            }
            .onChange(of: shownWeek) { stripWeek = shownWeek }
            // Jour changé ailleurs, ou bouton du jour : le bandeau rejoint la semaine du jour affiché.
            .onChange(of: day) { showDayWeek(proxy) }
            .onChange(of: recenter) { showDayWeek(proxy) }
        }
    }

    private func showDayWeek(_ proxy: ScrollViewProxy) {
        let w = week(of: day)
        withAnimation(.snappy) {
            shownWeek = w
            proxy.scrollTo(w)
        }
    }

    private func stripChip(_ d: DayKey, _ target: Double) -> some View {
        let k = index.totals(on: d).kcal
        let on = d == day
        return Button { withAnimation(.modeSwitch) { day = d } } label: {
            VStack(spacing: 2) {
                Text(Days.shortWeekday(d)).appFont(.stripWeekday)
                    .opacity(0.85)
                Text(Days.dayNumber(d)).appFont(.stripDate)
                if !typeSize.isAccessibilitySize {
                    Text(k > 0 ? Fmt.n0(k) : "—").font(.system(size: kcalSize)).monospacedDigit()
                        .foregroundStyle(on ? Color.onAccent : Color.textSecondary)
                }
                // Sur la puce bleue, piste opaque : la couleur de validation reste lisible, en clair comme en sombre.
                TargetBar(value: k, target: target, color: Threshold.dayColor(k, target: target, otherwise: .textSecondary),
                              track: on ? .surface : .surface2, height: 3)
                    .padding(.horizontal, 8)
                    .padding(.top, 2)
            }
            // Réduction automatique (coûteuse) seulement quand le texte est agrandi.
            .lineLimit(1).minimumScaleFactor(typeSize > .large ? 0.7 : 1)
            .frame(maxWidth: .infinity, minHeight: 72)
            .foregroundStyle(on ? Color.onAccent : Color.textPrimary)
            .opacity(d < Days.today && !on ? 0.6 : 1)
            .background {
                // La puce bleue glisse d'un jour à l'autre, et vient du tampon de date touché dans la semaine.
                if on {
                    RoundedRectangle(cornerRadius: Radius.dayChip).fill(Color.accentColor)
                        .matchedGeometryEffect(id: "jour", in: ns)
                } else {
                    RoundedRectangle(cornerRadius: Radius.dayChip).fill(Color.surface)
                }
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Days.longLabel(d))
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// Tailles de la liste des repas (vue Jour), qui suivent la taille de texte dynamique.
struct MealSizes: DynamicProperty {
    @ScaledMetric(relativeTo: .caption) var slotName: CGFloat = 12
    @ScaledMetric(relativeTo: .footnote) var slotKcal: CGFloat = 13
    @ScaledMetric(relativeTo: .caption) var slotMacros: CGFloat = 12
    @ScaledMetric(relativeTo: .subheadline) var dishName: CGFloat = 15
    @ScaledMetric(relativeTo: .caption) var dishMeta: CGFloat = 12
    @ScaledMetric(relativeTo: .caption2) var cross: CGFloat = 11
    @ScaledMetric(relativeTo: .caption2) var chevron: CGFloat = 10
    /// « / 2 600 kcal » à côté du total de la carte.
    @ScaledMetric(relativeTo: .subheadline) var totalUnit: CGFloat = 14
    @ScaledMetric(relativeTo: .subheadline) var ingName: CGFloat = 14
    @ScaledMetric(relativeTo: .caption2) var ingMeta: CGFloat = 11.5
    @ScaledMetric(relativeTo: .subheadline) var add: CGFloat = 14
    @ScaledMetric(relativeTo: .subheadline) var addIcon: CGFloat = 14
    @ScaledMetric(relativeTo: .subheadline) var addRow: CGFloat = 38
}
