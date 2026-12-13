import Foundation

extension MeterReading {
    /// Render the cached reading without running another CLI query. The board keeps
    /// the original bilingual reading so a language change preserves every value.
    func localized(_ language: AppLanguage) -> MeterReading {
        guard language == .english else { return self }
        let label: String
        switch source {
        case "额度已用": label = "Quota used"
        case "已用 · 快照": label = "Snapshot"
        case "版本待检查": label = "Check version"
        case "暂无数据": label = "Unavailable"
        default: label = source
        }
        let translated = lines.map { line in
            MeterLine(line.englishTitle ?? line.title, line.value, fraction: line.fraction, reset: line.reset)
        }
        return MeterReading(translated, source: label, detail: englishDetail ?? detail, asOf: asOf)
    }
}
