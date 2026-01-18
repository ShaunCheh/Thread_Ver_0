//
//  Thread_Widget_1.swift
//  Thread_Widget_1
//
//  Created by ShaunCheh on 18/1/2026.
//

import WidgetKit
import SwiftUI

// MARK: - iOS 17+ (AppIntents)

@available(iOSApplicationExtension 17.0, *)
struct IntentsProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> IntentsEntry {
        IntentsEntry(date: Date(), configuration: ConfigurationAppIntent())
    }

    func snapshot(for configuration: ConfigurationAppIntent, in context: Context) async -> IntentsEntry {
        IntentsEntry(date: Date(), configuration: configuration)
    }
    
    func timeline(for configuration: ConfigurationAppIntent, in context: Context) async -> Timeline<IntentsEntry> {
        var entries: [IntentsEntry] = []
        let currentDate = Date()
        for hourOffset in 0 ..< 5 {
            let entryDate = Calendar.current.date(byAdding: .hour, value: hourOffset, to: currentDate)!
            entries.append(IntentsEntry(date: entryDate, configuration: configuration))
        }
        return Timeline(entries: entries, policy: .atEnd)
    }
}

@available(iOSApplicationExtension 17.0, *)
struct IntentsEntry: TimelineEntry {
    let date: Date
    let configuration: ConfigurationAppIntent
}

@available(iOSApplicationExtension 17.0, *)
struct Thread_Widget_1IntentsEntryView: View {
    var entry: IntentsEntry

    var body: some View {
        Text("Time:")
        Text(entry.date, style: .time)

        Text("Favorite Emoji:")
        Text(entry.configuration.favoriteEmoji)
    }
}

@available(iOSApplicationExtension 17.0, *)
struct Thread_Widget_1_Intents: Widget {
    let kind: String = "Thread_Widget_1"

    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: kind, intent: ConfigurationAppIntent.self, provider: IntentsProvider()) { entry in
            Thread_Widget_1IntentsEntryView(entry: entry)
                .containerBackground(.fill.tertiary, for: .widget)
        }
    }
}

@available(iOSApplicationExtension 17.0, *)
extension ConfigurationAppIntent {
    fileprivate static var smiley: ConfigurationAppIntent {
        let intent = ConfigurationAppIntent()
        intent.favoriteEmoji = "😀"
        return intent
    }
    
    fileprivate static var starEyes: ConfigurationAppIntent {
        let intent = ConfigurationAppIntent()
        intent.favoriteEmoji = "🤩"
        return intent
    }
}

// MARK: - iOS 15 (no AppIntents)

struct LegacyEntry: TimelineEntry {
    let date: Date
}

struct LegacyProvider: TimelineProvider {
    func placeholder(in context: Context) -> LegacyEntry {
        LegacyEntry(date: Date())
    }

    func getSnapshot(in context: Context, completion: @escaping (LegacyEntry) -> Void) {
        completion(LegacyEntry(date: Date()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<LegacyEntry>) -> Void) {
        var entries: [LegacyEntry] = []
        let currentDate = Date()
        for hourOffset in 0 ..< 5 {
            let entryDate = Calendar.current.date(byAdding: .hour, value: hourOffset, to: currentDate)!
            entries.append(LegacyEntry(date: entryDate))
        }
        completion(Timeline(entries: entries, policy: .atEnd))
    }
}

struct LegacyEntryView: View {
    let entry: LegacyEntry

    var body: some View {
        Text("Time:")
        Text(entry.date, style: .time)
        Text("Favorite Emoji:")
        Text("😃")
    }
}

struct Thread_Widget_1_Legacy: Widget {
    let kind: String = "Thread_Widget_1"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: LegacyProvider()) { entry in
            LegacyEntryView(entry: entry)
                .widgetContainerBackgroundCompat()
        }
    }
}

// MARK: - Compat

private extension View {
    /// 兼容 iOS 15/16：`containerBackground(_:for:)` 是 iOS 17+ 才有
    @ViewBuilder
    func widgetContainerBackgroundCompat() -> some View {
        if #available(iOSApplicationExtension 17.0, *) {
            self.containerBackground(.fill.tertiary, for: .widget)
        } else {
            self
        }
    }
}

@available(iOSApplicationExtension 17.0, *)
#Preview(as: .systemSmall) {
    Thread_Widget_1_Legacy()
} timeline: {
    LegacyEntry(date: .now)
}

@available(iOSApplicationExtension 17.0, *)
#Preview(as: .systemSmall) {
    Thread_Widget_1_Intents()
} timeline: {
    IntentsEntry(date: .now, configuration: .smiley)
    IntentsEntry(date: .now, configuration: .starEyes)
}
