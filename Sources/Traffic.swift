import Foundation
import SystemConfiguration
import Darwin

enum TimeSource {
    private static let start = ContinuousClock.now
    static var seconds: Double {
        let d = start.duration(to: .now).components
        return Double(d.seconds) + Double(d.attoseconds) / 1e18
    }
}

struct Counters: Equatable {
    let received: UInt64
    let sent: UInt64
    init(_ received: UInt64, _ sent: UInt64) {
        self.received = received
        self.sent = sent
    }
}

struct Rate: Equatable {
    var down: Double = 0
    var up: Double = 0
    var total: Double { down + up }
    static func + (a: Rate, b: Rate) -> Rate {
        Rate(down: a.down + b.down, up: a.up + b.up)
    }
}

// Each key has its own baseline. Never subtract totals across different sets
// of devices or processes. Missing samples invalidate the previous baseline.
struct Meter<Key: Hashable> {
    private var previous: (time: Double, counts: [Key: Counters])?

    mutating func record(_ counts: [Key: Counters]?, at time: Double) -> [Key: Rate]? {
        defer { previous = counts.map { (time, $0) } }
        guard let counts, let last = previous else { return nil }
        let dt = time - last.time
        guard dt >= 0.1, dt <= 3.5 else { return nil }
        var rates = [Key: Rate]()
        for (key, now) in counts {
            guard let old = last.counts[key] else { continue }
            func perSecond(_ after: UInt64, _ before: UInt64) -> Double {
                after >= before ? Double(after - before) / dt : 0
            }
            rates[key] = Rate(down: perSecond(now.received, old.received),
                              up: perSecond(now.sent, old.sent))
        }
        return rates
    }
}

struct Link: Hashable {
    let name: String
    let index: UInt32
    let wifi: Bool
    var title: String { wifi ? "Wi-Fi" : "以太网" }
}

final class LinkReader {
    private var store: SCDynamicStore?
    private var types: [String: Bool] = [:]
    private var lastActive = Set<String>()

    static func allowed(_ name: String, type: String) -> Bool {
        guard name.hasPrefix("en"), name.count > 2,
              name.dropFirst(2).utf8.allSatisfy({ (48...57).contains($0) }) else { return false }
        return type == kSCNetworkInterfaceTypeIEEE80211 as String ||
               type == kSCNetworkInterfaceTypeEthernet as String
    }

    private func activeLinks() -> [Link]? {
        if store == nil { store = SCDynamicStoreCreate(nil, "NetFlowBar" as CFString, nil, nil) }
        let patterns = ["State:/Network/Interface/en[0-9]+/Link"] as CFArray
        guard let store,
              let states = SCDynamicStoreCopyMultiple(store, nil, patterns) as? [String: [String: Any]]
        else { self.store = nil; return nil }

        let active = Set(states.compactMap { key, values -> String? in
            guard values["Active"] as? Bool == true else { return nil }
            let fields = key.split(separator: "/")
            guard fields.count == 5, fields.last == "Link" else { return nil }
            return String(fields[3])
        })
        if active != lastActive || !active.isSubset(of: Set(types.keys)) {
            guard let devices = SCNetworkInterfaceCopyAll() as? [SCNetworkInterface] else { return nil }
            types.removeAll(keepingCapacity: true)
            for device in devices {
                guard let name = SCNetworkInterfaceGetBSDName(device) as String?,
                      let type = SCNetworkInterfaceGetInterfaceType(device) as String?,
                      Self.allowed(name, type: type) else { continue }
                types[name] = type == kSCNetworkInterfaceTypeIEEE80211 as String
            }
            lastActive = active
        }
        var links: [Link] = []
        for name in active.sorted() {
            guard let wifi = types[name] else { continue }
            let index = if_nametoindex(name)
            guard index != 0 else { return nil }
            links.append(Link(name: name, index: index, wifi: wifi))
        }
        return links
    }

    // IFMIB_IFDATA returns full-width counters on this Mac. The older
    // getifaddrs / NET_RT_IFLIST2 observations can be truncated or rounded.
    func read() -> [Link: Counters]? {
        guard let links = activeLinks() else { return nil }
        var result: [Link: Counters] = [:]
        for link in links {
            var mib: [Int32] = [CTL_NET, PF_LINK, NETLINK_GENERIC, IFMIB_IFDATA,
                                Int32(link.index), IFDATA_GENERAL]
            var info = ifmibdata()
            var size = MemoryLayout<ifmibdata>.size
            guard sysctl(&mib, 6, &info, &size, nil, 0) == 0,
                  size == MemoryLayout<ifmibdata>.size else { return nil }
            let reported = withUnsafeBytes(of: info.ifmd_name) { String(decoding: $0.prefix(while: { $0 != 0 }), as: UTF8.self) }
            guard reported == link.name else { return nil }
            guard (info.ifmd_flags & UInt32(IFF_UP)) != 0 else { continue }
            result[link] = Counters(info.ifmd_data.ifi_ibytes, info.ifmd_data.ifi_obytes)
        }
        return result
    }
}

struct RateText {
    let value: String
    let unit: String
    var full: String { value + " " + unit }
    init(_ bytes: Double?) {
        guard var n = bytes, n.isFinite, n >= 0 else { value = "—"; unit = ""; return }
        let units = ["B/s", "KB/s", "MB/s", "GB/s", "TB/s", "PB/s", "EB/s"]
        var i = 0
        while n >= 999.5 && i < units.count - 1 { n /= 1000; i += 1 }
        let decimals = i == 0 || n >= 99.95 ? 0 : (n >= 9.995 ? 1 : 2)
        value = String(format: "%.*f", decimals, n)
        unit = units[i]
    }
}
