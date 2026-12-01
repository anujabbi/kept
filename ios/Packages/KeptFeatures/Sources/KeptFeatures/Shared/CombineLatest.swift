// Kotlin's `combine(flowA, flowB, …) { a, b, … -> … }` for `AsyncStream`: once every source has a
// value, each new value from any source yields the latest of all of them. The result ends when the
// consumer stops; sources that end simply stop contributing.

public func combineLatest<A: Sendable, B: Sendable>(
    _ a: AsyncStream<A>, _ b: AsyncStream<B>
) -> AsyncStream<(A, B)> {
    combined([erase(a), erase(b)]) { v in
        guard let a = v[0] as? A, let b = v[1] as? B else { return nil }
        return (a, b)
    }
}

public func combineLatest<A: Sendable, B: Sendable, C: Sendable>(
    _ a: AsyncStream<A>, _ b: AsyncStream<B>, _ c: AsyncStream<C>
) -> AsyncStream<(A, B, C)> {
    combined([erase(a), erase(b), erase(c)]) { v in
        guard let a = v[0] as? A, let b = v[1] as? B, let c = v[2] as? C else { return nil }
        return (a, b, c)
    }
}

public func combineLatest<A: Sendable, B: Sendable, C: Sendable, D: Sendable>(
    _ a: AsyncStream<A>, _ b: AsyncStream<B>, _ c: AsyncStream<C>, _ d: AsyncStream<D>
) -> AsyncStream<(A, B, C, D)> {
    combined([erase(a), erase(b), erase(c), erase(d)]) { v in
        guard let a = v[0] as? A, let b = v[1] as? B, let c = v[2] as? C, let d = v[3] as? D else { return nil }
        return (a, b, c, d)
    }
}

public func combineLatest<A: Sendable, B: Sendable, C: Sendable, D: Sendable, E: Sendable>(
    _ a: AsyncStream<A>, _ b: AsyncStream<B>, _ c: AsyncStream<C>, _ d: AsyncStream<D>, _ e: AsyncStream<E>
) -> AsyncStream<(A, B, C, D, E)> {
    combined([erase(a), erase(b), erase(c), erase(d), erase(e)]) { v in
        guard let a = v[0] as? A, let b = v[1] as? B, let c = v[2] as? C, let d = v[3] as? D, let e = v[4] as? E else { return nil }
        return (a, b, c, d, e)
    }
}

public func combineLatest<A: Sendable, B: Sendable, C: Sendable, D: Sendable, E: Sendable, F: Sendable>(
    _ a: AsyncStream<A>, _ b: AsyncStream<B>, _ c: AsyncStream<C>, _ d: AsyncStream<D>, _ e: AsyncStream<E>, _ f: AsyncStream<F>
) -> AsyncStream<(A, B, C, D, E, F)> {
    combined([erase(a), erase(b), erase(c), erase(d), erase(e), erase(f)]) { v in
        guard let a = v[0] as? A, let b = v[1] as? B, let c = v[2] as? C, let d = v[3] as? D, let e = v[4] as? E, let f = v[5] as? F else { return nil }
        return (a, b, c, d, e, f)
    }
}

private func erase<T: Sendable>(_ stream: AsyncStream<T>) -> AsyncStream<any Sendable> {
    AsyncStream<any Sendable> { continuation in
        let task = Task {
            for await value in stream { continuation.yield(value) }
            continuation.finish()
        }
        continuation.onTermination = { _ in task.cancel() }
    }
}

private func combined<Output: Sendable>(
    _ sources: [AsyncStream<any Sendable>],
    _ build: @escaping @Sendable ([any Sendable]) -> Output?
) -> AsyncStream<Output> {
    AsyncStream<Output>(bufferingPolicy: .bufferingNewest(1)) { continuation in
        let latest = Latest(count: sources.count) { values in
            if let output = build(values) { continuation.yield(output) }
        }
        let task = Task {
            await withTaskGroup(of: Void.self) { group in
                for (index, source) in sources.enumerated() {
                    group.addTask {
                        for await value in source { await latest.set(index, value) }
                    }
                }
            }
            continuation.finish()
        }
        continuation.onTermination = { _ in task.cancel() }
    }
}

/// Holds the newest value of each source. Yielding from inside the actor keeps the outputs in the
/// order the values arrived, so a consumer never ends on a stale combination.
private actor Latest {
    private var values: [(any Sendable)?]
    private let emit: @Sendable ([any Sendable]) -> Void

    init(count: Int, emit: @escaping @Sendable ([any Sendable]) -> Void) {
        values = Array(repeating: nil, count: count)
        self.emit = emit
    }

    func set(_ index: Int, _ value: any Sendable) {
        values[index] = value
        let ready = values.compactMap { $0 }
        if ready.count == values.count { emit(ready) }
    }
}
