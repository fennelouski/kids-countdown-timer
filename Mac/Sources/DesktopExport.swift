import AppKit
import SwiftUI
import UniformTypeIdentifiers

// Keep the duration editor and export clip field in sync. Accept local
// decimal digits, but reject decimal points, signs and pasted fractions.
enum DesktopNumber {
    static func parse(_ input: String) -> Int? {
        let digits = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !digits.isEmpty, digits.count <= 12 else { return nil }
        var value = 0
        for digit in digits {
            guard digit.unicodeScalars.allSatisfy(CharacterSet.decimalDigits.contains),
                  let number = digit.wholeNumberValue else { return nil }
            value = value * 10 + number
        }
        return value
    }
}

@MainActor @Observable
final class DesktopExport {
    struct Setup: Identifiable {
        static let maxSeconds = Countdown.maximumMinutes * 60
        let id = UUID()
        let timer: Countdown
        let sequence: PhotoSlides
        let imageURLs: [URL]

        var duration: Int {
            max(1, timer.kind == .duration ? timer.durationSeconds
                : timer.sample(at: .now).seconds)
        }
    }

    var setup: Setup?
    private(set) var progress: Double?
    private(set) var saving = false
    var errorMessage: String?
    private(set) var saved: URL?
    private var job: Task<Void, Never>?
    private var jobID: UUID?
    var busy: Bool { saving || progress != nil }

    func prepare(_ timer: Countdown, using photos: DesktopPhotos) {
        guard !busy, setup == nil else { return }
        guard timer.kind == .duration || !timer.sample(at: .now).done else { return }
        saved = nil
        let sequence = photos.sequence(for: timer.id)
        setup = Setup(timer: timer, sequence: sequence,
                      imageURLs: sequence.photos.map { $0.url(in: photos.directory) })
    }

    func chooseFile(for selection: Setup, seconds: Int) {
        setup = nil
        saving = true
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.mpeg4Movie]
        panel.canCreateDirectories = true
        panel.nameFieldStringValue = Self.filename(for: selection.timer)
        panel.title = tr("Export video")
        panel.message = "1080p · MP4"
        panel.begin { [weak self] response in
            guard let self else { return }
            saving = false
            if response == .OK, let destination = panel.url {
                startExport(selection, seconds: seconds, to: destination)
            }
        }
    }

    static func filename(for timer: Countdown) -> String {
        let value = timer.displayTitle.replacingOccurrences(of: "/", with: "–")
            .replacingOccurrences(of: ":", with: "–")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        // Leave space for the extension on file systems with a 255-byte limit.
        // Truncate by grapheme so a multibyte name stays readable.
        var base = ""
        for character in value.prefix(90) {
            guard base.utf8.count + character.utf8.count <= 251 else { break }
            base.append(character)
        }
        return (base.isEmpty ? tr("Timer") : base) + ".mp4"
    }

    func cancel() { job?.cancel() }

    func startExport(_ selection: Setup, seconds: Int, to destination: URL) {
        guard !busy else { return }
        guard (1...Setup.maxSeconds).contains(seconds), seconds <= selection.duration else {
            errorMessage = tr("Choose a shorter segment.")
            return
        }
        saved = nil
        errorMessage = nil
        var request = DesktopVideoRequest(title: selection.timer.displayTitle,
                                          durationSeconds: seconds,
                                          imageURLs: selection.imageURLs,
                                          transition: selection.sequence.transition.rawValue,
                                          secondsPerSlide: selection.sequence.secondsPerSlide,
                                          clockScale: selection.timer.textSize.scale)
        let id = UUID()
        jobID = id
        progress = 0
        let grant = destination.startAccessingSecurityScopedResource()
        let snapshot = URL.temporaryDirectory.appendingPathComponent("CountdownSlides-" + id.uuidString, isDirectory: true)
        job = Task { [self] in
            defer {
                try? FileManager.default.removeItem(at: snapshot)
                if grant { destination.stopAccessingSecurityScopedResource() }
                jobID = nil
                progress = nil
                job = nil
            }
            do {
                if !request.imageURLs.isEmpty {
                    // Pin the exact ordered image bytes while the timer can still be edited.
                    // Hard links do not duplicate image bytes; file copies cover other volumes.
                    try FileManager.default.createDirectory(at: snapshot, withIntermediateDirectories: true)
                    request.imageURLs = try request.imageURLs.enumerated().map { index, source in
                        let pinned = snapshot.appendingPathComponent("\(index).jpg")
                        do { try FileManager.default.linkItem(at: source, to: pinned) }
                        catch { try FileManager.default.copyItem(at: source, to: pinned) }
                        return pinned
                    }
                }
                try Task.checkCancellation()
                try await DesktopVideoExporter.export(request, to: destination) { [weak self] fraction in
                    Task { @MainActor in
                        guard self?.jobID == id else { return }
                        self?.progress = fraction
                    }
                }
                Usage.shared.count(.export)
                saved = destination
            } catch is CancellationError {
                // Cancellation is expected; the exporter never leaves a partial file.
            } catch {
                if !Task.isCancelled { errorMessage = error.localizedDescription }
            }
        }
    }

}

struct DesktopExportSetup: View {
    let setup: DesktopExport.Setup
    let finish: (Int) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var whole: Bool
    @State private var clip: String
    private let total: Int

    init(setup: DesktopExport.Setup, finish: @escaping (Int) -> Void) {
        self.setup = setup
        self.finish = finish
        let total = setup.duration
        self.total = total
        _whole = State(initialValue: total <= 3_600)
        _clip = State(initialValue: Local.digits(min(300, total)))
    }

    private var duration: Int? {
        if whole { return total <= DesktopExport.Setup.maxSeconds ? total : nil }
        guard let value = DesktopNumber.parse(clip),
              (1...min(total, DesktopExport.Setup.maxSeconds)).contains(value) else { return nil }
        return value
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            Text("Export video").font(.system(.largeTitle, design: .rounded, weight: .heavy))
            Text(verbatim: "1080p · MP4").font(.callout.weight(.medium)).foregroundStyle(.secondary)
            Picker("Export video", selection: $whole) {
                Text("Full countdown").tag(true).disabled(total > DesktopExport.Setup.maxSeconds)
                Text("Final segment").tag(false)
            }.pickerStyle(.segmented).labelsHidden()
            if !whole {
                LabeledContent("Seconds") {
                    TextField("Seconds", text: $clip).labelsHidden().frame(width: 120)
                }
            }
            if let duration {
                Text(Duration.seconds(duration + 1).formatted(.units(allowed: [.days, .hours, .minutes, .seconds])))
                    .font(.system(.body, design: .rounded, weight: .bold))
                if duration >= 3_600 {
                    let bytes = Int64(duration + 1) * 625_000
                    Text(verbatim: "≈ " + ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file))
                        .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
            }
            if total > DesktopExport.Setup.maxSeconds {
                Text("Choose a shorter segment.")
                    .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            Text(setup.imageURLs.isEmpty
                 ? tr("Add photos to export a slideshow.")
                 : tr("The video includes your photos and transitions."))
                .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }.buttonStyle(DesktopAction()).keyboardShortcut(.cancelAction)
                Button("Choose save location…") {
                    if let duration { finish(duration) }
                }
                .buttonStyle(DesktopAction(primary: true))
                .keyboardShortcut(.defaultAction)
                .disabled(duration == nil)
                .accessibilityIdentifier("desktop-export-location")
            }
        }
        .padding(26)
        .frame(width: 475)
    }
}
