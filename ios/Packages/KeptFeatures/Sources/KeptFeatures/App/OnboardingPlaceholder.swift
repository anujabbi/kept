import KeptUI
import SwiftUI

// TEMPORARY: stands in until the real onboarding (Onboarding/OnboardingScreen.swift) is merged.
// Delete this file then.
struct OnboardingScreen: View {
    let deps: Dependencies
    let onDone: () -> Void

    var body: some View {
        VStack(spacing: 24) {
            KeptText("Onboarding is not merged yet.", style: DaybreakType.section, color: DaybreakColors.ink)
            PrimaryButton(text: "Seed demo data", onClick: {
                Task {
                    try? await deps.seeder.seedIfNeeded()
                    onDone()
                }
            })
        }
        .padding(24)
    }
}
