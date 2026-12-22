import SwiftUI
#if os(iOS)
import MessageUI
import PhotosUI
#elseif os(macOS)
import AppKit
#else
import CoreImage.CIFilterBuiltins
#endif

private let recipient = "nathan@nathanfennel.com"

struct FamilyFeedback: View {
    @Environment(\.dismiss) private var dismiss
    @State private var a = Int.random(in: 12...29)
    @State private var b = Int.random(in: 6...9)
    @State private var answer = ""
    @State private var unlocked = false
    @State private var category = "Feedback"
    @State private var note = ""
    @State private var counts = Usage.shared.enabled
    @State private var include = false
    @State private var compose = false
    #if os(iOS)
    @State private var selection: PhotosPickerItem?
    @State private var image: UIImage?
    @State private var loading = false
    @State private var failed = false
    #elseif os(macOS)
    @State private var file: URL?
    @State private var service: NSSharingService?
    #endif

    private var subject: String {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
        return "Kids Countdown · " + category + " · " + Usage.platform + " " + version
    }
    private var bodyText: String {
        let stats = include && counts ? Usage.shared.summary : ""
        return String(note.prefix(600)) + (stats.isEmpty ? "" : "\n\n" + stats)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                HStack {
                    Label(tr("For adults"), systemImage: "lock.shield").font(.title2.bold())
                    Spacer()
                    Button(tr("Done")) { dismiss() }
                }
                if unlocked {
                    Text(tr("Feedback")).font(.largeTitle.bold())
                    Picker(tr("Feedback"), selection: $category) {
                        ForEach(["Feedback", "Suggestion", "Report a problem"], id: \.self) { key in
                            Text(tr(key)).tag(key)
                        }
                    }.labelsHidden()
                    Text(tr("Leave out personal details.")).foregroundStyle(.secondary)
                    #if os(tvOS)
                    TextField(tr(category), text: $note)
                    #else
                    TextField(tr(category), text: $note, axis: .vertical)
                        .lineLimit(3...8).textFieldStyle(.roundedBorder)
                    #endif
                    Text(verbatim: "\(Local.digits(note.count)) / \(Local.digits(600))").font(.caption)
                    attachment
                    Divider()
                    Toggle(tr(Usage.endpoint == nil ? "Count usage locally" : "Share usage counts with Nathan Fennel"),
                           isOn: Binding(get: { counts }, set: { value in
                        Usage.shared.enable(value)
                        counts = value
                        include = false
                    }))
                    if counts {
                        Text([tr("Timer"), tr("Background"), tr("Playback")].joined(separator: " · "))
                            .font(.callout)
                        if !Usage.shared.summary.isEmpty {
                            Toggle(tr("Include counts"), isOn: $include)
                            if include {
                                Text(verbatim: Usage.shared.summary).font(.caption.monospaced())
                                    .environment(\.layoutDirection, .leftToRight)
                            }
                        }
                    }
                    Divider()
                    Text(verbatim: recipient).font(.callout)
                        #if !os(tvOS)
                        .textSelection(.enabled)
                        #endif
                    delivery
                } else {
                    Text(verbatim: "\(Local.digits(a)) × \(Local.digits(b)) = ?")
                        .environment(\.layoutDirection, .leftToRight).font(.largeTitle.bold())
                        .accessibilityIdentifier("feedback-question")
                    TextField(tr("For adults"), text: $answer)
                        .accessibilityIdentifier("feedback-answer")
                        #if !os(macOS)
                        .keyboardType(.numberPad)
                        #endif
                    Button(tr("Feedback")) {
                        let value = answer.compactMap(\.wholeNumberValue)
                        if answer.count <= 3 && value.count == answer.count && value == String(a*b).compactMap(\.wholeNumberValue) {
                            unlocked = true
                        } else {
                            a = Int.random(in: 12...29)
                            b = Int.random(in: 6...9)
                        }
                        answer = ""
                    }.disabled(answer.isEmpty).accessibilityIdentifier("feedback-unlock")
                }
            }
            .onChange(of: note) { _, value in if value.count > 600 { note = String(value.prefix(600)) } }
            .padding(28).frame(maxWidth: 850).frame(maxWidth: .infinity)
        }
        #if os(tvOS)
        .buttonStyle(SoftButtonStyle())
        .onExitCommand { dismiss() }
        #elseif os(macOS)
        .frame(width: 510, height: 560)
        #else
        .sheet(isPresented: $compose) {
            MailSheet(subject: subject, message: bodyText, image: image) { sent in
                compose = false
                if sent { dismiss() }
            }
        }
        #endif
    }

    @ViewBuilder private var attachment: some View {
        #if os(iOS)
        PhotosPicker(selection: $selection, matching: .screenshots) {
            Label(tr("Screenshot"), systemImage: "photo")
        }.disabled(loading).accessibilityIdentifier("feedback-screenshot")
        .task(id: selection) {
            guard let selection else { return }
            image = nil
            loading = true
            failed = false
            let data = try? await selection.loadTransferable(type: Data.self)
            guard !Task.isCancelled else { return }
            image = data.flatMap { UIImage(data: $0) }
            failed = image == nil
            loading = false
        }
        if loading { ProgressView() }
        if failed { Text(tr("Couldn’t open this photo or video.")) }
        if let image {
            Image(uiImage: image).resizable().scaledToFit().frame(maxHeight: 225)
            Button(tr("Remove")) { self.image = nil; selection = nil }
        }
        #elseif os(macOS)
        Button(tr("Screenshot"), systemImage: "photo") {
            let panel = NSOpenPanel()
            panel.allowedContentTypes = [.png, .jpeg]
            if panel.runModal() == .OK { file = panel.url }
        }
        if let file {
            Text(verbatim: file.lastPathComponent)
            if let preview = NSImage(contentsOf: file) {
                Image(nsImage: preview).resizable().scaledToFit().frame(maxHeight: 160)
            }
            Button(tr("Remove")) { self.file = nil }
        }
        #endif
    }

    @ViewBuilder private var delivery: some View {
        #if os(iOS)
        if MFMailComposeViewController.canSendMail() {
            Button(tr("Email"), systemImage: "envelope") { compose = true }
                .buttonStyle(.borderedProminent).disabled(loading)
        } else if let image {
            ShareLink(item: Image(uiImage: image), subject: Text(subject), message: Text(recipient + "\n" + bodyText),
                      preview: SharePreview(tr("Screenshot"), image: Image(uiImage: image)))
        } else {
            ShareLink(item: recipient + "\n" + bodyText, subject: Text(subject))
        }
        #elseif os(macOS)
        Button(tr("Email"), systemImage: "envelope") {
            let mail = NSSharingService(named: .composeEmail)
            mail?.recipients = [recipient]
            mail?.subject = subject
            service = mail
            var payload: [Any] = [bodyText]
            if let file { payload.append(file) }
            mail?.perform(withItems: payload)
        }
        #else
        Button(tr("Email"), systemImage: "qrcode") { compose = true }
            .sheet(isPresented: $compose) {
                VStack(spacing: 20) {
                    Text(verbatim: recipient)
                    if let code = qrCode {
                        Image(decorative: code, scale: 1).interpolation(.none).resizable()
                            .scaledToFit().frame(width: 590, height: 590).padding(26).background(.white)
                    } else { Text(tr("Choose a shorter segment.")) }
                    Button(tr("Done")) { compose = false }
                }
            }
        #endif
    }
    #if os(tvOS)
    private var qrCode: CGImage? {
        var url = URLComponents()
        url.scheme = "mailto"
        url.path = recipient
        url.queryItems = [URLQueryItem(name: "subject", value: subject), URLQueryItem(name: "body", value: bodyText)]
        guard let text = url.string else { return nil }
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(text.utf8)
        filter.correctionLevel = "L"
        guard let code = filter.outputImage else { return nil }
        return CIContext().createCGImage(code, from: code.extent)
    }
    #endif
}

