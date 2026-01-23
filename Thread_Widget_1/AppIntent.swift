//
//  AppIntent.swift
//  Thread_Widget_1
//
//  Created by ShaunCheh on 18/1/2026.
//

import WidgetKit
import AppIntents

// MARK: - Widget configurable Thread list (iOS 17+)

// 注意：该 Store 需要在同一 Widget Extension 内被多个文件复用（例如 Thread_Widget_1.swift），因此不能是 private
enum WidgetSharedThreadStore {
    static let appGroupSuiteName = "group.shauncheh.Thread-Ver-0"
    static let appGroupThreadsKey = "sharedThreadsJSON"
    static let appGroupHeatmapKey = "sharedThreadHeatmapWeekJSON"
    static let placeholderID = "__placeholder__"
    
    struct SharedThread: Codable, Identifiable {
        let uuid: String
        let title: String
        let createdAt: String
        var id: String { uuid }
    }
    
    static func loadThreads() -> [SharedThread] {
        guard let defaults = UserDefaults(suiteName: appGroupSuiteName) else {
            // 常见原因：App Group 未在主 App / Widget Extension 的 Signing & Capabilities 中正确配置
            print("[Widget] AppGroup UserDefaults unavailable: \(appGroupSuiteName)")
            return []
        }
        guard let data = defaults.data(forKey: appGroupThreadsKey), !data.isEmpty else {
            print("[Widget] No threads data in AppGroup (key=\(appGroupThreadsKey))")
            return []
        }
        do {
            return try JSONDecoder().decode([SharedThread].self, from: data)
        } catch {
            print("[Widget] Decode threads failed: \(error)")
            return []
        }
    }
    
    struct HeatmapWeek: Codable {
        let threadUUID: String
        let dayKeys: [String]   // 7 items, yyyyMMdd (周一→周日)
        let counts: [Int]       // 7 items, cue+move count per day
        let updatedAt: String   // yyyyMMdd_HHmmss
    }
    
    static func loadHeatmapWeek(threadUUID: String) -> HeatmapWeek? {
        guard let defaults = UserDefaults(suiteName: appGroupSuiteName) else {
            print("[Widget] AppGroup UserDefaults unavailable: \(appGroupSuiteName)")
            return nil
        }
        guard let data = defaults.data(forKey: appGroupHeatmapKey), !data.isEmpty else {
            return nil
        }
        do {
            let payload = try JSONDecoder().decode([String: HeatmapWeek].self, from: data)
            return payload[threadUUID]
        } catch {
            print("[Widget] Decode heatmap failed: \(error)")
            return nil
        }
    }
}

@available(iOSApplicationExtension 17.0, *)
struct ThreadAppEntity: AppEntity, Identifiable {
    static var typeDisplayRepresentation: TypeDisplayRepresentation = .init(name: "Thread")
    static var defaultQuery = ThreadAppEntityQuery()
    
    let id: String           // uuid
    let title: String
    
    var displayRepresentation: DisplayRepresentation {
        .init(title: LocalizedStringResource(stringLiteral: title))
    }
    
    // 注意：参数类型来自 private 容器，因此该初始化器也需要是 fileprivate
    fileprivate init(thread: WidgetSharedThreadStore.SharedThread) {
        self.id = thread.uuid
        self.title = thread.title
    }
    
    /// 当 AppGroup 里暂时没有 threads 数据时，提供一个占位选项，避免配置页“加载后直接关闭”
    fileprivate init(placeholderTitle: String) {
        self.id = WidgetSharedThreadStore.placeholderID
        self.title = placeholderTitle
    }
}

@available(iOSApplicationExtension 17.0, *)
struct ThreadAppEntityQuery: EntityQuery {
    func entities(for identifiers: [ThreadAppEntity.ID]) async throws -> [ThreadAppEntity] {
        let set = Set(identifiers)
        var result: [ThreadAppEntity] = []
        
        if set.contains(WidgetSharedThreadStore.placeholderID) {
            result.append(ThreadAppEntity(placeholderTitle: "请先打开 App 加载 Threads"))
        }
        
        let all = WidgetSharedThreadStore.loadThreads().map(ThreadAppEntity.init(thread:))
        result.append(contentsOf: all.filter { set.contains($0.id) })
        return result
    }
    
    func suggestedEntities() async throws -> [ThreadAppEntity] {
        let threads = WidgetSharedThreadStore.loadThreads()
        if threads.isEmpty {
            return [ThreadAppEntity(placeholderTitle: "请先打开 App 加载 Threads")]
        }
        return threads.map(ThreadAppEntity.init(thread:))
    }
}

@available(iOSApplicationExtension 17.0, *)
struct ThreadWidgetConfigurationIntent: WidgetConfigurationIntent {
    static var title: LocalizedStringResource { "Thread" }
    static var description: IntentDescription { "选择一个 Thread，并在 widget 中显示它的名字。" }
    
    @Parameter(title: "Thread")
    var thread: ThreadAppEntity?
    
    func perform() async throws -> some IntentResult {
        .result()
    }
}
