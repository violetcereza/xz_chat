import SwiftUI
import UIKit

/// Keeps the system's interactive edge-pop available with our hidden navigation bar.
struct ConversationBackGesture: UIViewControllerRepresentable {
    func makeUIViewController(context: Context) -> Controller { Controller() }

    func updateUIViewController(_ controller: Controller, context: Context) {}

    static func dismantleUIViewController(_ controller: Controller, coordinator: ()) {
        controller.restoreGesture()
    }

    final class Controller: UIViewController, UIGestureRecognizerDelegate {
        private weak var installedGesture: UIGestureRecognizer?
        private weak var previousDelegate: (any UIGestureRecognizerDelegate)?
        private var previousEnabled = true

        override func loadView() {
            view = UIView()
            view.isUserInteractionEnabled = false
        }

        override func viewDidAppear(_ animated: Bool) {
            super.viewDidAppear(animated)
            guard let gesture = navigationController?.interactivePopGestureRecognizer,
                  installedGesture !== gesture else { return }
            installedGesture = gesture
            previousDelegate = gesture.delegate
            previousEnabled = gesture.isEnabled
            gesture.delegate = self
            gesture.isEnabled = true
        }

        override func viewDidDisappear(_ animated: Bool) {
            super.viewDidDisappear(animated)
            restoreGesture()
        }

        func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
            guard let navigationController else { return false }
            return navigationController.viewControllers.count > 1
                && navigationController.transitionCoordinator == nil
                && navigationController.presentedViewController == nil
        }

        func restoreGesture() {
            if let gesture = installedGesture, gesture.delegate === self {
                gesture.delegate = previousDelegate
                gesture.isEnabled = previousEnabled
            }
            installedGesture = nil
            previousDelegate = nil
        }
    }
}
