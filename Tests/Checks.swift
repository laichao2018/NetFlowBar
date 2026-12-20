import Foundation
import CoreGraphics

@main
enum Checks {
    private static func require(_ ok: @autoclosure () -> Bool, _ message: String) {
        if !ok() { fatalError("未通过 \(message)") }
        print("✓ \(message)")
    }
    static func main() {
        let display = CGRect(x: 0, y: 0, width: 1920, height: 1080)
        let visible = CGRect(x: 0, y: 77, width: 1920, height: 973)
        let status = CGRect(x: 1200, y: 1058, width: 82, height: 22)
        let top = PopoverLayout.top(button: status, screen: display, visible: visible,
                                    safeTop: 0, menuHeight: 22)
        require(top == 1042, "菜单栏实际高度大于默认高度时仍保留 8 点间距")
        for width in [82, 167] {
            let rect = CGRect(x: 0, y: 0, width: width, height: 22)
            let normal = PopoverLayout.anchor(bounds: rect, flipped: false, clearance: status.minY - top)
            let flipped = PopoverLayout.anchor(bounds: rect, flipped: true, clearance: status.minY - top)
            require(normal.minY == -16 && flipped.maxY == 38 && normal.midX == rect.midX &&
                    flipped.midX == rect.midX && normal.contains(rect) && flipped.contains(rect),
                    "菜单按钮宽度 \(width) 时兼容正向和翻转坐标")
        }
        require(PopoverLayout.top(button: status, screen: display, visible: display,
                                 safeTop: 37, menuHeight: 22) == 1035, "隐藏菜单栏时预留屏幕安全区域")
        require(PopoverLayout.top(button: status.offsetBy(dx: -1920, dy: -1080),
                    screen: display.offsetBy(dx: -1920, dy: -1080),
                    visible: visible.offsetBy(dx: -1920, dy: -1080),
                    safeTop: 0, menuHeight: 22) == -38, "副屏坐标不依赖主屏原点")
        var meter = Meter<String>()
        let base: UInt64 = (1 << 32) - 200
        require(meter.record(["a": Counters(base, 30)], at: 0) == nil, "首个样本只记录基线")
        let normal = meter.record(["a": Counters(base + 2000, 330)], at: 1.25)
        require(normal?["a"] == Rate(down: 1600, up: 240), "跨过 4 GiB 时按实际间隔、上下行分别计算")
        let added = meter.record(["a": Counters(base + 3000, 530), "b": Counters(900_000_000, 10)], at: 2.25)
        require(added == ["a": Rate(down: 1000, up: 200)], "新网卡或新进程不带入历史流量")
        let both = meter.record(["a": Counters(base + 3300, 630), "b": Counters(900_000_500, 110)], at: 3.25)
        require(both?.values.reduce(Rate(), +) == Rate(down: 800, up: 200), "两张网卡分别求差后合并")
        let changed = meter.record(["b": Counters(900_001_000, 150)], at: 4.25)
        require(changed?["b"] == Rate(down: 500, up: 40), "拔掉另一张网卡不影响保留的网卡")
        let reset = meter.record(["b": Counters(5, 180)], at: 5.25)
        require(reset?["b"] == Rate(down: 0, up: 30), "单方向计数清零不产生尖峰")
        require(meter.record(nil, at: 6.25) == nil, "读取失败时不显示旧读数")
        require(meter.record(["b": Counters(2_000_000, 15)], at: 7.25) == nil, "恢复读取后重新建立基线")
        require(meter.record(["b": Counters(9_000_000, 120)], at: 3600) == nil, "睡眠或长时间停顿不计入实时速率")
        require(meter.record(["b": Counters(9_000_000, 120)], at: 3601)?["b"] == Rate(), "空闲速率为零")
        require(meter.record([:], at: 3602)?.isEmpty == true, "断网后清理状态")
        require(meter.record(["c": Counters(4_000_000, 90)], at: 3603)?.isEmpty == true, "切换网卡时不跨设备相减")
        require(LinkReader.allowed("en0", type: "IEEE80211") && LinkReader.allowed("en7", type: "Ethernet"), "允许 Wi-Fi 和以太网")
        require(["awdl0", "llw0", "utun1", "bridge100", "vmenet0", "lo0", "enX"].allSatisfy {
            !LinkReader.allowed($0, type: "Ethernet")
        } && !LinkReader.allowed("en5", type: "Bridge"), "过滤虚拟网卡、回环、网桥和隧道")
        require(RateText(0).full == "0 B/s" && RateText(500).full == "500 B/s" &&
                RateText(999_600).full == "1.00 MB/s" && RateText(1_230_000).full == "1.23 MB/s" &&
                RateText(15_000_000_000).full == "15.0 GB/s", "单位和进位")
        let csv = ",bytes_in,bytes_out,\nchrome.worker.33,4294967297,200,\nMail,Helper.34,123,0,\n"
        let procs = ProcessReader.parse(csv)
        require(procs?[ProcessKey(pid: 33, label: "chrome.worker")] == Counters(4294967297, 200) &&
                procs?[ProcessKey(pid: 34, label: "Mail,Helper")] == Counters(123, 0), "读取含标点的进程名和 64 位流量")
        let ranking = ProcessReader.top([
            ProcessKey(pid: 990011, label: "a"): Rate(down: 10, up: 30),
            ProcessKey(pid: 990012, label: "a"): Rate(down: 2, up: 100),
            ProcessKey(pid: 990013, label: "b"): Rate(down: 40, up: 1),
            ProcessKey(pid: 990014, label: "c"): Rate(down: 20, up: 10),
            ProcessKey(pid: 990015, label: "d"): Rate(down: 6, up: 1)])
        require(ranking.map(\.name) == ["a","b","c"] && ranking.first?.rate == Rate(down: 12, up: 130), "合并同一应用的进程并按总速率取前三")
    }
}
