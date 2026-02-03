//
//  EventListInteractionModels.swift
//  Thread_Ver_0
//
//  Shared interaction models for EventList (iOS/macOS)
//

import CoreGraphics
import Foundation

/// 顶/底/无：用于锚定行的贴边状态
enum AnchorEdge {
    case none
    case top
    case bottom
}

/// 圆圈拖拽连线状态（“绿圈连线”会话内使用）
struct CircleLineState {
    /// 源圆圈所属记录（Record.uuid）
    let circleRecordUUID: String
    /// 触点当前所在位置（world 坐标）
    var touchPoint: CGPoint
    /// 最近一次触发触感反馈的目标圆圈所属记录（防止在同一目标内重复触发）
    var lastHapticTargetUUID: String? = nil
}

enum LinkingMode {
    case green
}

struct LinkingState {
    var mode: LinkingMode
    /// 当前连线会话的源记录 uuid
    var sourceUUID: String
    /// 会话内活跃指针数量（iOS 多点触控；macOS 鼠标拖拽视作 1）
    var greenTouchCount: Int
}

/// 锚定需求栈：选中先入栈，连线后入栈；结束连线或取消选中时出栈
enum AnchorLayerType {
    case selected
    case linking
}

struct AnchorLayer {
    let type: AnchorLayerType
    let uuid: String
}

