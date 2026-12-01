// Port of feature/settings/PromiseScreen.kt.

import KeptCore
import KeptUI
import SwiftUI

private typealias D = DaybreakColors

/// How long Sprig cheers after Done before the promise closes by itself (#218).
public let promiseCheerMs = 1_500

/// The edit page's way out under Done: "Remove habit" or "Delete goal" (`label`); when not
/// `allowed` (the last habit) the `note` shows instead.
public struct PromiseRemove {
    public var label: String
    public var allowed: Bool
    public var note: String?
    public var onRemove: () -> Void

    public init(label: String, allowed: Bool, note: String? = nil, onRemove: @escaping () -> Void) {
        self.label = label
        self.allowed = allowed
        self.note = note
        self.onRemove = onRemove
    }
}

/// One row of an open list: what it reads, whether it is the ticked one, and the promise it
/// makes when picked.
struct PromiseOption: Equatable {
    var label: String
    var selected: Bool
    var enabled: Bool
    var tag: String
    var hint: String?
    /// Purple though not ticked: "Something else…".
    var accent = false
    var pick: PromiseDraft
}

/// What the promise page holds while it is open: the promise as filled in so far, which list is
/// open, whether the activity is being typed, and whether Sprig is cheering. The page draws this
/// and every tap goes through it, so what the page does can be checked without drawing it.
@MainActor @Observable
final class PromisePageModel {
    private(set) var draft: PromiseDraft
    private(set) var open: PromiseBlank?
    private(set) var cheering = false
    /// The activity is a text field once "Something else…" is picked, or for a new one with no name
    /// yet; a saved activity of its own reads as a blank like the presets until then.
    private(set) var typing: Bool
    private(set) var closed = false

    init(initial: PromiseDraft, limits: PromiseLimits) {
        draft = limits.fit(initial)
        typing = initial.custom && initial.activity.allSatisfy(\.isWhitespace)
    }

    /// Done needs an activity, and one `taken` does not already name (onboarding keeps habits apart by name).
    func canDone(taken: Set<String>) -> Bool {
        draft.canSave && !taken.contains { $0.caseInsensitiveCompare(draft.name) == .orderedSame }
    }

    /// A tap on a blank: opens its list, or closes it if it is the open one. Nothing while Sprig cheers.
    func onOpen(_ blank: PromiseBlank) {
        if !cheering { open = open == blank ? nil : blank }
    }

    func onType(_ text: String) {
        draft = draft.withActivity(text)
    }

    /// The rows of `blank`'s list, top to bottom.
    func options(_ blank: PromiseBlank, limits: PromiseLimits) -> [PromiseOption] {
        switch blank {
        case .activity:
            PromiseRules.presets.map { p in
                PromiseOption(label: p.title, selected: draft.preset == p, enabled: true, tag: "promise_option_\(p.title)", pick: draft.pick(p))
            } + [
                PromiseOption(
                    label: PromiseCopy.somethingElse, selected: draft.custom, enabled: true, tag: "promise_option_something_else",
                    hint: PromiseCopy.typeYourOwn, accent: true, pick: draft.custom ? draft : draft.somethingElse()
                ),
            ]
        case .amount:
            draft.amounts.map { n in
                PromiseOption(label: String(n), selected: n == draft.target, enabled: true, tag: "promise_option_\(n)", pick: draft.withTarget(n))
            }
        case .unit:
            PromiseRules.units.map { u in
                PromiseOption(label: PromiseCopy.unitOption(u), selected: u == draft.unit, enabled: true, tag: "promise_option_\(u)", pick: draft.withUnit(u))
            }
        case .days:
            draft.dayChoices.map { d in
                PromiseOption(
                    label: PromiseCopy.daysOption(d), selected: d == draft.days, enabled: limits.allows(d),
                    tag: "promise_option_days_\(d ?? 0)", pick: draft.withDays(d)
                )
            }
        }
    }

    /// A tap on a row of `blank`'s list. An activity pick decides the blank: "Something else…" is
    /// the text field, a preset the dropdown. A row that is off does nothing.
    func onPick(_ blank: PromiseBlank, _ option: PromiseOption) {
        guard option.enabled else { return }
        if blank == .activity { typing = option.pick.custom }
        draft = option.pick
        open = nil
    }

