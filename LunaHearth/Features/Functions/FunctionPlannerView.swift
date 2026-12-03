import SwiftUI

/// Asks a few short questions like a chat, then suggests a checklist, day plan, menu and shopping.
/// Nothing is saved until the family picks the lines they want and taps Add.
struct FunctionPlannerView: View {
    let functionID: UUID
    var service: any FunctionPlannerService = OnDeviceFunctionPlannerService()
    @Environment(LocalHouseholdRepository.self) private var repository
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var answers: PlannerAnswers?
    @State private var step = 0
    @State private var result: PlannerResult?
    @State private var picked: Set<String> = []
    @State private var working = false
    @State private var error: String?
    @State private var onHomeLists = false
    @FocusState private var noteFocused: Bool

    var body: some View {
        NavigationStack {
            ScrollViewReader { proxy in
                ScrollView {
                    if let function = repository.function(functionID).map(FunctionRecord.init) {
                        conversation(function).padding(20).frame(maxWidth: 720).frame(maxWidth: .infinity)
                    }
                }
                .scrollDismissesKeyboard(.interactively)
                .onChange(of: step) { _, _ in scroll(proxy) }
                .onChange(of: result) { _, _ in Task { @MainActor in await Task.yield(); scroll(proxy) } }
            }
            .hearthCanvas(AppTheme.canvas).tint(AppTheme.accent)
            .navigationTitle("Plan with AI").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button { dismiss() } label: { Image(systemName: "xmark") }.accessibilityLabel("Close")
                }
                if let result, !result.suggestions.isEmpty {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Add \(picked.count)") { add() }
                            .disabled(picked.isEmpty || working).accessibilityIdentifier("planner.add")
                    }
                }
            }
            .saveError($error)
            .onAppear(perform: start)
        }
    }

    // MARK: Conversation

    @ViewBuilder private func conversation(_ function: FunctionRecord) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            bubble("Let's plan \(function.name). Three quick questions, then I'll suggest jobs, a timetable, a menu and a shopping list.")
            if answers != nil {
                question(0, "About how many people are coming?", options: PlannerCrowd.allCases, label: \.rawValue,
                         chosen: answers?.people) { answers?.people = $0 }
                if step >= 1 {
                    question(1, "Will you serve food?", options: PlannerFood.allCases, label: \.rawValue,
                             chosen: answers?.food) { answers?.food = $0 }
                }
                if step >= 2 { extrasQuestion }
                if step >= 3 { plan }
            }
        }
    }

    private func question<Option: Identifiable & Hashable>(_ index: Int, _ text: String, options: [Option], label: KeyPath<Option, String>,
                                                          chosen: Option?, choose: @escaping (Option) -> Void) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            bubble(text)
            if step > index, let chosen {
                answer(chosen[keyPath: label])
            } else {
                ChipFlow {
                    ForEach(options) { option in
                        chip(option[keyPath: label], selected: false) {
                            choose(option); advance(to: index + 1)
                        }
                    }
                }
            }
        }.id("q\(index)")
    }

    private var extrasQuestion: some View {
        VStack(alignment: .leading, spacing: 10) {
            bubble("Anything else to plan for? Pick any, or tell me in your own words.")
            if step > 2 {
                let chosen = PlannerExtra.allCases.filter { answers?.extras.contains($0) == true }.map(\.rawValue)
                let note = answers?.note.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                answer(([chosen.joined(separator: ", ")] + [note]).filter { !$0.isEmpty }.joined(separator: " · ").ifEmpty("Nothing else"))
            } else {
                ChipFlow {
                    ForEach(PlannerExtra.allCases) { extra in
                        let on = answers?.extras.contains(extra) == true
                        chip(extra.rawValue, selected: on) {
                            if on { answers?.extras.remove(extra) } else { answers?.extras.insert(extra) }
                        }.accessibilityAddTraits(on ? .isSelected : [])
                    }
                }
                HStack(spacing: 10) {
                    TextField("For example: elders need a lift, 2-day function", text: Binding(
                        get: { answers?.note ?? "" }, set: { answers?.note = String($0.prefix(FunctionPlannerRules.maxNote)) }), axis: .vertical)
                        .lineLimit(1...4).focused($noteFocused).submitLabel(.send).onSubmit(makePlan)
                        .padding(.horizontal, 14).padding(.vertical, 10)
                        .background(AppTheme.surface, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                        .accessibilityIdentifier("planner.note")
                    Button(action: makePlan) {
                        Image(systemName: "arrow.up").font(.body.weight(.bold)).foregroundStyle(AppTheme.onHighlight)
                            .frame(width: 40, height: 40).background(AppTheme.accent, in: Circle())
                            .frame(minWidth: 44, minHeight: 44)
                    }.buttonStyle(.plain).accessibilityLabel("Make my plan").accessibilityIdentifier("planner.make")
                }
            }
        }.id("q2")
    }

    @ViewBuilder private var plan: some View {
        if let result {
            VStack(alignment: .leading, spacing: 14) {
                bubble(result.suggestions.isEmpty ? "Your lists already have everything I would suggest." : result.message,
                       symbol: result.usedAI ? "sparkles" : "list.bullet.clipboard")
                    .accessibilityIdentifier("planner.message")
                ForEach(PlannerSection.allCases) { section in
                    let lines = result.suggestions.filter { $0.section == section }
                    if !lines.isEmpty { sectionCard(section, lines: lines) }
                }
                if !result.suggestions.isEmpty {
                    Toggle(isOn: $onHomeLists) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Also show on home lists").font(.subheadline.weight(.semibold))
                            Text("Jobs and shopping appear in Reminders and Groceries too, so you can buy for home and the function together.")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    }.tint(AppTheme.accent).functionCard(padding: 16).accessibilityIdentifier("planner.homeLists")
                    Text("Tap a line to leave it out. Add puts the ticked lines on this function's lists.")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }.id("plan")
        } else {
            HStack(spacing: 10) {
                ProgressView()
                Text("Making your plan…").font(.subheadline).foregroundStyle(.secondary)
            }.padding(.leading, 4).id("plan")
        }
    }

    private func sectionCard(_ section: PlannerSection, lines: [PlannerSuggestion]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Label(section.rawValue, systemImage: section.symbol).font(.headline).foregroundStyle(AppTheme.ink)
                .padding(.bottom, 6).accessibilityAddTraits(.isHeader)
            ForEach(lines) { line in
                let on = picked.contains(line.id)
                Button { if on { picked.remove(line.id) } else { picked.insert(line.id) } } label: {
                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                        Image(systemName: on ? "checkmark.circle.fill" : "circle")
                            .foregroundStyle(on ? AppTheme.accent : .secondary)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(line.title).foregroundStyle(on ? AppTheme.ink : .secondary)
                            if let detail = detail(line) { Text(detail).font(.caption).foregroundStyle(.secondary) }
                        }
                        Spacer(minLength: 0)
                    }.frame(minHeight: 44).contentShape(Rectangle())
                }.buttonStyle(.plain)
                    .accessibilityAddTraits(on ? .isSelected : [])
                    .accessibilityIdentifier("planner.line.\(line.title)")
            }
        }.functionCard(padding: 16)
    }

    // MARK: Pieces

    private func bubble(_ text: String, symbol: String = "sparkles") -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: symbol).font(.subheadline.weight(.semibold)).foregroundStyle(AppTheme.onHighlight)
                .frame(width: 30, height: 30).background(AppTheme.accent, in: Circle()).accessibilityHidden(true)
            Text(text).font(.body).foregroundStyle(AppTheme.ink).fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 14).padding(.vertical, 10)
                .background(AppTheme.surface, in: UnevenRoundedRectangle(topLeadingRadius: 4, bottomLeadingRadius: 18,
                                                                         bottomTrailingRadius: 18, topTrailingRadius: 18, style: .continuous))
            Spacer(minLength: 24)
        }
    }

    private func answer(_ text: String) -> some View {
        HStack {
            Spacer(minLength: 48)
            Text(text).font(.body.weight(.medium)).foregroundStyle(AppTheme.onHighlight)
                .padding(.horizontal, 14).padding(.vertical, 10)
                .background(AppTheme.accent, in: UnevenRoundedRectangle(topLeadingRadius: 18, bottomLeadingRadius: 18,
                                                                        bottomTrailingRadius: 4, topTrailingRadius: 18, style: .continuous))
        }
    }

    private func chip(_ text: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(text).font(.subheadline.weight(.semibold)).lineLimit(1)
                .foregroundStyle(selected ? AppTheme.onHighlight : AppTheme.accent)
                .padding(.horizontal, 14).frame(minHeight: 44)
                .background(selected ? AppTheme.accent : AppTheme.accent.opacity(0.1), in: Capsule())
                .contentShape(Capsule())
        }.buttonStyle(.plain).accessibilityIdentifier("planner.chip.\(text)")
    }

    private func detail(_ line: PlannerSuggestion) -> String? {
        switch line.section {
        case .checklist:
            guard let days = line.daysBefore else { return nil }
            switch days {
            case 0: return "As soon as you can"
            case 1: return "1 day before"
            case 2..<14: return "\(days) days before"
            default: return "About \(Int((Double(days) / 7).rounded())) weeks before"
            }
        case .dayPlan: return line.minutes.map(FunctionPlannerRules.timeLabel)
        default: return nil
        }
    }

    // MARK: Actions

    private func start() {
        guard answers == nil, let function = repository.function(functionID).map(FunctionRecord.init) else { return }
        var value = PlannerAnswers(kind: function.kind, kindLabel: function.kindLabel)
        let heads = repository.guestRecords(for: functionID).filter { $0.status != .declined }.reduce(0) { $0 + $1.headCount }
        if let crowd = PlannerCrowd.from(headCount: heads) { value.people = crowd }
        if let away = FunctionRules.daysBetween(HouseholdDay(.now).key, function.day), away >= 0 { value.daysAway = away }
        onHomeLists = function.showOnHomeLists
        answers = value
    }

    private func advance(to next: Int) {
        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.25)) { step = max(step, next) }
    }

    private func makePlan() {
        guard let answers, step == 2 else { return }
        noteFocused = false
        advance(to: 3)
        let existing = repository.plannerExisting(for: functionID)
        Task {
            var value = await service.plan(answers)
            value.suggestions = FunctionPlannerRules.removingExisting(value.suggestions, existing: existing)
            withAnimation(reduceMotion ? nil : .easeOut(duration: 0.25)) {
                picked = Set(value.suggestions.map(\.id))
                result = value
            }
        }
    }

    private func add() {
        guard let result, let answers else { return }
        working = true
        defer { working = false }
        let chosen = result.suggestions.filter { picked.contains($0.id) }
        do {
            try repository.setShowOnHomeLists(onHomeLists, functionID: functionID)
            try repository.addPlannerSuggestions(chosen, functionID: functionID, servings: answers.people.servings)
            dismiss()
        } catch { self.error = userFacingError(error) }
    }

    private func scroll(_ proxy: ScrollViewProxy) {
        let target = step >= 3 ? "plan" : "q\(min(step, 2))"
        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.25)) { proxy.scrollTo(target, anchor: .top) }
    }
}

private extension String {
    func ifEmpty(_ fallback: String) -> String { isEmpty ? fallback : self }
}
