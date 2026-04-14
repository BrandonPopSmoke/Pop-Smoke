import MessageUI
import SwiftUI
import UIKit

/// UIViewControllerRepresentable wrapper for MFMessageComposeViewController.
struct SMSComposerView: UIViewControllerRepresentable {
    let recipients: [String]
    let messageBody: String
    @Binding var isPresented: Bool

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIViewController(context: Context) -> MFMessageComposeViewController {
        let vc = MFMessageComposeViewController()
        vc.recipients = recipients
        vc.body = messageBody
        vc.messageComposeDelegate = context.coordinator
        return vc
    }

    func updateUIViewController(_ uiViewController: MFMessageComposeViewController,
                                context: Context) {}

    final class Coordinator: NSObject, MFMessageComposeViewControllerDelegate {
        let parent: SMSComposerView
        init(_ parent: SMSComposerView) { self.parent = parent }

        func messageComposeViewController(_ controller: MFMessageComposeViewController,
                                          didFinishWith result: MessageComposeResult) {
            parent.isPresented = false
        }
    }
}
