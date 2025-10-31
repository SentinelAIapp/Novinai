import Foundation

@available(iOS 15.0, macOS 12.0, *)
public final class FeedbackExporter: @unchecked Sendable {
    public static let shared = FeedbackExporter()

    private let queue = DispatchQueue(label: "com.novin.feedback.exporter")
    private var buffer: [DecisionPoint] = []
    private var timer: DispatchSourceTimer?
    private var isRunning = false

    private var endpointURL: URL?
    private var useLocalFile = true
    private var maxBatchSize = 100
    private var batchInterval: TimeInterval = 10
    private var fileURL: URL?
    private var spoolDirURL: URL?
    private var maxFileBytes: Int = 5 * 1024 * 1024 // 5MB chunks
    private var maxKeepFiles: Int = 96 // ~1 day if chunked hourly; adjust as needed
    private var maxSpoolBytes: Int = 50 * 1024 * 1024 // 50MB total budget
    private var currentFileSize: Int = 0

    private let deviceIdKey = "com.novin.feedback.deviceId"
    private lazy var deviceId: String = {
        let defaults = UserDefaults.standard
        if let existing = defaults.string(forKey: deviceIdKey) {
            return existing
        }
        let id = UUID().uuidString
        defaults.set(id, forKey: deviceIdKey)
        return id
    }()

    public var currentLogPath: String? {
        return fileURL?.path
    }

    private init() {}

    public func start(endpoint: String? = nil,
                      localFile: URL? = nil,
                      batchInterval: TimeInterval = 10,
                      maxBatchSize: Int = 100) {
        queue.async {
            guard !self.isRunning else { return }
            self.isRunning = true

            self.batchInterval = batchInterval
            self.maxBatchSize = maxBatchSize

            if let endpoint = endpoint, let url = URL(string: endpoint) {
                self.endpointURL = url
                self.useLocalFile = false
            } else {
                self.useLocalFile = true
                self.spoolDirURL = Self.defaultSpoolDirURL()
                Self.ensureDir(self.spoolDirURL!)
                self.fileURL = localFile ?? Self.newChunkURL(in: self.spoolDirURL!)
                self.currentFileSize = Self.fileSize(self.fileURL)
            }

            DecisionFeedbackLoop.shared.onDecision { [weak self] decision in
                self?.enqueue(decision: decision)
            }

            self.startTimer()
        }
    }

    public func stop() {
        queue.async {
            self.timer?.cancel()
            self.timer = nil
            self.isRunning = false
        }
    }

    private func enqueue(decision: DecisionPoint) {
        queue.async {
            self.buffer.append(decision)
            if self.buffer.count >= self.maxBatchSize {
                self.flush()
            }
        }
    }

    private func startTimer() {
        let t = DispatchSource.makeTimerSource(queue: queue)
        t.schedule(deadline: .now() + batchInterval, repeating: batchInterval)
        t.setEventHandler { [weak self] in
            self?.flush()
        }
        t.resume()
        self.timer = t
    }

    private func flush() {
        guard !buffer.isEmpty else { return }
        let batch = buffer
        buffer.removeAll(keepingCapacity: true)

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.withoutEscapingSlashes]
        let lines: [Data] = batch.compactMap { d in
            let export = ExportDecisionPoint(from: d, deviceId: deviceId)
            return try? encoder.encode(export)
        }
        guard !lines.isEmpty else { return }
        let joined = Self.joinJSONL(lines: lines)