    /// A tap outside an open list closes it, as a dropdown does.
    func dismissList() {
        open = nil
    }

    /// Done hands the promise to `onDone` with a callback the caller runs once it is saved; a save
    /// held for the lock-change confirm and cancelled never runs it, and the page stays.
    func done(taken: Set<String>, onDone: (PromiseDraft, @escaping () -> Void) -> Void) {
        guard !cheering, !closed, canDone(taken: taken) else { return }
        open = nil
        onDone(draft) { self.cheering = true }
    }

    /// The edit page's "Remove habit" or "Delete goal": nothing once the promise is saved.
    func remove(_ remove: PromiseRemove) {
        if !cheering { remove.onRemove() }
    }

    /// Cancel closes the page unsaved; it is off while Sprig cheers, when the page closes by itself.
    func cancel(_ onClose: () -> Void) {
        if !cheering { close(onClose) }
    }

    /// Cancel, the end of the cheer, or Back with no list open: closes the page, once.
    func close(_ onClose: () -> Void) {
        if !closed {
            closed = true
            onClose()
        }
    }

    /// Back first closes an open list.
    func back(_ onClose: () -> Void) {
        if open != nil { open = nil } else { close(onClose) }
    }
}

/// The promise (#218): "Your promise" and Cancel at the top, the sentence centred with a dropdown
/// behind every blank (the activity, the amount, the unit, how often), the line under it for a
/// weekly promise, and Done at the bottom. "Something else…" turns the activity into a text field.
///
/// Done hands the promise to `onDone` with a callback the caller runs once it is saved; a save
/// held for the lock-change confirm and cancelled never runs it, and the page stays. Once saved,
/// the text stays as it is, Sprig rises from the bottom and cheers for `promiseCheerMs`, and the
/// page closes by itself (`onClose`). With reduce motion Sprig is simply there. Cancel closes it
/// unsaved; VoiceOver's escape gesture, the iPhone's Back, first closes an open list.
///
/// `taken` names Done refuses (onboarding keeps habits apart by name). `remove` adds the edit
/// page's "Remove habit" or "Delete goal" under Done.
public struct PromisePage: View {
    private let limits: PromiseLimits
    private let onDone: (PromiseDraft, @escaping () -> Void) -> Void
    private let onClose: () -> Void
    private let form: SprigForm
    private let taken: Set<String>
    private let remove: PromiseRemove?
    @State private var model: PromisePageModel
    @Environment(\.windowInsets) private var insets

    public init(
        initial: PromiseDraft,
        limits: PromiseLimits,
        onDone: @escaping (PromiseDraft, @escaping () -> Void) -> Void,
        onClose: @escaping () -> Void,
        form: SprigForm = .sprig,
        taken: Set<String> = [],
        remove: PromiseRemove? = nil
    ) {
        self.init(
            model: PromisePageModel(initial: initial, limits: limits), limits: limits, onDone: onDone, onClose: onClose,
            form: form, taken: taken, remove: remove
        )
    }

    /// A page already in a state, for tests: a list open, or Sprig cheering.
    init(
        model: PromisePageModel,
        limits: PromiseLimits,
        onDone: @escaping (PromiseDraft, @escaping () -> Void) -> Void,
        onClose: @escaping () -> Void,
        form: SprigForm = .sprig,
        taken: Set<String> = [],
        remove: PromiseRemove? = nil
    ) {
        self.limits = limits
        self.onDone = onDone
        self.onClose = onClose
        self.form = form
        self.taken = taken
        self.remove = remove
        _model = State(initialValue: model)
    }

