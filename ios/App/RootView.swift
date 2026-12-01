import KeptUI
import SwiftUI

/// Stand-in for the app shell until the screens milestone: the welcome screen's sky and text, which
/// is enough to see the fonts and colours arrive. No navigation, no Sprig, no button yet.
struct RootView: View {
    var body: some View {
        ZStack(alignment: .topLeading) {
            Sky.dawn.ignoresSafeArea()
            VStack(alignment: .leading, spacing: 0) {
                Text("KEPT")
                    .font(KeptFont.extrabold.font(size: 15))
                    .kerning(1.2)
                Text("Habits first. Phone after.")
                    .font(KeptFont.displayExtrabold.font(size: 52))
                    .kerning(-0.03 * 52)
                    .padding(.top, 28)
                Text("Your apps stay locked until today's habits are done.")
                    .font(KeptFont.medium.font(size: 18))
                    .padding(.top, 24)
                    .padding(.trailing, 48)
            }
            .foregroundStyle(DaybreakColors.ink)
            .padding(.horizontal, 28)
            .padding(.top, 72)
        }
    }
}

#Preview {
    RootView()
}
