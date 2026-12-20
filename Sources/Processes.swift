import Foundation
import Darwin

struct ProcessKey: Hashable {
    let pid: Int32
    let label: String
}

struct AppUsage: Identifiable {
    let id: String
    let name: String
    let path: String?
    var rate: Rate
}

// Only requested while the popover is visible. The main speed display never
// depends on process totals, which can omit system traffic or include proxies.
enum ProcessReader {
    static func sample() -> [ProcessKey: Counters]? {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/nettop")
        process.arguments = ["-n", "-P", "-L", "1", "-t", "wifi", "-t", "wired",
                             "-J", "bytes_in,bytes_out"]
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        do { try process.run() } catch { return nil }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else { return nil }
        return parse(String(decoding: data, as: UTF8.self))
    }

    static func parse(_ csv: String) -> [ProcessKey: Counters]? {
        let lines = csv.split(whereSeparator: \.isNewline)
        guard let header = lines.first else { return nil }
        let fields = header.split(separator: ",", omittingEmptySubsequences: false)
        guard let inCol = fields.firstIndex(of: "bytes_in"),
              let outCol = fields.firstIndex(of: "bytes_out"),
              let nameCol = fields.firstIndex(of: ""), nameCol < min(inCol, outCol)
        else { return nil }
        var result: [ProcessKey: Counters] = [:]
        for line in lines.dropFirst() {
            let cols = line.split(separator: ",", omittingEmptySubsequences: false)
            // The process name itself can contain commas.
            let extra = cols.count - fields.count
            guard extra >= 0 else { continue }
            let item = cols[nameCol...(nameCol + extra)].joined(separator: ",")
                .trimmingCharacters(in: CharacterSet(charactersIn: "\""))
            guard let dot = item.lastIndex(of: "."),
                  let pid = Int32(item[item.index(after: dot)...]), pid > 0,
                  let received = UInt64(cols[inCol + extra]),
                  let sent = UInt64(cols[outCol + extra]) else { continue }
            result[ProcessKey(pid: pid, label: String(item[..<dot]))] = Counters(received, sent)
        }
        return result.isEmpty ? nil : result
    }

    static func top(_ rates: [ProcessKey: Rate]) -> [AppUsage] {
        var apps: [String: AppUsage] = [:]
        for (key, rate) in rates where rate.total > 0 {
            var chars = [CChar](repeating: 0, count: 4096)
            let length = proc_pidpath(key.pid, &chars, UInt32(chars.count))
            let executable = length > 0 ? String(cString: chars) : nil
            var path = executable
            var name = key.label
            if let executable, let end = executable.range(of: ".app/") {
                let bundle = String(executable[..<end.upperBound].dropLast())
                path = bundle
                name = URL(fileURLWithPath: bundle).deletingPathExtension().lastPathComponent
            } else if let executable {
                name = URL(fileURLWithPath: executable).lastPathComponent
            }
            let id = path ?? key.label
            apps[id, default: AppUsage(id: id, name: name, path: path, rate: Rate())].rate =
                (apps[id]?.rate ?? Rate()) + rate
        }
        return Array(apps.values.sorted {
            if $0.rate.total == $1.rate.total { return $0.name < $1.name }
            return $0.rate.total > $1.rate.total
        }.prefix(3))
    }
}

final class AppSampler {
    private let queue = DispatchQueue(label: "com.laichao.netflowbar.processes", qos: .utility)
    private var meter = Meter<ProcessKey>()

    func sample(completion: @escaping @MainActor ([AppUsage]?, Bool) -> Void) {
        queue.async { [self] in
            let snapshot = ProcessReader.sample()
            let rates = meter.record(snapshot, at: TimeSource.seconds)
            let rows = rates.map(ProcessReader.top)
            DispatchQueue.main.async { completion(rows, snapshot != nil) }
        }
    }
}
