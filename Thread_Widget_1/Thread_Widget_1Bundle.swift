//
//  Thread_Widget_1Bundle.swift
//  Thread_Widget_1
//
//  Created by ShaunCheh on 18/1/2026.
//

import WidgetKit
import SwiftUI

@main
struct Thread_Widget_1Bundle: WidgetBundle {
    var body: some Widget {
        // 注意：WidgetBundleBuilder 不支持 if/else/#available 控制流
        // 本 Extension 目标为 iOS 17+，直接注册可配置的 Thread Widget
        Thread_Widget_1_Configurable()
    }
}
