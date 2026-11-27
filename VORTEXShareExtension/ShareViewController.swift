import UIKit
import SwiftUI
import UniformTypeIdentifiers

/// Native iOS Share Extension entry point hosting `ShareExtensionView`.
/// Persists validated HTTP/HTTPS links to the shared App Group queue without
/// using unsupported responder-chain host-app launching workarounds.
final class ShareViewController: UIViewController {
    private var hostingController: UIHostingController<ShareExtensionView>?

    override func viewDidLoad() {
        super.viewDidLoad()
        render(state: .loading)
        extractSharedContent()
    }

    private func render(state: ShareExtensionState) {
        let rootView = ShareExtensionView(
            state: state,
            onSendURL: { [weak self] url in
                self?.handoffURLToVORTEX(url)
            },
            onDone: { [weak self] in
                self?.closeExtension(cancelled: false)
            },
            onCancel: { [weak self] in
                self?.closeExtension(cancelled: true)
            }
        )

        if let hostingController {
            hostingController.rootView = rootView
        } else {
            let controller = UIHostingController(rootView: rootView)
            addChild(controller)
            controller.view.translatesAutoresizingMaskIntoConstraints = false
            view.addSubview(controller.view)
            NSLayoutConstraint.activate([
                controller.view.topAnchor.constraint(equalTo: view.topAnchor),
                controller.view.bottomAnchor.constraint(equalTo: view.bottomAnchor),
                controller.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
                controller.view.trailingAnchor.constraint(equalTo: view.trailingAnchor)
            ])
            controller.didMove(toParent: self)
            self.hostingController = controller
        }
    }

    private func extractSharedContent() {
        guard let extensionItems = extensionContext?.inputItems as? [NSExtensionItem],
              !extensionItems.isEmpty else {
            render(state: .unsupported("No shared items were provided."))
            return
        }

        let providers = extensionItems.flatMap { $0.attachments ?? [] }
        guard !providers.isEmpty else {
            render(state: .unsupported("No attachments were found in the shared content."))
            return
        }

        Task { @MainActor in
            var extractedURLs: [URL] = []

            for provider in providers {
                if provider.hasItemConformingToTypeIdentifier(UTType.url.identifier) {
                    if let urls = await loadURLs(from: provider, typeIdentifier: UTType.url.identifier) {
                        extractedURLs.append(contentsOf: urls)
                    }
                } else if provider.hasItemConformingToTypeIdentifier(UTType.plainText.identifier) {
                    if let urls = await loadURLs(from: provider, typeIdentifier: UTType.plainText.identifier) {
                        extractedURLs.append(contentsOf: urls)
                    }
                } else if provider.hasItemConformingToTypeIdentifier(UTType.text.identifier) {
                    if let urls = await loadURLs(from: provider, typeIdentifier: UTType.text.identifier) {
                        extractedURLs.append(contentsOf: urls)
                    }
                }
            }

            switch SharedURLExtractor.classify(urls: extractedURLs) {
            case .single(let url):
                render(state: .ready(url))
            case .multiple(let urls):
                render(state: .selectURL(urls))
            case .noneFound:
                render(state: .unsupported("Only valid HTTP and HTTPS links can be sent to VORTEX."))
            }
        }
    }

    private func loadURLs(from provider: NSItemProvider, typeIdentifier: String) async -> [URL]? {
        await withCheckedContinuation { continuation in
            provider.loadItem(forTypeIdentifier: typeIdentifier, options: nil) { item, _ in
                var found: [URL] = []
                if let url = item as? URL {
                    if let valid = SharedURLExtractor.validatedHTTPURL(from: url) {
                        found.append(valid)
                    }
                } else if let nsURL = item as? NSURL, let url = nsURL as URL? {
                    if let valid = SharedURLExtractor.validatedHTTPURL(from: url) {
                        found.append(valid)
                    }
                } else if let text = item as? String {
                    found.append(contentsOf: SharedURLExtractor.extractFromText(text))
                } else if let data = item as? Data, let text = String(data: data, encoding: .utf8) {
                    found.append(contentsOf: SharedURLExtractor.extractFromText(text))
                }
                continuation.resume(returning: found.isEmpty ? nil : found)
            }
        }
    }

    private func handoffURLToVORTEX(_ url: URL) {
        _ = VortexAppGroup.enqueuePendingURL(url)
        render(state: .saved(url))
    }

    private func closeExtension(cancelled: Bool) {
        if cancelled {
            let error = NSError(domain: NSCocoaErrorDomain, code: NSUserCancelledError)
            extensionContext?.cancelRequest(withError: error)
        } else {
            extensionContext?.completeRequest(returningItems: nil, completionHandler: nil)
        }
    }
}
