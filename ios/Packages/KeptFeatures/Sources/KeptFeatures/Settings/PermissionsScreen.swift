// Port of feature/settings/PermissionsScreen.kt.

import KeptCore
import KeptData
import KeptUI
import SwiftUI

private typealias D = DaybreakColors

// Android's `PermissionCardInfo` and `permissionCards` (usage access, overlay, notifications,
// battery, camera) have no counterpart. The iPhone's cards are `RequiredPermissions.cards` (Screen
// Time, notifications, camera), worded by `IPhoneCopy`.

/// "Let KEPT do its job" is onboarding step 6.
public let permissionsStep = 6

/// Whether each permission is granted, read again every time the screen comes back to the front
/// (Android's `rememberPermissionStates`). On iPhone the answer has to be awaited, so nothing is
/// known until the first read.
@MainActor @Observable
final class PermissionStates {
    /// Nil until the first read.
    private(set) var states: [PermissionKind: Bool]?

    var loaded: Bool { states != nil }

    /// Not granted, or not read yet.
    func granted(_ kind: PermissionKind) -> Bool { states?[kind] ?? false }

    /// How many are off; none until the first read, so nothing flashes red on the way in.
    var off: Int { states?.values.filter { !$0 }.count ?? 0 }

    func refresh(perms: any PermissionsSource, kinds: [PermissionKind]) async {
        var read: [PermissionKind: Bool] = [:]
        for kind in kinds { read[kind] = await perms.granted(kind) }
        states = read
    }

    /// One Grant tap: asks, reads every card again, and reports that one tap's answer, which is
    /// what the card shows now (issue #10).
    func grant(_ kind: PermissionKind, perms: any PermissionsSource, kinds: [PermissionKind], onAnswer: (PermissionKind, Bool) -> Void) async {
        _ = await perms.request(kind)
        await refresh(perms: perms, kinds: kinds)
        onAnswer(kind, granted(kind))
    }
}

/// Settings → Permissions (`A13-Permissions-settings`): the shared body in settings mode, every permission.
public struct PermissionsScreen: View {
    private let onBack: () -> Void
    @State private var vm: SettingsViewModel

    public init(deps: Dependencies, onBack: @escaping () -> Void) {
        self.onBack = onBack
        _vm = State(initialValue: SettingsViewModel(deps: deps))
    }

    public var body: some View {
        PermissionsBody(mode: .settings, perms: vm.permissions, kinds: PermissionKind.allCases, onAnswer: vm.reportPermissionAnswer, onBack: onBack)
    }
}

/// "Let KEPT do its job" (`A13-Permissions`, prop `mode`): one card per permission in `kinds`
/// with its tag and "Grant", or a green check once granted. Grant asks the system (or opens
/// Settings when the system will not ask again); the cards read `perms` again when the answer
/// is in, when the page appears and when the app returns to the front, and `onAnswer` reports
/// that one tap's answer (issue #10).
///
/// In onboarding mode the footer's button reads "Continue without the lock" while any of
/// `RequiredPermissions.onboardingGate` is missing, with its red line under it. In settings
/// mode there is no footer and the page ends with the "hollow day" note.
public struct PermissionsBody: View {
    private let mode: BodyMode
    private let perms: any PermissionsSource
    private let kinds: [PermissionKind]
    private let onAnswer: (PermissionKind, Bool) -> Void
    private let onBack: () -> Void
    private let onContinue: () -> Void
    @State private var states = PermissionStates()
    @Environment(\.scenePhase) private var scenePhase

    public init(
        mode: BodyMode,
        perms: any PermissionsSource,
        kinds: [PermissionKind],
        /// Called once per Grant tap, with the answer the user gave (issue #10).
        onAnswer: @escaping (PermissionKind, Bool) -> Void,
        onBack: @escaping () -> Void,
        onContinue: @escaping () -> Void = {}
    ) {
        self.mode = mode
        self.perms = perms
        self.kinds = kinds
        self.onAnswer = onAnswer
        self.onBack = onBack
        self.onContinue = onContinue
    }

    public var body: some View {
        PermissionsContent(
            mode: mode,
            // Until the first read there is nothing true to show on a card.
            kinds: states.loaded ? kinds : [],
            granted: states.granted,
            onGrant: { kind in Task { await states.grant(kind, perms: perms, kinds: kinds, onAnswer: onAnswer) } },
            onBack: onBack,
            onContinue: onContinue
        )
        .task(id: scenePhase) {
            if scenePhase == .active { await states.refresh(perms: perms, kinds: kinds) }
        }
    }
}

/// What one permission card shows (`A13`): its name and reason, its tag and the tag's colours, and
/// the card's border, amber while a required permission is missing.
struct PermissionCardInfo: Equatable {
    var kind: PermissionKind
    var title: String
    var why: String
    var granted: Bool
    var tag: String
    var tagBackground: Color
    var tagInk: Color
    var ring: Color

    static func of(kind: PermissionKind, granted: Bool) -> PermissionCardInfo {
        let required = RequiredPermissions.onboardingGate.contains(kind)
        let (background, ink): (Color, Color) = if granted {
            (D.openTint, D.openInk)
        } else if required {
            (D.amberTint, D.amberLabel)
        } else {
            (D.purplePale, D.purpleInk)
        }
        return PermissionCardInfo(
            kind: kind, title: IPhoneCopy.permissionTitle(kind), why: IPhoneCopy.permissionWhy(kind), granted: granted,
            tag: RequiredPermissions.tag(kind: kind, granted: granted), tagBackground: background, tagInk: ink,
            ring: !granted && required ? D.requiredRing : D.lineSoft
        )
    }
}