    public var body: some View {
        GeometryReader { page in
            let pageHeight = Double(page.size.height)
            VStack(alignment: .leading, spacing: 0) {
                header
                // The sentence, centred in the room between the header and Done; it scrolls when taller.
                GeometryReader { room in
                    KeptScroll {
                        VStack(alignment: .center, spacing: 0) {
                            Sentence(draft: model.draft, open: model.open, typing: model.typing, onOpen: model.onOpen, onType: model.onType)
                                // Where the sentence ends on the page, so an open list hangs under it.
                                .anchorPreference(key: SentenceBounds.self, value: .bounds) { $0 }
                            if let line = model.draft.line {
                                KeptText(line, style: DaybreakType.bodySmall, color: D.muted, fontWeight: .semiBold, textAlign: .center)
                                    .padding(.top, 18)
                                    .accessibilityIdentifier("promise_line")
                            }
                        }
                        .padding(.horizontal, 24).padding(.vertical, 16)
                        .frame(maxWidth: .infinity, minHeight: Double(room.size.height), alignment: .center)
                    }
                }
                footer
            }
            .statusBarsPadding()
            // An open list hangs under the sentence as drawn (padding and scroll included), and
            // may reach down over Done, as the mockup's days list does.
            .overlayPreferenceValue(SentenceBounds.self) { anchor in
                if let list = model.open, let anchor {
                    let top = Double(page[anchor].maxY) + 4
                    ZStack(alignment: .topLeading) {
                        // A tap outside the list closes it, as a dropdown does. VoiceOver closes the
                        // list with its escape gesture or by picking.
                        Color.clear.contentShape(Rectangle()).onTapGesture(perform: model.dismissList).accessibilityHidden(true)
                        OptionsList(blank: list, options: model.options(list, limits: limits), limitLine: list == .days ? limits.line : nil) {
                            model.onPick(list, $0)
                        }
                        .frame(maxHeight: max(pageHeight - top - insets.navigationBars - 16, 144), alignment: .top)
                        .padding(.horizontal, 24)
                        .offset(y: min(top, pageHeight - 160))
                    }
                }
            }
            .overlay(alignment: .bottom) {
                if model.cheering { CheeringSprig(form: form) }
            }
        }
        .background(D.cream)
        .accessibilityIdentifier("promise_page")
        .accessibilityAction(.escape) { model.back(onClose) }
        .task(id: model.cheering) {
            guard model.cheering else { return }
            try? await Task.sleep(for: .milliseconds(promiseCheerMs))
            if !Task.isCancelled { model.close(onClose) }
        }
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 0) {
            KeptText(PromiseCopy.label, style: DaybreakType.caption.copy(letterSpacing: .em(0.04)), color: D.muted, fontWeight: .extraBold)
                .accessibilityIdentifier("promise_label")
                .frame(maxWidth: .infinity, alignment: .leading)
            QuietButton(text: PromiseCopy.cancel, onClick: { model.cancel(onClose) }, color: D.muted, enabled: !model.cheering)
                .accessibilityIdentifier("promise_cancel")
        }
        .padding(EdgeInsets(top: 12, leading: 24, bottom: 0, trailing: 12))
    }

    /// While Sprig cheers the footer keeps its place, invisible, so the sentence does not move.
    private var footer: some View {
        VStack(alignment: .center, spacing: 4) {
            PrimaryButton(text: PromiseCopy.done, onClick: { model.done(taken: taken, onDone: onDone) }, enabled: model.canDone(taken: taken))
                .accessibilityIdentifier("promise_done")
            if let remove {
                if remove.allowed {
                    QuietButton(text: remove.label, onClick: { model.remove(remove) }, color: D.danger).accessibilityIdentifier("promise_remove")
                } else if let note = remove.note {
                    KeptText(note, style: DaybreakType.caption, color: D.muted, textAlign: .center)
                        .frame(maxWidth: .infinity)
                        .padding(.top, 4)
                        .accessibilityIdentifier("promise_keep_one")
                }
            }
        }
        .frame(maxWidth: .infinity)
        .opacity(model.cheering ? 0 : 1)
        .allowsHitTesting(!model.cheering)
        .accessibilityHidden(model.cheering)
        .padding(EdgeInsets(top: 8, leading: 20, bottom: 24, trailing: 20))
        .navigationBarsPadding()
    }
}

/// Where the sentence is, handed up to the page that hangs the open list under it.
private struct SentenceBounds: PreferenceKey {
    static let defaultValue: Anchor<CGRect>? = nil

    static func reduce(value: inout Anchor<CGRect>?, nextValue: () -> Anchor<CGRect>?) {
        value = value ?? nextValue()
    }
}

/// Sprig rising from the bottom edge and cheering; with reduce motion it is simply there.
private struct CheeringSprig: View {
    let form: SprigForm
    @State private var risen = false
    @Environment(\.localReduceMotion) private var reduce

