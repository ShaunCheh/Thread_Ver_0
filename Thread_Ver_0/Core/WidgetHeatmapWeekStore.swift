import Foundation
#if os(iOS)
import WidgetKit
#endif

// MARK: - Widget Heatmap (Current Week, 7 days)
/// File: Thread_Ver_0/Core/WidgetHeatmapWeekStore.swift
/// 功能：主 App 将“当前周 7 天”的热力图（cue/move 计数）写入 App Group，供 Widget 读取展示
///
/// 说明：
/// - Widget Extension 不能直接读取用户选择文件夹（security-scoped）下的 defaultStore1.txt
/// - 因此必须由主 App 预聚合并通过 App Group 共享数据
enum WidgetHeatmapWeekStore {
    // 与 ThreadStore / WidgetSharedThreadStore 保持一致
    private static let appGroupSuiteName = "group.shauncheh.Thread-Ver-0"
    private static let appGroupHeatmapKey = "sharedThreadHeatmapWeekJSON"
    private static let widgetKind = "Thread_Widget_1"
    
    struct HeatmapWeek: Codable {
        let threadUUID: String
        /// 7 items, yyyyMMdd，顺序：周一→周日
        let dayKeys: [String]
        /// 7 items, cue+move count per dayKey
        let counts: [Int]
        /// yyyyMMdd_HHmmss
        let updatedAt: String
    }
    
    /// 主 App：从 records 聚合“当前周（周一~周日）”7天热力图，并写入 App Group
    /// - Parameters:
    ///   - records: 已加载的记录数组（通常来自 defaultStore1.txt）
    ///   - now: 用于确定“当前周”的参考时间
    static func syncCurrentWeekToAppGroup(records: [Record], now: Date = Date()) {
        let cal = mondayFirstGregorianCalendar()
        let dayKeys = currentWeekDayKeys(now: now, calendar: cal) // Monday -> Sunday
        guard dayKeys.count == 7 else { return }
        
        // threadUUID -> counts[7]
        var map: [String: [Int]] = [:]
        
        for r in records {
            // 口径：cue/move 都算
            if r.type != .cue && r.type != .move { continue }
            guard let refs = r.threadRefs, !refs.isEmpty else { continue }
            
            let day = String(r.time.prefix(8)) // yyyyMMdd
            guard let idx = dayKeys.firstIndex(of: day) else { continue }
            
            for tid in refs {
                if map[tid] == nil { map[tid] = Array(repeating: 0, count: 7) }
                map[tid]![idx] += 1
            }
        }
        
        let updatedAt = yyyyMMdd_HHmmss(now)
        var payload: [String: HeatmapWeek] = [:]
        for (tid, counts) in map {
            payload[tid] = HeatmapWeek(threadUUID: tid, dayKeys: dayKeys, counts: counts, updatedAt: updatedAt)
        }
        
        guard let defaults = UserDefaults(suiteName: appGroupSuiteName) else { return }
        do {
            let data = try JSONEncoder().encode(payload)
            defaults.set(data, forKey: appGroupHeatmapKey)
            #if os(iOS)
            // 功能：主 App 主动触发 widget 刷新，避免等待 timeline policy
            WidgetCenter.shared.reloadTimelines(ofKind: widgetKind)
            #endif
        } catch {
            // Debugger 在 WidgetKit extension 不可用；这里保持静默或按需接入日志
        }
    }
    
    // MARK: - Helpers (week keys)
    
    private static func mondayFirstGregorianCalendar() -> Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.locale = Locale(identifier: "en_US_POSIX")
        cal.firstWeekday = 2 // Monday
        return cal
    }
    
    /// 返回当前周（周一~周日）的 7 个 yyyyMMdd
    private static func currentWeekDayKeys(now: Date, calendar: Calendar) -> [String] {
        guard let weekInterval = calendar.dateInterval(of: .weekOfYear, for: now) else { return [] }
        // weekInterval.start 受 firstWeekday 影响；我们已设为周一
        let start = weekInterval.start
        return (0..<7).compactMap { i in
            guard let d = calendar.date(byAdding: .day, value: i, to: start) else { return nil }
            return yyyyMMdd(d)
        }
    }
    
    private static func yyyyMMdd(_ d: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyyMMdd"
        return f.string(from: d)
    }
    
    private static func yyyyMMdd_HHmmss(_ d: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyyMMdd_HHmmss"
        return f.string(from: d)
    }
}

