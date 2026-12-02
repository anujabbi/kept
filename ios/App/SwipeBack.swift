import UIKit

/// Every page hides the system navigation bar and draws its own header. UIKit switches the
/// swipe-from-the-left-edge "back" gesture off along with the bar; this switches it back on
/// whenever there is a page to go back to.
extension UINavigationController: @retroactive UIGestureRecognizerDelegate {
    override open func viewDidLoad() {
        super.viewDidLoad()
        interactivePopGestureRecognizer?.delegate = self
    }

    public func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        viewControllers.count > 1
    }
}
