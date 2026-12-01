// The few Flow operators the Android data layer uses, for `AsyncStream`. No Kotlin file behind
// this one: kotlinx.coroutines has them built in.
//
// Every stream here holds state, not events: a reader that falls behind gets the latest value.

import os

extension AsyncStream where Element: Sendable {
    /// Kotlin's `flatMapLatest`: the values of `transform(x)` for the newest `x` only. A value
    /// from an earlier `x` is never delivered once a later `x` has arrived.
    func flatMapLatest<T: Sendable>(_ transform: @escaping @Sendable (Element) -> AsyncStream<T>) -> AsyncStream<T> {
        let upstream = self
        return AsyncStream<T>(bufferingPolicy: .bufferingNewest(1)) { continuation in
            let newest = OSAllocatedUnfairLock(initialState: 0)
            let task = Task {
                var inner: Task<Void, Never>?
                for await element in upstream {
                    inner?.cancel()
                    let mine = newest.withLock { generation -> Int in
                        generation += 1
                        return generation
                    }
                    let values = transform(element)
                    inner = Task {
                        for await value in values {
                            newest.withLock { generation in
                                if generation == mine { continuation.yield(value) }
                            }
                        }
                    }
                }
                if Task.isCancelled { inner?.cancel() }
                await inner?.value
                continuation.finish()
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    /// Kotlin's `map`, as a stream again.
    func mapLatest<T: Sendable>(_ transform: @escaping @Sendable (Element) -> T) -> AsyncStream<T> {
        let upstream = self
        return AsyncStream<T>(bufferingPolicy: .bufferingNewest(1)) { continuation in
            let task = Task {
                for await element in upstream { continuation.yield(transform(element)) }
                continuation.finish()
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }
}

extension AsyncStream where Element: Sendable & Equatable {
    /// Kotlin's `distinctUntilChanged`.
    func removeDuplicates() -> AsyncStream<Element> {
        let upstream = self
        return AsyncStream(bufferingPolicy: .bufferingNewest(1)) { continuation in
            let task = Task {
                var last: Element?
                for await element in upstream where element != last {
                    last = element
                    continuation.yield(element)
                }
                continuation.finish()
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }
}

/// Kotlin's `combine`: the newest value of each stream, once both have one, again whenever either changes.
func combineLatest<A: Sendable, B: Sendable>(_ a: AsyncStream<A>, _ b: AsyncStream<B>) -> AsyncStream<(A, B)> {
    AsyncStream(bufferingPolicy: .bufferingNewest(1)) { continuation in
        let latest = OSAllocatedUnfairLock<(A?, B?)>(initialState: (nil, nil))
        let task = Task {
            await withTaskGroup(of: Void.self) { group in
                group.addTask {
                    for await x in a {
                        latest.withLock { pair in
                            pair.0 = x
                            if let y = pair.1 { continuation.yield((x, y)) }
                        }
                    }
                }
                group.addTask {
                    for await y in b {
                        latest.withLock { pair in
                            pair.1 = y
                            if let x = pair.0 { continuation.yield((x, y)) }
                        }
                    }
                }
            }
            continuation.finish()
        }
        continuation.onTermination = { _ in task.cancel() }
    }
}
