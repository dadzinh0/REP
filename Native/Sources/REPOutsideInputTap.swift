import SwiftUI
import UIKit

// Observe outside taps without competing with text selection, scrolling, or SwiftUI button gestures.
struct REPOutsideInputTap: UIViewRepresentable {
    var enabled = true
    let dismiss: () -> Void
    func makeCoordinator() -> Coordinator { Coordinator(dismiss: dismiss) }
    func makeUIView(context: Context) -> ObserverView {
        let view = ObserverView()
        view.isUserInteractionEnabled = false
        view.windowChanged = { [weak coordinator = context.coordinator] window in coordinator?.attach(to: window) }
        return view
    }
    func updateUIView(_ view: ObserverView, context: Context) { context.coordinator.dismiss = dismiss; context.coordinator.enabled = enabled }
    static func dismantleUIView(_ view: ObserverView, coordinator: Coordinator) { coordinator.attach(to: nil) }
    final class ObserverView: UIView {
        var windowChanged: ((UIWindow?) -> Void)?
        override func didMoveToWindow() { super.didMoveToWindow(); windowChanged?(window) }
    }
    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        var enabled = false
        var dismiss: () -> Void
        private weak var observedWindow: UIWindow?
        private lazy var tap: UITapGestureRecognizer = {
            let recognizer = UITapGestureRecognizer(target: self, action: #selector(outsideTap))
            recognizer.cancelsTouchesInView = false
            recognizer.delaysTouchesBegan = false
            recognizer.delegate = self
            return recognizer
        }()
        init(dismiss: @escaping () -> Void) { self.dismiss = dismiss }
        func attach(to window: UIWindow?) {
            guard observedWindow !== window else { return }
            observedWindow?.removeGestureRecognizer(tap)
            observedWindow = window
            window?.addGestureRecognizer(tap)
        }
        @objc private func outsideTap() { dismiss() }
        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
            guard enabled else { return false }
            var candidate = touch.view
            while let view = candidate {
                if view is UITextField || view is UITextView || view is UIControl || view.accessibilityTraits.contains(.button) { return false }
                candidate = view.superview
            }
            return true
        }
        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool { true }
    }
}
