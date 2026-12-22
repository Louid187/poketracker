import Foundation

/// Where the ticked rows of an open plan are: a fresh tick stays in its place for some seconds, then moves to Completed.
struct PlanTicks: Equatable {
    static let seconds: TimeInterval = 10

    /// Rows that moved to Completed; nil until the plan is on screen.
    private(set) var settled: Set<String>?
    /// Rows ticked just now, with the time they move.
    private(set) var due: [String: Date] = [:]

    var next: Date? { due.values.min() }

    /// What is done when the plan opens is completed already; what comes later gets its seconds.
    mutating func update(done: Set<String>, now: Date = Date()) {
        guard var settled else { settled = done; return }
        settled.formIntersection(done)
        self.settled = settled
        due = due.filter { done.contains($0.key) }
        for key in done.subtracting(settled) where due[key] == nil { due[key] = now.addingTimeInterval(Self.seconds) }
    }

    mutating func settle(now: Date = Date()) {
        let over = due.filter { $0.value <= now }.map(\.key)
        settled?.formUnion(over)
        over.forEach { due[$0] = nil }
    }

    /// Whether a row that is done belongs in Completed.
    func isSettled(_ key: String) -> Bool { settled?.contains(key) ?? true }
}

extension PlanProgress {
    static func itemKey(step: Int, stop: Int, item: Int) -> String { "\(step).\(stop).i\(item)" }

    /// The rows of a stop, Pokémon first.
    func keys(step: Int, stop: Int) -> [String] {
        let s = file.steps[step].stops[stop]
        return s.items.indices.map { Self.itemKey(step: step, stop: stop, item: $0) }
            + s.tasks.indices.map { RoutePlan.taskKey(step: step, stop: stop, task: $0) }
    }

    /// Every ticked row of the plan.
    var doneKeys: Set<String> {
        var out: Set<String> = []
        for (i, step) in file.steps.enumerated() {
            for (j, stop) in step.stops.enumerated() {
                for (k, item) in stop.items.enumerated() where isDone(item, step: i, stop: j, index: k) {
                    out.insert(Self.itemKey(step: i, stop: j, item: k))
                }
                for k in stop.tasks.indices {
                    let key = RoutePlan.taskKey(step: i, stop: j, task: k)
                    if checked.contains(key) { out.insert(key) }
                }
            }
        }
        return out
    }
}

/// The rows of a plan split into what stays in the route and what is in Completed.
struct PlanRows {
    let progress: PlanProgress
    let completed: Set<String>

    init(progress: PlanProgress, done: Set<String>, ticks: PlanTicks) {
        self.progress = progress
        completed = done.filter(ticks.isSettled)
    }

    /// Stops still in the route. One without rows is only a note: it stays as long as its step has something left.
    func stops(step i: Int) -> [Int] {
        let stops = progress.file.steps[i].stops.indices
        let open = stops.filter { j in progress.keys(step: i, stop: j).contains { !completed.contains($0) } }
        let onlyNotes = stops.allSatisfy { progress.keys(step: i, stop: $0).isEmpty }
        guard !open.isEmpty || onlyNotes else { return [] }
        return stops.filter { open.contains($0) || progress.keys(step: i, stop: $0).isEmpty }
    }

    /// Steps still in the route.
    var steps: [Int] { progress.file.steps.indices.filter { progress.file.steps[$0].stops.isEmpty || !stops(step: $0).isEmpty } }

    /// Stops with something in Completed.
    var completedStops: [Stop] {
        progress.file.steps.indices.flatMap { i in
            progress.file.steps[i].stops.indices.filter { j in progress.keys(step: i, stop: j).contains(where: completed.contains) }
                .map { Stop(step: i, stop: $0) }
        }
    }

    struct Stop: Hashable, Identifiable {
        let step: Int, stop: Int
        var id: String { "completed-\(step)-\(stop)" }
    }
}
