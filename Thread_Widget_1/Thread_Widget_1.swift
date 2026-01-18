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
        VStack(alignment: .leading, spacing: 8) {
            Text("Thread")
                .font(.caption)
                .foregroundStyle(.secondary)
            
            Text(entry.configuration.thread?.title ?? "未选择 Thread")
                .font(.headline)
                .lineLimit(2)
            
            Spacer()
        }
        .containerBackground(.fill.tertiary, for: .widget)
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
