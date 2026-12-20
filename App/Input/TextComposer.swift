import Observation
import RemoteCore
import UIKit

/// Connects the iOS keyboard to the computer. Text an input method is still composing is only shown, not sent.
@MainActor
@Observable
final class TextComposer {
    private(set) var isActive = false
    private(set) var preview = ""
    var sticky: KeyModifiers = []
    @ObservationIgnored weak var session: RemoteSession?
    @ObservationIgnored weak var field: ComposerField?
    @ObservationIgnored private var synced = ""

    func toggleKeyboard() {
        if isActive { hide() } else { field?.becomeFirstResponder() }
    }

    func hide() { field?.resignFirstResponder() }

    func toggle(_ modifier: KeyModifiers) { sticky.formSymmetricDifference(modifier) }

    /// A key that moves the caret makes the hidden field out of date, so the field starts over.
    func tap(_ code: String) {
        startOver()
        session?.input?.tap(code, with: sticky)
        sticky = []
    }

    func startOver() {
        field?.commitAndClear()
        synced = ""
        preview = ""
    }

    // MARK: From the field

    fileprivate func activeChanged(_ isActive: Bool) {
        self.isActive = isActive
        if !isActive {
            synced = ""
            preview = ""
            sticky = []
        }
    }

    fileprivate func composing(_ text: String) { preview = text }

    /// Returns true when the text was used as a shortcut and the field has to be emptied.
    fileprivate func textChanged(to text: String) -> Bool {
        preview = ""
        let edit = TextEdit(from: synced, to: text)
        synced = text
        for _ in 0..<edit.deleteCount { session?.input?.tap("Backspace") }
        guard !edit.insertion.isEmpty else { return false }
        if !sticky.isEmpty, edit.insertion.count == 1, let character = edit.insertion.first,
           let stroke = KeyCode.stroke(for: character) {
            session?.input?.tap(stroke.code, with: stroke.needsShift ? sticky.union(.shift) : sticky)
            sticky = []
            synced = ""
            return true
        }
        session?.type(edit.insertion)
        return false
    }

    fileprivate func backspaceOnEmptyField() {
        session?.input?.tap("Backspace", with: sticky)
        sticky = []
    }
}

/// Invisible field that receives what the iOS keyboard types, including Vietnamese input.
final class ComposerField: UITextField, UITextFieldDelegate {
    private let composer: TextComposer

    init(composer: TextComposer) {
        self.composer = composer
        super.init(frame: CGRect(x: 0, y: 0, width: 1, height: 1))
        alpha = 0.01
        isAccessibilityElement = false
        autocorrectionType = .no
        spellCheckingType = .no
        autocapitalizationType = .none
        smartQuotesType = .no
        smartDashesType = .no
        smartInsertDeleteType = .no
        delegate = self
        addTarget(self, action: #selector(edited), for: .editingChanged)
        composer.field = self
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    @objc private func edited() {
        if let range = markedTextRange {
            composer.composing(text(in: range) ?? "")
        } else if composer.textChanged(to: text ?? "") {
            text = ""
        }
    }

    func commitAndClear() {
        unmarkText()
        let current = text ?? ""
        if !current.isEmpty { _ = composer.textChanged(to: current) }
        text = ""
    }

    override func deleteBackward() {
        let wasEmpty = !hasText
        super.deleteBackward()
        if wasEmpty { composer.backspaceOnEmptyField() }
    }

    func textFieldShouldReturn(_ field: UITextField) -> Bool {
        composer.tap("Enter")
        return false
    }

    func textFieldDidBeginEditing(_ field: UITextField) { composer.activeChanged(true) }

    func textFieldDidEndEditing(_ field: UITextField) {
        text = ""
        composer.activeChanged(false)
    }
}