        if useLocalFile {
            guard var url = fileURL else { return }
            // rotate if needed before append
            if currentFileSize + joined.count > maxFileBytes, let dir = spoolDirURL {
                url = Self.newChunkURL(in: dir)
                fileURL = url
                currentFileSize = 0
            }
            Self.append(data: joined, to: url)
            currentFileSize += joined.count
            // cleanup old chunks
            if let dir = spoolDirURL {
                Self.cleanupOldChunks(in: dir, maxKeepFiles: maxKeepFiles)
                Self.cleanupByBytes(in: dir, maxBytes: maxSpoolBytes)
            }
        } else if let url = endpointURL {
            Self.post(data: joined, to: url, deviceId: deviceId)
        }
    }

    private static func defaultSpoolDirURL() -> URL {
        let fm = FileManager.default
        let base = fm.urls(for: .cachesDirectory, in: .userDomainMask).first ?? fm.temporaryDirectory
        return base.appendingPathComponent("novin-feedback", isDirectory: true)
    }

    private static func ensureDir(_ url: URL) {
        do {
            try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        } catch {
            // ignore
        }
    }

    private static func cleanupByBytes(in dir: URL, maxBytes: Int) {
        do {
            let files = try FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: [.creationDateKey, .fileSizeKey], options: [.skipsHiddenFiles])
            let jsonlFiles = files.filter { $0.lastPathComponent.hasSuffix(".jsonl") }
            // Sort oldest first
            let sorted = jsonlFiles.sorted { a, b in
                let ad = (try? a.resourceValues(forKeys: [.creationDateKey]).creationDate) ?? Date.distantPast
                let bd = (try? b.resourceValues(forKeys: [.creationDateKey]).creationDate) ?? Date.distantPast
                return ad < bd
            }
            var total = 0
            var sizes: [URL: Int] = [:]
            for url in sorted {
                let sz = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
                sizes[url] = sz
                total += sz
            }
            if total > maxBytes {
                var remaining = total
                for url in sorted {
                    if remaining <= maxBytes { break }
                    let sz = sizes[url] ?? 0
                    try? FileManager.default.removeItem(at: url)
                    remaining -= sz
                }
            }
        } catch {
            // ignore
        }
    }

    private static func newChunkURL(in dir: URL) -> URL {
        let df = DateFormatter()
        df.dateFormat = "yyyyMMdd-HHmmss"
        let name = "chunk-\(df.string(from: Date())).jsonl"
        return dir.appendingPathComponent(name)
    }

    private static func fileSize(_ url: URL?) -> Int {
        guard let url = url else { return 0 }
        do {
            let attrs = try FileManager.default.attributesOfItem(atPath: url.path)
            if let size = attrs[.size] as? NSNumber { return size.intValue }
        } catch {}
        return 0
    }

    private static func append(data: Data, to url: URL) {
        do {
            if FileManager.default.fileExists(atPath: url.path) {
                let handle = try FileHandle(forWritingTo: url)
                defer { try? handle.close() }
                try handle.seekToEnd()
                try handle.write(contentsOf: data)
            } else {
                try data.write(to: url, options: .atomic)
            }
        } catch {
            // Intentionally ignore errors to avoid impacting runtime behavior
        }
    }

    private static func cleanupOldChunks(in dir: URL, maxKeepFiles: Int) {
        do {
            let files = try FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: [.creationDateKey], options: [.skipsHiddenFiles])
            let jsonlFiles = files.filter { $0.lastPathComponent.hasSuffix(".jsonl") }
            let sorted = jsonlFiles.sorted { a, b in
                let ad = (try? a.resourceValues(forKeys: [.creationDateKey]).creationDate) ?? Date.distantPast
                let bd = (try? b.resourceValues(forKeys: [.creationDateKey]).creationDate) ?? Date.distantPast
                return ad < bd
            }
            if sorted.count > maxKeepFiles {
                for url in sorted.prefix(sorted.count - maxKeepFiles) {
                    try? FileManager.default.removeItem(at: url)
                }
            }
        } catch {
            // ignore
        }
    }

    private static func post(data: Data, to url: URL, deviceId: String) {
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue("application/jsonl; charset=utf-8", forHTTPHeaderField: "Content-Type")
        req.setValue(deviceId, forHTTPHeaderField: "X-Device-Id")
        req.httpBody = data
        URLSession.shared.dataTask(with: req) { _, _, _ in
            // best-effort fire-and-forget
        }.resume()
    }

    private static func joinJSONL(lines: [Data]) -> Data {
        var out = Data()
        for (i, line) in lines.enumerated() {
            out.append(line)
            if i < lines.count - 1 { out.append("\n".data(using: .utf8)!) }
        }
        return out
    }
}

@available(iOS 15.0, macOS 12.0, *)
private struct ExportDecisionPoint: Codable {
    let requestId: String
    let timestampISO: String
    let component: String
    let decisionType: String
    let finalScore: Double?
    let passed: Bool?
    let confidence: Double?
    let threshold: Double?
    let reasoning: String?
    let input: [String: Double]?
    let weights: [String: Double]?
    let scores: [String: Double]?
    let alternatives: [String: Double]?
    let deviceId: String

    init(from d: DecisionPoint, deviceId: String) {
        self.requestId = d.requestId
        let iso = ISO8601DateFormatter()
        self.timestampISO = iso.string(from: d.timestamp)
        self.component = d.component
        self.decisionType = d.decisionType
        self.finalScore = d.finalScore
        self.passed = d.passed
        self.confidence = d.confidence
        self.threshold = d.threshold
        self.reasoning = d.reasoning
        self.input = d.input
        self.weights = d.weights
        self.scores = d.scores
        self.alternatives = d.alternatives
        self.deviceId = deviceId
    }
}