/// `PermissionsBody` without the permissions source, so tests can render it.
struct PermissionsContent: View {
    let mode: BodyMode
    let kinds: [PermissionKind]
    let granted: (PermissionKind) -> Bool
    let onGrant: (PermissionKind) -> Void
    let onBack: () -> Void
    let onContinue: () -> Void

    /// The cards in the order they show.
    static func cards(kinds: [PermissionKind], granted: (PermissionKind) -> Bool) -> [PermissionCardInfo] {
        RequiredPermissions.cards.filter(kinds.contains).map { PermissionCardInfo.of(kind: $0, granted: granted($0)) }
    }

    var body: some View {
        if mode.hasFooter {
            let missing = RequiredPermissions.missing(kinds: RequiredPermissions.onboardingGate, granted: granted)
            StepPage(
                header: mode.header(step: permissionsStep, onBack: onBack),
                title: OnboardingCopy.permissionsTitle,
                line: IPhoneCopy.permissionsLine,
                footer: {
                    PrimaryButton(
                        text: RequiredPermissions.continueLabel(missing), onClick: onContinue,
                        containerColor: missing.isEmpty ? D.ink : D.muted
                    )
                    .accessibilityIdentifier("onboarding_next")
                    if let warning = RequiredPermissions.onboardingWarning(missing) {
                        KeptText(warning, style: DaybreakType.caption, color: D.danger, fontWeight: .semiBold, textAlign: .center)
                            .frame(maxWidth: .infinity)
                            .accessibilityIdentifier("onboarding_permissions_warning")
                    }
                },
                body: { cards }
            )
            .accessibilityIdentifier("onboarding_permissions")
        } else {
            StepPage(header: mode.header(step: permissionsStep, onBack: onBack), title: OnboardingCopy.permissionsTitle, line: IPhoneCopy.permissionsLine) {
                cards
                KeptText(IPhoneCopy.permissionsHollow, style: DaybreakType.caption, color: D.muted)
                    .padding(EdgeInsets(top: 6, leading: 4, bottom: 0, trailing: 4))
            }
            .accessibilityIdentifier("settings_permissions")
        }
    }

    @ViewBuilder private var cards: some View {
        ForEach(Self.cards(kinds: kinds, granted: granted), id: \.kind) { card in
            PermissionCard(card: card) { onGrant(card.kind) }
        }
    }
}

/// One permission (`A13`): a white radius-22 card, its border amber while a required one is
/// missing; the name 16/700 with its tag (22pt, 11/800), the reason 13/1.35 in muted; on the
/// right "Grant" (40pt ink pill, 48pt to touch) or a 36pt green check.
private struct PermissionCard: View {
    let card: PermissionCardInfo
    let onGrant: () -> Void

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 22, style: .circular)
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                SettingsFlowRow(spacing: 8, lineSpacing: 3) {
                    KeptText(card.title, style: DaybreakType.rowTitle, color: D.ink).flowAlignment(.center)
                    KeptText(
                        card.tag, style: DaybreakType.smallLabel.copy(fontSize: 11, lineHeight: 14), color: card.tagInk,
                        fontWeight: .extraBold, maxLines: 1
                    )
                    .fixedSize()
                    .accessibilityIdentifier("permission_tag_\(card.kind.eventValue)")
                    .padding(.horizontal, 8).padding(.vertical, 3)
                    .frame(minHeight: 22)
                    .background(card.tagBackground, in: RoundedRectangle(cornerRadius: 11, style: .circular))
                    .flowAlignment(.center)
                }
                KeptText(card.why, style: DaybreakType.caption.copy(lineHeight: 13 * 1.35), color: D.muted)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if card.granted {
                Circle().fill(D.greenBright).frame(width: 36, height: 36)
                    .overlay { Icon(DaybreakIcons.Check, tint: D.white).frame(width: 18, height: 18) }
                    .accessibilityElement()
                    .accessibilityLabel("\(card.title) granted")
            } else {
                Button(action: onGrant) {
                    KeptText(OnboardingCopy.grant, style: DaybreakType.bodySmall, color: D.cream, fontWeight: .bold, maxLines: 1)
                        .fixedSize()
                        .padding(.horizontal, 16).padding(.vertical, 8)
                        .frame(minHeight: 40)
                        .background(D.ink, in: RoundedRectangle(cornerRadius: 20, style: .circular))
                        .frame(minWidth: 48, minHeight: 48)
                }
                .buttonStyle(PressTint(shape: RoundedRectangle(cornerRadius: 20, style: .circular), color: D.cream))
                .accessibilityLabel("Grant \(card.title.lowercased())")
                .accessibilityIdentifier("permission_grant_\(card.kind.eventValue)")
            }
        }
        .padding(EdgeInsets(top: 14, leading: 16, bottom: 14, trailing: 14))
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(D.white, in: shape)
        .overlay { shape.strokeBorder(card.ring, lineWidth: 1.5).allowsHitTesting(false) }
        .clipShape(shape)
        .accessibilityIdentifier("permission_\(card.kind.eventValue)")
    }
}

/// Whether this device can take a photo at all: the Simulator and a Mac cannot. Onboarding asks
/// before it offers the camera permission.
@MainActor public func hasCamera() -> Bool { PhotoProofCamera.isAvailable }
