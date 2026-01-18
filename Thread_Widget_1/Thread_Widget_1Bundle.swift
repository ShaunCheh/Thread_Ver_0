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
        // 这里先注册一个对 iOS 15+ 可用的 Legacy Widget，确保系统可发现并可添加小组件
        Thread_Widget_1_Legacy()
    }
}
