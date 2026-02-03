//
//  CanvasWorldRenderer.swift
//  Thread_Ver_0
//
//  World rendering harness: clip + apply transform + draw closure
//

import CoreGraphics
import Foundation

/// 在 screen-space 的 CGContext 上，裁剪到 viewport，并进入 world-space 变换后执行 draw 回调。
/// - 保证 restore 成功回到原始 ctx 状态。
func canvasWithWorldContext(
    _ ctx: CGContext,
    transform: CanvasWorldTransform,
    clipRectScreen: CGRect,
    drawWorld: (CGContext) -> Void
) {
    ctx.saveGState()
    defer { ctx.restoreGState() }

    // 视口裁剪（严格保证不会绘制到 HUD 区域）
    ctx.clip(to: clipRectScreen)

    // 进入 world-space
    ctx.saveGState()
    defer { ctx.restoreGState() }

    transform.applyToContextForWorldDrawing(ctx)
    drawWorld(ctx)
}

