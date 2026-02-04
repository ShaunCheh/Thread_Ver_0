//
//  CanvasUI.swift
//  Thread_Ver_0
//
//  Immediate-mode Canvas UI (方案A) - Core Types
//

import CoreGraphics
import Foundation

#if os(iOS)
import UIKit
#elseif os(macOS)
import AppKit
#endif

// MARK: - Stable ID

/// 组件稳定 ID（用于 retained state 与命中缓存）
/// - 约定：同一棵 UI 树内必须唯一
struct CanvasUIID: Hashable, CustomStringConvertible {
    let raw: String
    var description: String { raw }
}

// MARK: - Pointer / Input

enum CanvasPointerPhase {
    case began
    case moved
    case ended
    case cancelled
    case scrollWheel
}

struct CanvasPointerEvent {
    let id: Int
    let phase: CanvasPointerPhase
    /// 屏幕坐标点（与 view.bounds 同坐标系）
    let location: CGPoint
    /// phase=moved/scrollWheel 时的增量（屏幕坐标）
    let delta: CGPoint
    /// 仅用于调试/扩展（macOS modifier flags 等）
    let flags: Int
}

// MARK: - Environment

enum CanvasUIAppearance: Equatable {
    case light
    case dark
    case unspecified
}

struct CanvasUIEnv {
    let bounds: CGRect
    let safeInsets: CanvasInsets
    /// 当前系统外观（用于动态色解析）
    let appearance: CanvasUIAppearance

    init(bounds: CGRect, safeInsets: CanvasInsets, appearance: CanvasUIAppearance = .unspecified) {
        self.bounds = bounds
        self.safeInsets = safeInsets
        self.appearance = appearance
    }
}

struct CanvasInsets: Equatable {
    var top: CGFloat
    var left: CGFloat
    var right: CGFloat
    var bottom: CGFloat

    static let zero = CanvasInsets(top: 0, left: 0, right: 0, bottom: 0)

    #if os(iOS)
    init(_ insets: UIEdgeInsets) {
        self.top = insets.top
        self.left = insets.left
        self.right = insets.right
        self.bottom = insets.bottom
    }
    #endif

    init(top: CGFloat, left: CGFloat, right: CGFloat, bottom: CGFloat) {
        self.top = top
        self.left = left
        self.right = right
        self.bottom = bottom
    }
}

// MARK: - Rendering Context

struct CanvasUIRenderContext {
    let cg: CGContext
    let env: CanvasUIEnv
}

// MARK: - Runtime (state + hit + capture)

final class CanvasUIRuntime {
    struct StateStore {
        fileprivate var any: [CanvasUIID: Any] = [:]
    }

    var state = StateStore()

    /// 每帧布局缓存：id -> frame（屏幕坐标）
    private(set) var frames: [CanvasUIID: CGRect] = [:]

    /// pointer capture：进入 scroll/drag 后独占 pointer
    private(set) var captureByPointer: [Int: CanvasUIID] = [:]

    /// pointer down：用于“按下高亮/抬手触发/滑出取消”
    private(set) var downByPointer: [Int: CanvasUIID] = [:]

    func beginFrame() {
        frames.removeAll(keepingCapacity: true)
    }

    func setFrame(_ id: CanvasUIID, _ frame: CGRect) {
        frames[id] = frame
    }

    func frame(of id: CanvasUIID) -> CGRect? { frames[id] }

    func capture(pointerId: Int, by id: CanvasUIID) {
        captureByPointer[pointerId] = id
    }

    func releaseCapture(pointerId: Int) {
        captureByPointer.removeValue(forKey: pointerId)
    }

    func setDown(pointerId: Int, id: CanvasUIID?) {
        if let id { downByPointer[pointerId] = id }
        else { downByPointer.removeValue(forKey: pointerId) }
    }

    func downId(pointerId: Int) -> CanvasUIID? { downByPointer[pointerId] }

    /// 读取/写入组件私有状态（按 id 持久化）
    func getState<T>(_ id: CanvasUIID, _ type: T.Type, default makeDefault: () -> T) -> T {
        if let v = state.any[id] as? T { return v }
        let v = makeDefault()
        state.any[id] = v
        return v
    }

    func setState<T>(_ id: CanvasUIID, _ value: T) {
        state.any[id] = value
    }
}

// MARK: - Element Protocol

protocol CanvasUIElement {
    var id: CanvasUIID { get }

    /// 返回自身 frame（屏幕坐标）；实现必须写入 runtime.frame
    func layout(env: CanvasUIEnv, rt: CanvasUIRuntime) -> CGRect

    func draw(ctx: CanvasUIRenderContext, frame: CGRect, rt: CanvasUIRuntime)

    /// 命中：返回被命中的最内层 id（用于事件分发），nil 表示未命中
    func hitTest(_ p: CGPoint, frame: CGRect, env: CanvasUIEnv, rt: CanvasUIRuntime) -> CanvasUIID?

    /// 处理事件；返回 true 表示已消耗（host 不再向列表传递）
    func handle(_ e: CanvasPointerEvent, frame: CGRect, env: CanvasUIEnv, rt: CanvasUIRuntime) -> Bool
}

