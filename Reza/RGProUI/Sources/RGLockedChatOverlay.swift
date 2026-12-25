// MARK: Regram — Per-chat Face ID / Passcode lock overlay.
import Foundation
import UIKit
import LocalAuthentication
import RGSimpleSettings
import RGStrings

public final class RGLockedChatGate {
    private var unlocked = false
    private var authenticating = false
    private var didAutoPrompt = false
    private weak var overlayView: UIVisualEffectView?
    private var currentLang: String = "vi"

    public init() {}

    public func ensureOverlayIfNeeded(peerId: Int64, in hostView: UIView, lang: String, autoPrompt: Bool) {
        self.currentLang = lang
        guard RGSimpleSettings.shared.isPeerLocked(peerId), !self.unlocked else {
            self.removeOverlay()
            return
        }
        if self.overlayView == nil {
            let blur = UIVisualEffectView(effect: UIBlurEffect(style: .systemMaterial))
            blur.frame = hostView.bounds
            blur.autoresizingMask = [.flexibleWidth, .flexibleHeight]

            let stack = UIStackView()
            stack.axis = .vertical
            stack.alignment = .center
            stack.spacing = 14
            stack.translatesAutoresizingMaskIntoConstraints = false

            let iconConfig = UIImage.SymbolConfiguration(pointSize: 44, weight: .medium)
            let iconView = UIImageView(image: UIImage(systemName: "lock.shield.fill", withConfiguration: iconConfig))
            iconView.tintColor = .label

            let titleLabel = UILabel()
            titleLabel.text = "LockedChat.OverlayTitle".i18n(lang)
            titleLabel.font = .preferredFont(forTextStyle: .headline)
            titleLabel.textColor = .label
            titleLabel.textAlignment = .center

            let button = UIButton(type: .system)
            button.setTitle("LockedChat.UnlockButton".i18n(lang), for: .normal)
            button.titleLabel?.font = .preferredFont(forTextStyle: .body)
            button.addTarget(self, action: #selector(self.handleUnlockTap), for: .touchUpInside)

            stack.addArrangedSubview(iconView)
            stack.addArrangedSubview(titleLabel)
            stack.addArrangedSubview(button)

            blur.contentView.addSubview(stack)
            NSLayoutConstraint.activate([
                stack.centerXAnchor.constraint(equalTo: blur.contentView.centerXAnchor),
                stack.centerYAnchor.constraint(equalTo: blur.contentView.centerYAnchor),
                stack.leadingAnchor.constraint(greaterThanOrEqualTo: blur.contentView.leadingAnchor, constant: 24),
                stack.trailingAnchor.constraint(lessThanOrEqualTo: blur.contentView.trailingAnchor, constant: -24)
            ])

            hostView.addSubview(blur)
            self.overlayView = blur
        } else if let overlay = self.overlayView {
            hostView.bringSubviewToFront(overlay)
        }

        if autoPrompt && !self.didAutoPrompt {
            self.didAutoPrompt = true
            self.promptUnlock()
        }
    }

    @objc private func handleUnlockTap() {
        self.promptUnlock()
    }

    private func promptUnlock() {
        guard !self.authenticating, !self.unlocked else { return }
        self.authenticating = true
        let context = LAContext()
        var error: NSError?
        let reason = "LockedChat.Reason".i18n(self.currentLang)
        if context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error) {
            context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason) { [weak self] success, _ in
                DispatchQueue.main.async {
                    guard let self else { return }
                    self.authenticating = false
                    if success {
                        self.unlocked = true
                        self.removeOverlay()
                    }
                }
            }
        } else {
            self.authenticating = false
            self.unlocked = true
            self.removeOverlay()
        }
    }

    private func removeOverlay() {
        guard let overlay = self.overlayView else { return }
        self.overlayView = nil
        UIView.animate(withDuration: 0.2, animations: {
            overlay.alpha = 0
        }, completion: { _ in
            overlay.removeFromSuperview()
        })
    }
}
