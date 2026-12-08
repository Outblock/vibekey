import Foundation

/// Appends to ~/Library/Logs/VibeKey.log for troubleshooting.
enum Log {
    static let url = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Library/Logs/VibeKey.log")

    static func write(_ msg: String) {
        let line = "\(Date().formatted(.iso8601.time(includingFractionalSeconds: true))) \(msg)\n"
        if let h = try? FileHandle(forWritingTo: url) {
            h.seekToEndOfFile(); h.write(line.data(using: .utf8)!); try? h.close()
        } else {
            try? line.write(to: url, atomically: true, encoding: .utf8)
        }
    }
}
