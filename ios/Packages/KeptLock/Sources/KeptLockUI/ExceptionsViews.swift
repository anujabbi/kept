#if os(iOS)
import FamilyControls
import KeptCore
import KeptData
import KeptLock
import KeptUI
import ManagedSettings
import SwiftUI

// The two parts of the "What stays open?" page that need Apple's FamilyControls. The page itself
// is in KeptFeatures, which builds on a Mac and so cannot import it; the app passes these in
// through the page's `ExceptionsUI` seam:
//
//     ExceptionsUI(
//         picker: { shown in AnyView(ExceptionsPicker(isPresented: shown, lock: graph.lock) { await deps.stateChanged() }) },
//         rows: { AnyView(ExceptionsRows(lock: graph.lock)) }
//     )

/// Apple's app picker over the stored exceptions. It takes no space; the page places it anywhere
/// in its body and sets `isPresented` to show the sheet.
///
/// The sheet opens on what is stored. What the person leaves it with is stored as the new
/// exceptions (`LockRepository.setExceptions`, with the count Settings shows), and then
/// `onSaved` runs: the app refreshes the lock there, so an app picked during a lock opens at once.
///
/// Android asks "are you sure" before an exception is added during a lock. That question is the
/// page's, asked before it sets `isPresented`; this view only picks and saves.
public struct ExceptionsPicker: View {
    @Binding private var isPresented: Bool
    private let lock: LockRepository
    private let onSaved: @MainActor () async -> Void
    /// What the picker shows and edits.
    @State private var selection = ExceptionsSelection.empty()
    /// What is in the store, to tell the person's change from the store's own.
    @State private var saved = ExceptionsSelection.empty()

    public init(isPresented: Binding<Bool>, lock: LockRepository, onSaved: @escaping @MainActor () async -> Void = {}) {
        _isPresented = isPresented
        self.lock = lock
        self.onSaved = onSaved
    }

    public var body: some View {
        Color.clear
            .frame(width: 0, height: 0)
            .accessibilityHidden(true)
            .familyActivityPicker(
                headerText: IPhoneCopy.exceptionsPickerHeader,
                isPresented: $isPresented,
                selection: $selection
            )
            .task {
                for await stored in lock.observeExceptions() {
                    let decoded = ExceptionsSelection.decode(stored.selection)
                    saved = decoded
                    selection = decoded
                }
            }
            .onChange(of: selection) { _, picked in
                guard picked != saved else { return }
                saved = picked
                let data = ExceptionsSelection.encode(picked)
                let count = ExceptionsSelection.count(picked)
                Task {
                    try? await lock.setExceptions(selection: data, count: count)
                    await onSaved()
                }
            }
    }
}

/// What the person picked, one row each, as rows of the page's white card (`A12-Exceptions`):
/// the app's or site's icon and name, drawn by the system from its token, and "Stays open".
/// Nothing at all when nothing is picked.
///
/// The rows have no switch, unlike Android's: an iPhone app cannot list the apps on the phone,
/// so there is nothing to switch on here. The picker is where the set changes.
///
/// Their order is the system's and may change between launches: a token cannot be read, so
/// there is no name to sort by.
public struct ExceptionsRows: View {
    private let lock: LockRepository
    @State private var selection = ExceptionsSelection.empty()

    public init(lock: LockRepository) {
        self.lock = lock
    }

    public var body: some View {
        let rows = Self.rows(selection)
        VStack(spacing: 0) {
            ForEach(Array(rows.enumerated()), id: \.element) { index, row in
                Group {
                    switch row {
                    case let .app(token): Label(token)
                    case let .site(token): Label(token)
                    }
                }
                .labelStyle(ExceptionRowStyle())
                .padding(.horizontal, 14).padding(.vertical, 8)
                .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
                .cardSegment(first: index == 0, last: index == rows.count - 1)
            }
        }
        .task {
            for await stored in lock.observeExceptions() {
                selection = ExceptionsSelection.decode(stored.selection)
            }
        }
    }

    private enum Row: Hashable {
        case app(ApplicationToken)
        case site(WebDomainToken)
    }

    /// Apps, then sites. A picked category is here as its apps (`ExceptionsSelection.empty`).
    private static func rows(_ selection: FamilyActivitySelection) -> [Row] {
        selection.applicationTokens.map(Row.app) + selection.webDomainTokens.map(Row.site)
    }
}

/// A row of the exceptions list: the icon on the 32pt tile's place, the name 16/700 in ink, and
/// "Stays open" 12/600 in green under it.
private struct ExceptionRowStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 12) {
            // The system draws a token's icon small; this brings it up to the tile's size.
            configuration.icon
                .scaleEffect(1.5)
                .frame(width: 32, height: 32)
            VStack(alignment: .leading, spacing: 0) {
                // Drawn by the system, which alone knows the name: it cannot be a `KeptText`.
                configuration.title
                    .font(KeptFont.bold.font(size: 16))
                    .foregroundStyle(DaybreakColors.ink)
                    .lineLimit(1)
                KeptText(OnboardingCopy.staysOpen, style: DaybreakType.smallLabel, color: DaybreakColors.openInk, fontWeight: .semiBold)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}
#endif
