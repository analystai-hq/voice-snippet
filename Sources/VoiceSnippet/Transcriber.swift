import Foundation
import WhisperKit

// Whisper large-v3 turbo, compressed to 626 MB by the WhisperKit team.
// Other variants: https://huggingface.co/argmaxinc/whisperkit-coreml
private let modelVariant = "openai_whisper-large-v3-v20240930_626MB"
private let modelRepo = "argmaxinc/whisperkit-coreml"

/// What the speech model is doing before it can transcribe.
enum ModelStatus: Equatable {
    case downloading(percent: Int)
    case loading
    case preparing

    var message: String {
        switch self {
        case .downloading(let percent): return "Downloading speech model, \(percent)%"
        case .loading: return "Loading speech model"
        case .preparing: return "Preparing speech model, can take 3 min"
        }
    }
}

actor Transcriber {
    static let shared = Transcriber()

    /// Models live in Application Support, so macOS never asks for access to Documents.
    private static let baseFolder = FileManager.default
        .urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("Voice Snippet", isDirectory: true)

    /// Written only after the model has downloaded and loaded once. Without it, an
    /// interrupted download is resumed instead of being mistaken for a finished one.
    private static let readyMarker = baseFolder.appendingPathComponent("\(modelVariant).ready")

    private static let modelFolder = baseFolder
        .appendingPathComponent("models/\(modelRepo)/\(modelVariant)", isDirectory: true)

    private var pipeline: WhisperKit?
    private var loadTask: Task<WhisperKit, Error>?
    private var onStatus: (@Sendable (ModelStatus?) -> Void)?

    func transcribe(fileURL: URL) async throws -> String {
        let kit = try await ensureLoaded()
        let results = try await kit.transcribe(audioPath: fileURL.path)
        let text = results.map { $0.text }.joined(separator: " ")
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Load the model at launch so the first recording doesn't wait for the download.
    /// `onStatus` receives nil once the model is ready or has failed.
    func preload(onStatus: @escaping @Sendable (ModelStatus?) -> Void) async throws {
        self.onStatus = onStatus
        _ = try await ensureLoaded()
    }

    private func ensureLoaded() async throws -> WhisperKit {
        if let pipeline { return pipeline }
        if let loadTask { return try await loadTask.value }
        let report = onStatus
        let task = Task<WhisperKit, Error> {
            let files = FileManager.default
            let ready = files.fileExists(atPath: Self.readyMarker.path)
                && files.fileExists(atPath: Self.modelFolder.path)
            var folder = Self.modelFolder
            if !ready {
                try files.createDirectory(at: Self.baseFolder, withIntermediateDirectories: true)
                report?(.downloading(percent: 0))
                folder = try await WhisperKit.download(
                    variant: modelVariant,
                    downloadBase: Self.baseFolder,
                    from: modelRepo,
                    progressCallback: { progress in
                        report?(.downloading(percent: Int(progress.fractionCompleted * 100)))
                    }
                )
            }
            report?(ready ? .loading : .preparing)
            // macOS can prepare the model again, for example after an update. A normal
            // load takes seconds, so say what is happening when it takes longer.
            let slowNotice = Task {
                try await Task.sleep(for: .seconds(10))
                report?(.preparing)
            }
            defer { slowNotice.cancel() }
            let kit = try await WhisperKit(WhisperKitConfig(
                downloadBase: Self.baseFolder,
                modelFolder: folder.path,
                verbose: false,
                logLevel: .error,
                prewarm: true,
                load: true,
                download: false
            ))
            try Data().write(to: Self.readyMarker)
            return kit
        }
        loadTask = task
        defer {
            // Clearing a failed task lets the next recording try again.
            loadTask = nil
            report?(nil)
        }
        let kit = try await task.value
        pipeline = kit
        return kit
    }
}
