//
//  Templates.swift
//  Thread_Ver_0
//
//  Created by Shaun on 2025/11/23.
//

import Foundation

struct CheckInTemplate: Codable, Identifiable {
    let uuid: String            // 唯一ID
    let createdAt: String       // 创建时间（ISO8601字符串）
    let thread: String          // 所属线程名称或ID（来自 Threads.json）
    let name: String            // 模版名称
    
    // Identifiable 适配
    var id: String { uuid }
}
