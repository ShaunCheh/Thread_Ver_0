//
//  AppIntent.swift
//  Thread_Widget_1
//
//  Created by ShaunCheh on 18/1/2026.
//

import WidgetKit
import AppIntents

@available(iOSApplicationExtension 16.0, *)
struct ConfigurationAppIntent: WidgetConfigurationIntent {
    static var title: LocalizedStringResource { "Configuration" }
    static var description: IntentDescription { "This is an example widget." }

    // An example configurable parameter.
    @Parameter(title: "Favorite Emoji", default: "😃")
    var favoriteEmoji: String

    /// AppIntent 协议要求：在 Widget extension（iOS 16+）提供 perform()
    func perform() async throws -> some IntentResult {
        .result()
    }
}
