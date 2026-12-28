// Copyright (C) 2026 Fairshare contributors
// SPDX-License-Identifier: GPL-3.0-only

import UIKit
import UniformTypeIdentifiers

final class ShareViewController: UIViewController {
    private let message = UILabel()
    private let confirm = UIButton(type: .system)
    private var statement: DKBStatement?
    private var scope: String?

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground
        let title = UILabel()
        title.text = "Fairshare · Umsätze"
        title.font = .preferredFont(forTextStyle: .title2)
        message.numberOfLines = 0
        message.text = "Datei wird geprüft …"
        confirm.setTitle("Zur Prüfung übernehmen", for: .normal)
        confirm.isHidden = true
        confirm.addTarget(self, action: #selector(submit), for: .touchUpInside)
        let cancel = UIButton(type: .system)
        cancel.setTitle("Abbrechen", for: .normal)
        cancel.addTarget(self, action: #selector(close), for: .touchUpInside)
        let stack = UIStackView(arrangedSubviews: [title, message, confirm, cancel])
        stack.axis = .vertical
        stack.spacing = 20
        stack.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: view.layoutMarginsGuide.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: view.layoutMarginsGuide.trailingAnchor),
            stack.centerYAnchor.constraint(equalTo: view.centerYAnchor)
        ])
        do {
            scope = try StatementInbox.activeScope()
            guard let item = extensionContext?.inputItems.first as? NSExtensionItem,
                  let provider = item.attachments?.first,
                  let type = [UTType.pdf, .commaSeparatedText].first(where: {
                      provider.hasItemConformingToTypeIdentifier($0.identifier)
                  }) else { throw DKBStatement.Failure.format }
            provider.loadFileRepresentation(forTypeIdentifier: type.identifier) { [weak self] url, _ in
                // The provider owns the temporary file until this callback returns.
                let result = Result {
                    guard let url else { throw DKBStatement.Failure.format }
                    return try DKBStatement.read(url)
                }
                Task { @MainActor [weak self] in self?.show(result) }
            }
        } catch { message.text = error.localizedDescription }
    }

    private func show(_ result: Result<DKBStatement, Error>) {
        do {
            let value = try result.get()
            statement = value
            let bank = StatementBank.detect(iban: value.iban)?.rawValue ?? "Konto"
            let hint = scope.map(StatementInbox.notificationsEnabled) == true
                ? "Tippe anschließend auf die Mitteilung, um den Import in Fairshare zu prüfen."
                : "Öffne anschließend Fairshare, um die Umsätze zu prüfen. Unter Umsätze kannst du dafür eine Mitteilung aktivieren."
            message.text = "\(bank) •••• \(value.iban.suffix(4)) · \(value.bookings.count) Umsätze\n\n\(hint)"
            confirm.isHidden = false
        } catch { message.text = error.localizedDescription }
    }

    @objc private func submit() {
        guard let statement, let scope else { return }
        do {
            try StatementInbox.submit(statement, scope: scope)
            confirm.isEnabled = false
            Task {
                await StatementInbox.notifyIfEnabled(scope)
                close()
            }
        } catch { message.text = error.localizedDescription; confirm.isHidden = true }
    }

    @objc private func close() {
        extensionContext?.completeRequest(returningItems: nil)
    }
}
