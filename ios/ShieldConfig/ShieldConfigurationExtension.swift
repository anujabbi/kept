import Foundation
import KeptCore
import KeptLockCore
import ManagedSettings
import ManagedSettingsUI
import UIKit

/// Decides how Apple's shield looks over a locked app or site: the lock screen's night sky,
/// Sprig, and the Android lock screen's words (docs/ios/IOS-PLAN.md, "Lock on iPhone", 3).
///
/// It is asked every time a shield is drawn and has little memory, so it reads two small files
/// from the App Group (`ShieldSurface`): the words `LockEnforcer.refresh()` last wrote, and the
/// Sprig the app last drew. It opens no database and runs no rule. With no words written yet it
/// says what the daily lock says; with no Sprig drawn yet it shows the Bloom bundled here.
final class ShieldConfigurationExtension: ShieldConfigurationDataSource {
    override func configuration(shielding application: Application) -> ShieldConfiguration {
        shield(over: application.localizedDisplayName)
    }

    override func configuration(shielding application: Application, in category: ActivityCategory) -> ShieldConfiguration {
        shield(over: application.localizedDisplayName)
    }

    override func configuration(shielding webDomain: WebDomain) -> ShieldConfiguration {
        shield(over: webDomain.domain)
    }

    override func configuration(shielding webDomain: WebDomain, in category: ActivityCategory) -> ShieldConfiguration {
        shield(over: webDomain.domain)
    }

    /// `name` is the locked app's name or the site's domain, or nil when Apple gives none: the
    /// title then reads "This app can wait." (`LockCopy.unknownApp`).
    private func shield(over name: String?) -> ShieldConfiguration {
        let surface = ShieldSurface.shared
        let face = surface?.readFace() ?? .habits
        return ShieldConfiguration(
            backgroundBlurStyle: .dark,
            backgroundColor: UIColor(argb: ShieldPalette.background),
            icon: sprig(face.icon, in: surface),
            title: ShieldConfiguration.Label(text: face.title(app: name), color: UIColor(argb: ShieldPalette.title)),
            subtitle: ShieldConfiguration.Label(text: face.line, color: UIColor(argb: ShieldPalette.subtitle)),
            primaryButtonLabel: ShieldConfiguration.Label(text: IPhoneCopy.shieldOpenKept, color: UIColor(argb: ShieldPalette.primaryButtonLabel)),
            primaryButtonBackgroundColor: UIColor(argb: ShieldPalette.primaryButton),
            secondaryButtonLabel: ShieldConfiguration.Label(text: IPhoneCopy.shieldNotNow, color: UIColor(argb: ShieldPalette.secondaryButtonLabel))
        )
    }

    /// The Sprig the app drew, or the one bundled with this extension.
    private func sprig(_ icon: ShieldIcon, in surface: ShieldSurface?) -> UIImage? {
        let drawn = surface.map { $0.iconURL(icon) }
        let bundled = Bundle.main.url(forResource: icon.fileName, withExtension: nil)
        for url in [drawn, bundled].compactMap({ $0 }) {
            if let data = try? Data(contentsOf: url), let image = UIImage(data: data, scale: ShieldIconSpec.scale) { return image }
        }
        return nil
    }
}

extension UIColor {
    /// A colour from a 0xAARRGGBB literal, as `ShieldPalette` writes them.
    fileprivate convenience init(argb: UInt32) {
        self.init(
            red: CGFloat((argb >> 16) & 0xFF) / 255, green: CGFloat((argb >> 8) & 0xFF) / 255, blue: CGFloat(argb & 0xFF) / 255,
            alpha: CGFloat((argb >> 24) & 0xFF) / 255
        )
    }
}