#if os(iOS)
private struct MailSheet: UIViewControllerRepresentable {
    let subject: String
    let message: String
    let image: UIImage?
    let finish: (Bool) -> Void
    class Delegate: NSObject, MFMailComposeViewControllerDelegate {
        let finish: (Bool) -> Void
        init(_ finish: @escaping (Bool) -> Void) { self.finish = finish }
        func mailComposeController(_ controller: MFMailComposeViewController,
                                   didFinishWith result: MFMailComposeResult, error: Error?) {
            finish(result == .sent && error == nil)
        }
    }
    func makeCoordinator() -> Delegate { Delegate(finish) }
    func makeUIViewController(context: Context) -> MFMailComposeViewController {
        let mail = MFMailComposeViewController()
        mail.mailComposeDelegate = context.coordinator
        mail.setToRecipients([recipient])
        mail.setSubject(subject)
        mail.setMessageBody(message, isHTML: false)
        if let data = image?.pngData() {
            mail.addAttachmentData(data, mimeType: "image/png", fileName: "Screenshot.png")
        }
        return mail
    }
    func updateUIViewController(_ controller: MFMailComposeViewController, context: Context) {}
}

struct FeedbackPrompt: ViewModifier {
    var active: Bool = true
    @State private var show = false
    @State private var prompt: UUID?
    func body(content: Content) -> some View {
        content
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.userDidTakeScreenshotNotification)) { _ in
                if active && !show { prompt = UUID() }
            }
            .overlay(alignment: .top) {
                if prompt != nil && active {
                    Button(tr("Feedback"), systemImage: "bubble.left.fill") {
                        prompt = nil
                        show = true
                    }
                    .padding().background(.ultraThickMaterial, in: Capsule()).padding()
                    .task(id: prompt) {
                        try? await Task.sleep(for: .seconds(7))
                        if !Task.isCancelled { prompt = nil }
                    }
                }
            }
            .sheet(isPresented: $show) { FamilyFeedback() }
    }
}
#endif
