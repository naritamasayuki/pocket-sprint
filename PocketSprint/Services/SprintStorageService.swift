import Foundation
import os

/// 計測履歴をローカルJSONファイルに永続化するサービス
final class SprintStorageService {
    private let logger = Logger(subsystem: "com.pocketsprint.app", category: "SprintStorageService")
    private let fileURL: URL
    private let encoder: JSONEncoder
    private let decoder: JSONDecoder

    init(fileURL: URL? = nil) {
        if let fileURL {
            self.fileURL = fileURL
        } else {
            let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
                ?? FileManager.default.temporaryDirectory
            self.fileURL = docs.appendingPathComponent("sprint_history.json")
        }

        self.encoder = JSONEncoder()
        self.encoder.dateEncodingStrategy = .iso8601
        self.encoder.outputFormatting = [.prettyPrinted]

        self.decoder = JSONDecoder()
        self.decoder.dateDecodingStrategy = .iso8601
    }

    func loadRuns() -> [SprintRun] {
        guard FileManager.default.fileExists(atPath: fileURL.path) else {
            return []
        }
        do {
            let data = try Data(contentsOf: fileURL)
            let runs = try decoder.decode([SprintRun].self, from: data)
            return runs.sorted { $0.date > $1.date }
        } catch {
            logger.error("計測履歴の読み込みに失敗しました: \(error.localizedDescription, privacy: .public)")
            return []
        }
    }

    func saveRuns(_ runs: [SprintRun]) {
        do {
            let data = try encoder.encode(runs)
            try data.write(to: fileURL, options: .atomic)
        } catch {
            logger.error("計測履歴の保存に失敗しました: \(error.localizedDescription, privacy: .public)")
        }
    }
}