    var body: some View {
        SprigView(form: form, pose: .cheer)
            .frame(width: 220, height: 220)
            .accessibilityIdentifier("promise_sprig")
            .offset(y: risen || reduce ? 40 : 240)
            .animation(keptTween(reduceMotion: reduce, durationMillis: Motion.riseMs, easing: Motion.RiseEasing), value: risen)
            .navigationBarsPadding()
            .onAppear { risen = true }
    }
}

private let sentenceStyle = DaybreakType.headline.copy(fontSize: 40, lineHeight: 50, letterSpacing: .em(-0.02))

/// The sentence: words and blanks flowing centred, 40/800. A blank is purple with a 3pt underline
/// and a small chevron, and is a button that VoiceOver reads with its value. "Something else…"
/// makes the activity a text field (with the chevron beside it to open the list again).
private struct Sentence: View {
    let draft: PromiseDraft
    let open: PromiseBlank?
    let typing: Bool
    let onOpen: (PromiseBlank) -> Void
    let onType: (String) -> Void

    private enum Piece {
        case word(String)
        case blank(blank: PromiseBlank, value: String, after: String)
    }

    private var pieces: [Piece] {
        draft.parts.flatMap { part -> [Piece] in
            switch part {
            case .words(let text): text.split(separator: " ").map { .word(String($0)) }
            case .blank(let blank, let value, let after): [.blank(blank: blank, value: value, after: after)]
            }
        }
    }

    var body: some View {
        SettingsFlowRow(arrangement: .center, spacing: 10, lineSpacing: 2) {
            ForEach(Array(pieces.enumerated()), id: \.offset) { _, piece in
                switch piece {
                case .word(let word):
                    KeptText(word, style: sentenceStyle, color: D.ink)
                case .blank(let blank, let value, let after):
                    HStack(alignment: .bottom, spacing: 0) {
                        if blank == .activity, typing {
                            ActivityField(draft: draft, open: open == .activity, onType: onType, onOpen: { onOpen(.activity) })
                        } else {
                            BlankButton(blank: blank, value: value, open: open == blank, onClick: { onOpen(blank) })
                        }
                        if !after.isEmpty { KeptText(after, style: sentenceStyle, color: D.ink) }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity)
        .accessibilityIdentifier("promise_sentence")
    }
}

extension View {
    /// The purple underline under a blank: 3pt, along the bottom edge.
    fileprivate func underline() -> some View {
        overlay(alignment: .bottom) { Rectangle().fill(D.purple).frame(height: 3).allowsHitTesting(false) }
    }
}

struct BlankButton: View {
    let blank: PromiseBlank
    let value: String
    let open: Bool
    let onClick: () -> Void

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 6, style: .circular)
        Button(action: onClick) {
            HStack(alignment: .center, spacing: 0) {
                // The value takes the room first, as in an Android row; it is never squeezed for the chevron.
                KeptText(value, style: sentenceStyle, color: D.purple).layoutPriority(1)
                Icon(DaybreakIcons.Chevron, tint: D.purple).frame(width: 14, height: 14).rotationEffect(.degrees(90))
                    .padding(EdgeInsets(top: 8, leading: 2, bottom: 0, trailing: 0))
            }
            .padding(.horizontal, 2)
            .frame(minWidth: 48, minHeight: 48, alignment: .leading)
            .background(open ? D.purpleTint : .clear)
            .underline()
            .clipShape(shape)
        }
        .buttonStyle(PressTint(shape: shape, color: D.purple))
        .accessibilityElement()
        .accessibilityLabel(value)
        .accessibilityValue(blank.label)
        .accessibilityHint("Change \(blank.label.lowercased())")
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("promise_blank_\(Self.tag(blank))")
    }

    static func tag(_ blank: PromiseBlank) -> String {
        switch blank {
        case .activity: "activity"
        case .amount: "amount"
        case .unit: "unit"
        case .days: "days"
        }
    }
}

/// "Something else…": the activity typed in place, with the chevron beside it to go back to the list.
private struct ActivityField: View {
    let draft: PromiseDraft
    let open: Bool
    let onType: (String) -> Void
    let onOpen: () -> Void
    @FocusState private var focused: Bool
    @Environment(\.keptStaticRender) private var staticRender

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 6, style: .circular)
        HStack(alignment: .center, spacing: 0) {
            field
                .frame(minWidth: 60, minHeight: 48, alignment: .leading)
                .padding(.horizontal, 4)
            Button(action: onOpen) {
                Icon(DaybreakIcons.Chevron, tint: D.purple).frame(width: 16, height: 16).rotationEffect(.degrees(90))
                    .frame(width: 48, height: 48)
                    .background(open ? D.purpleTint : .clear)
            }
            .buttonStyle(PressTint(shape: Rectangle(), color: D.purple))
            .accessibilityLabel("\(PromiseCopy.activity) list")
            .accessibilityIdentifier("promise_blank_activity")
        }
        .background(D.purpleTint)
        .underline()
        .clipShape(shape)
    }

    @ViewBuilder private var field: some View {
        if staticRender {
            // A picture of the page cannot hold a live text field: what the field shows, as text.
            KeptText(
                draft.activity.isEmpty ? PromiseCopy.placeholder : draft.activity, style: sentenceStyle,
                color: draft.activity.isEmpty ? D.purpleDone : D.purple, softWrap: false, maxLines: 1
            )
        } else {
            TextField(
                "", text: Binding(get: { draft.activity }, set: { onType($0) }),
                prompt: Text(PromiseCopy.placeholder).foregroundStyle(D.purpleDone)
            )
            .keptTextStyle(sentenceStyle)
            .foregroundStyle(D.purple)
            .tint(D.purple)
            .fixedSize(horizontal: true, vertical: false)
            .focused($focused)
            .submitLabel(.done)
            .onSubmit { focused = false }
            #if os(iOS)
            .textInputAutocapitalization(.never)
            #endif
            .accessibilityLabel(PromiseCopy.activity)
            .accessibilityIdentifier("promise_activity_field")
            .onAppear { focused = true }
        }
    }
}

