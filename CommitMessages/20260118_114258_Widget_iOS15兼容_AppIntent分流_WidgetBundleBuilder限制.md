20260118_114258_Widget_iOS15兼容_AppIntent分流_WidgetBundleBuilder限制

## 变更目标

- **将 Widget target 下调到 iOS 15 后依然能编译**（避免 AppIntents / iOS17-only API 触发编译错误）
- **解释并修复 `WidgetBundleBuilder` 不支持控制流** 导致的编译失败
- 当前策略：**先确保系统能发现并添加 Widget（Legacy 版本）**

## 背景与问题

- 你将 widget target 下调到 iOS 15 后，遇到以下典型问题：
  - `AppIntentConfiguration` / `containerBackground` 等 **iOS 17+** API 在低版本 target 下不可用
  - `WidgetBundle` 的 `body` 使用 `WidgetBundleBuilder`，**不能写 if/else/#available** 控制流来选择不同 Widget

## 关键改动点

- **AppIntent 版 Widget 改为 iOS 17+**（避免在 iOS 15/16 target 下编译到 iOS17-only API）
- **Legacy Widget 覆盖 iOS 15+**（StaticConfiguration，不依赖 AppIntents）
- **Bundle 中不再使用控制流**：只注册 `Thread_Widget_1_Legacy()`，保证编译通过与系统可发现

## 关键代码摘录

```swift
// Thread_Widget_1/Thread_Widget_1Bundle.swift
// struct Thread_Widget_1Bundle: WidgetBundle
// 功能：WidgetBundleBuilder 不支持 if/else/#available，因此这里不做版本分支，先只注册 Legacy Widget。
@main
struct Thread_Widget_1Bundle: WidgetBundle {
    var body: some Widget {
        // 注意：WidgetBundleBuilder 不支持 if/else/#available 控制流
        // 这里先注册一个对 iOS 15+ 可用的 Legacy Widget，确保系统可发现并可添加小组件
        Thread_Widget_1_Legacy()
    }
}
```

```swift
// Thread_Widget_1/Thread_Widget_1.swift
// struct Thread_Widget_1_Intents: Widget
// 功能：AppIntentConfiguration 及 containerBackground(.fill.tertiary, for: .widget) 属于 iOS 17+，因此将该 Widget 限定为 iOS17+。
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
```

```swift
// Thread_Widget_1/Thread_Widget_1.swift
// struct Thread_Widget_1_Legacy: Widget
// 功能：iOS 15+ 版本的 Widget（不依赖 AppIntents），使用 StaticConfiguration 保证低版本可编译与可用。
struct Thread_Widget_1_Legacy: Widget {
    let kind: String = "Thread_Widget_1"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: LegacyProvider()) { entry in
            LegacyEntryView(entry: entry)
                // 注意：containerBackground 是 iOS17+，这里通过兼容封装避免低版本编译失败
                .widgetContainerBackgroundCompat()
        }
    }
}
```

```swift
// Thread_Widget_1/AppIntent.swift
// struct ConfigurationAppIntent: WidgetConfigurationIntent
// 功能：AppIntents 基于 iOS 16+（extension），并且需要提供 perform()；用于 iOS17+ 的 AppIntentConfiguration。
@available(iOSApplicationExtension 16.0, *)
struct ConfigurationAppIntent: WidgetConfigurationIntent {
    @Parameter(title: "Favorite Emoji", default: "😃")
    var favoriteEmoji: String

    func perform() async throws -> some IntentResult {
        .result()
    }
}
```

## 后续可选方案（如果你需要 iOS17+ 的可配置 Widget）

- **方案 A（推荐简单）**：把这个 widget extension 的 deployment target 直接提高到 iOS 17
- **方案 B（更复杂）**：保留 iOS 15 legacy extension，新增一个 iOS 17+ 专用的第二个 widget extension（分别注册）

