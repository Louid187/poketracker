import Foundation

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

/// Which stops of a plan are finished, and which comes next.
struct PlanRows {
    let progress: PlanProgress
    let done: Set<String>

    struct Stop: Hashable { let step: Int, stop: Int }

    private func keys(step i: Int) -> [String] {
        progress.file.steps[i].stops.indices.flatMap { progress.keys(step: i, stop: $0) }
    }

    func isFinished(step i: Int) -> Bool {
        let keys = keys(step: i)
        return !keys.isEmpty && keys.allSatisfy(done.contains)
    }

    /// One without rows is only a note: it's finished with its step.
    func isFinished(_ s: Stop) -> Bool {
        let keys = progress.keys(step: s.step, stop: s.stop)
        return keys.isEmpty ? isFinished(step: s.step) : keys.allSatisfy(done.contains)
    }

    var isComplete: Bool {
        let keys = progress.file.steps.indices.flatMap(keys(step:))
        return !keys.isEmpty && keys.allSatisfy(done.contains)
    }

    /// The first stop with something left to do, in one step or the whole plan.
    func next(in step: Int? = nil) -> Stop? {
        for i in step.map({ [$0] }) ?? Array(progress.file.steps.indices) {
            for j in progress.file.steps[i].stops.indices where progress.keys(step: i, stop: j).contains(where: { !done.contains($0) }) {
                return Stop(step: i, stop: j)
            }
        }
        return nil
    }

    /// Finished stops that share one row: all of a finished step, else those before the last two on the way to the next stop.
    func folded(step i: Int) -> [Int] {
        let stops = Array(progress.file.steps[i].stops.indices)
        if isFinished(step: i) { return stops }
        guard let next = next(in: i) else { return [] }
        let before = stops.filter { $0 < next.stop && isFinished(Stop(step: i, stop: $0)) }
        return before.count > 3 ? Array(before.dropLast(2)) : []
    }
}

extension PlanProgress {
    /// The Pokémon caught; where there are none to catch, the ticked rows.
    func shownCount(inStep step: Int? = nil) -> (have: Int, total: Int) {
        let dex = count(inStep: step)
        guard dex.total == 0 else { return dex }
        let keys = (step.map { [$0] } ?? Array(file.steps.indices)).flatMap { i in file.steps[i].stops.indices.flatMap { keys(step: i, stop: $0) } }
        return (doneKeys.intersection(keys).count, keys.count)
    }
}

extension PlanStep {
    /// Its title without "Step 1: " in front.
    var name: String {
        guard let m = title.wholeMatch(of: /Step \d+\s*[:–-]\s*(.+)/) else { return title }
        return String(m.output.1)
    }
}