/// One list's options for `blank`: a white card, radius 22, the current one ticked on purple tint.
/// The options scroll when the list is taller than the room under the sentence; the limit line
/// stays in view under them.
private struct OptionsList: View {
    let blank: PromiseBlank
    let options: [PromiseOption]
    let limitLine: String?
    let onPick: (PromiseOption) -> Void

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 22, style: .circular)
        VStack(alignment: .leading, spacing: 0) {
            ViewThatFits(in: .vertical) {
                rows
                KeptScroll { rows }
            }
            if let limitLine {
                Rectangle().fill(D.line).frame(height: 1).padding(.horizontal, 20)
                KeptText(limitLine, style: DaybreakType.caption, color: D.muted, fontWeight: .semiBold)
                    .padding(EdgeInsets(top: 8, leading: 22, bottom: 14, trailing: 22))
                    .accessibilityIdentifier("promise_limit")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(D.white, in: shape)
        .overlay { shape.strokeBorder(D.purpleDone, lineWidth: 2).allowsHitTesting(false) }
        .clipShape(shape)
        .accessibilityIdentifier("promise_list_\(BlankButton.tag(blank))")
    }

    private var rows: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(options, id: \.tag) { option in
                Option(option: option) { onPick(option) }
            }
        }
        .padding(8)
    }
}

private struct Option: View {
    let option: PromiseOption
    let onClick: () -> Void

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 14, style: .circular)
        let ink: Color = !option.enabled ? D.disabled : option.selected || option.accent ? D.purple : D.ink
        Button(action: onClick) {
            HStack(alignment: .center, spacing: 10) {
                KeptText(option.label, style: DaybreakType.rowTitle, color: ink, fontWeight: option.selected ? .extraBold : .bold)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if let hint = option.hint {
                    KeptText(hint, style: DaybreakType.caption, color: D.muted, fontWeight: .semiBold, maxLines: 1).fixedSize()
                }
                if option.selected { Icon(DaybreakIcons.Check, tint: D.purple).frame(width: 14, height: 14) }
            }
            .padding(.horizontal, 14).padding(.vertical, 8)
            .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
            .background(option.selected ? D.purpleTint : .clear, in: shape)
            .clipShape(shape)
        }
        .buttonStyle(PressTint(shape: shape))
        .disabled(!option.enabled)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(option.selected ? [.isButton, .isSelected] : .isButton)
        .accessibilityIdentifier(option.tag)
    }
}
