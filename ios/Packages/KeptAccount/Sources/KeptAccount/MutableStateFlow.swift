import Foundation
import os

/// A value that can be read at once and followed as it changes: what `MutableStateFlow` is to the
/// Android code. Setting an equal value tells no one.
package final class MutableStateFlow<Value: Equatable & Sendable>: Sendable {
    private struct State: Sendable {
        var value: Value
        var followers: [UUID: AsyncStream<Value>.Continuation] = [:]
    }

    private let state: OSAllocatedUnfairLock<State>

    package init(_ value: Value) {
        state = OSAllocatedUnfairLock(initialState: State(value: value))
    }

    package var value: Value {
        get { state.withLock { $0.value } }
        set {
            state.withLock { state in
                guard state.value != newValue else { return }
                state.value = newValue
                for follower in state.followers.values { follower.yield(newValue) }
            }
        }
    }

    /// The value now, then each new one, until the reader stops. A slow reader skips to the
    /// latest value, as a `StateFlow` collector does.
    package func stream() -> AsyncStream<Value> {
        let id = UUID()
        let (stream, continuation) = AsyncStream.makeStream(of: Value.self, bufferingPolicy: .bufferingNewest(1))
        continuation.onTermination = { [state] _ in
            state.withLock { _ = $0.followers.removeValue(forKey: id) }
        }
        state.withLock { state in
            state.followers[id] = continuation
            continuation.yield(state.value)
        }
        return stream
    }
}
