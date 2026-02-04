//
//  CanvasTopBar.swift
//  Thread_Ver_0
//
//  Canvas UI TopBar (screen-space, fixed region)
//

import CoreGraphics
import Foundation

struct CanvasTopBarModel {
    var barHeight: CGFloat = 40
    var align: Align = .center
    var useRoundedCorners: Bool = false
    var innerPaddingX: CGFloat = 8

    enum Align {
        case left
        case center
        case right
    }
}

/// TopBar 只负责：外框 + 内部内容 clip + 提供 frame（用于分区）
struct CanvasTopBar: CanvasUIElement {
    let id: CanvasUIID
    var model: CanvasTopBarModel
    var child: CanvasUIElement

    func layout(env: CanvasUIEnv, rt: CanvasUIRuntime) -> CGRect {
        let top = env.safeInsets.top + 8
        let f = CGRect(x: 0, y: top, width: env.bounds.width, height: model.barHeight)
        rt.setFrame(id, f)
        _ = child.layout(env: env, rt: rt)
        return f
    }

    func draw(ctx: CanvasUIRenderContext, frame: CGRect, rt: CanvasUIRuntime) {
        let radius: CGFloat = model.useRoundedCorners ? 12 : 0
        canvasDrawRoundedRect(
            context: ctx.cg,
            rect: frame,
            radius: radius,
            fill: CanvasUIColor.barFill(ctx.env.appearance),
            stroke: CanvasUIColor.barStroke(ctx.env.appearance),
            lineWidth: 1
        )

        // 内容区域：clip 到 bar 内（dropdown overlay 由 child 自己决定是否在 clip 外绘制）
        ctx.cg.saveGState()
        ctx.cg.clip(to: frame)
        child.draw(ctx: ctx, frame: frame, rt: rt)
        ctx.cg.restoreGState()
    }

    func hitTest(_ p: CGPoint, frame: CGRect, env: CanvasUIEnv, rt: CanvasUIRuntime) -> CanvasUIID? {
        // 交给 child 处理 overlay 优先；若 child 未命中但点在 bar 内，则命中自身（用于空白拖动 scrollX 等）
        if let hit = child.hitTest(p, frame: frame, env: env, rt: rt) { return hit }
        return frame.contains(p) ? id : nil
    }

    func handle(_ e: CanvasPointerEvent, frame: CGRect, env: CanvasUIEnv, rt: CanvasUIRuntime) -> Bool {
        child.handle(e, frame: frame, env: env, rt: rt)
    }
}

