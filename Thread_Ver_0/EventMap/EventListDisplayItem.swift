//
//  EventListDisplayItem.swift
//  Thread_Ver_0
//
//  Shared display model for EventList (iOS/macOS)
//

import Foundation

/// 用于“日期 Header 行 + Record 行”的统一显示模型
enum EventListDisplayItem: Equatable {
    case dateHeader(String)   // yyyy-MM-dd
    case record(Int)          // records 的原始索引
}

