//
//  Thread_Widget_1.swift
//  Thread_Widget_1
//
//  Created by ShaunCheh on 18/1/2026.
//

import WidgetKit
import SwiftUI

@available(iOSApplicationExtension 17.0, *)
struct ThreadWidgetProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> ThreadWidgetEntry {
        ThreadWidgetEntry(date: Date(), configuration: ThreadWidgetConfigurationIntent())
    }
    
    func snapshot(for configuration: ThreadWidgetConfigurationIntent, in context: Context) async -> ThreadWidgetEntry {
        ThreadWidgetEntry(date: Date(), configuration: configuration)
    }
    
    func timeline(for configuration: ThreadWidgetConfigurationIntent, in context: Context) async -> Timeline<ThreadWidgetEntry> {
        // 简单策略：每 30 分钟刷新一次，保证标题更新也能较快反映
        let now = Date()
        let next = Calendar.current.date(byAdding: .minute, value: 30, to: now) ?? now.addingTimeInterval(30 * 60)
        let entries = [
            ThreadWidgetEntry(date: now, configuration: configuration),
            ThreadWidgetEntry(date: next, configuration: configuration)
        ]
        return Timeline(entries: entries, policy: .atEnd)
    }
}

@available(iOSApplicationExtension 17.0, *)
struct ThreadWidgetEntry: TimelineEntry {
    let date: Date
    let configuration: ThreadWidgetConfigurationIntent
}

@available(iOSApplicationExtension 17.0, *)
struct ThreadWidgetEntryView: View {
    let entry: ThreadWidgetEntry
    
    var body: some View {
        let threadID = entry.configuration.thread?.id
        let heatmap = threadID.flatMap { WidgetSharedThreadStore.loadHeatmapWeek(threadUUID: $0) }
        let counts = heatmap?.counts ?? Array(repeating: 0, count: 7)
        
        VStack(alignment: .leading, spacing: 8) {
            Text(entry.configuration.thread?.title ?? "未选择 Thread")
                // 功能：Widget 里标题更克制，给热力图留空间
                .font(.subheadline)
                .fontWeight(.semibold)
                .lineLimit(2)
            
            // 当前周 7 天热力图（cue/move）
            Heatmap7View(counts: counts)
            
            Spacer()
        }
        .containerBackground(.fill.tertiary, for: .widget)
    }
}

@available(iOSApplicationExtension 17.0, *)
private struct Heatmap7View: View {
    let counts: [Int] // 7 items（周一→周日）
    
    var body: some View {
        let values = counts.count == 7 ? counts : Array(counts.prefix(7)) + Array(repeating: 0, count: max(0, 7 - counts.count))
        let maxC = max(1, values.max() ?? 0)
        
        // 功能：热力图上方显示“周几”，下方显示 7 格热力块（周一→周日）
        let weekdayLabels = ["一", "二", "三", "四", "五", "六", "日"]
        
        return VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 4) {
                ForEach(0..<7, id: \.self) { i in
                    Text(weekdayLabels[i])
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .frame(width: 10, height: 10, alignment: .center)
                        .accessibilityLabel("weekdayIndex=\(i)")
                }
            }
            
            HStack(spacing: 4) {
                ForEach(0..<7, id: \.self) { i in
                    RoundedRectangle(cornerRadius: 3)
                        .fill(color(for: values[i], max: maxC))
                        .frame(width: 10, height: 10)
                        .accessibilityLabel("weekdayIndex=\(i) count=\(values[i])")
                }
            }
        }
    }
    
    private func color(for c: Int, max: Int) -> Color {
        // 功能：把计数映射到更“绿”的颜色强度（避免系统 Color.green 在某些背景下偏灰的观感）
        if c <= 0 { return Color.secondary.opacity(0.15) }
        
        // 更饱和的绿色基底（偏亮）
        let vividGreen = Color(red: 0.10, green: 0.85, blue: 0.25)
        if c <= 1 { return vividGreen.opacity(0.35) }
        if c <= 3 { return vividGreen.opacity(0.55) }
        if c <= 6 { return vividGreen.opacity(0.75) }
        return vividGreen.opacity(0.95)
    }
}

@available(iOSApplicationExtension 17.0, *)
struct Thread_Widget_1_Configurable: Widget {
    let kind: String = "Thread_Widget_1"
    
    var body: some WidgetConfiguration {
        AppIntentConfiguration(
            kind: kind,
            intent: ThreadWidgetConfigurationIntent.self,
            provider: ThreadWidgetProvider()
        ) { entry in
            ThreadWidgetEntryView(entry: entry)
        }
        .configurationDisplayName("Thread")
        .description("选择一个 Thread，并在 widget 中显示它的名字。")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

@available(iOSApplicationExtension 17.0, *)
#Preview(as: .systemSmall) {
    Thread_Widget_1_Configurable()
} timeline: {
    ThreadWidgetEntry(date: .now, configuration: ThreadWidgetConfigurationIntent())
}
