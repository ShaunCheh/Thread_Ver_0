//
//  CanvasWorld.swift
//  Thread_Ver_0
//
//  World <-> Screen transform helpers for CanvasUI (zoom/pan + viewport partition)
//

import CoreGraphics
import Foundation

struct CanvasCamera2D: Equatable {
    /// 统一缩放（world -> screen）
    var scale: CGFloat
    /// 世界窗口左上角（world 坐标）
    var offsetWorld: CGPoint
}

struct CanvasViewport: Equatable {
    /// 列表/画布在屏幕坐标中的视口区域（分区后：从顶部栏目底边开始）
    var screenRect: CGRect
}

/// world -> screen: 先减 offsetWorld，再乘 scale，再加 viewport.screenRect.origin
struct CanvasWorldTransform {
    var camera: CanvasCamera2D
    var viewport: CanvasViewport

    func applyToContextForWorldDrawing(_ ctx: CGContext) {
        // 先把局部屏幕原点移动到 viewport 左上角
        ctx.translateBy(x: viewport.screenRect.minX, y: viewport.screenRect.minY)
        // 再做 world -> screen：screen = (world - offset) * scale
        let s = max(camera.scale, 0.0001)
        ctx.scaleBy(x: s, y: s)
        ctx.translateBy(x: -camera.offsetWorld.x, y: -camera.offsetWorld.y)
    }

    func screenToWorld(_ pScreen: CGPoint) -> CGPoint {
        let s = max(camera.scale, 0.0001)
        let local = CGPoint(x: pScreen.x - viewport.screenRect.minX,
                            y: pScreen.y - viewport.screenRect.minY)
        return CGPoint(x: camera.offsetWorld.x + local.x / s,
                       y: camera.offsetWorld.y + local.y / s)
    }

    func worldToScreen(_ pWorld: CGPoint) -> CGPoint {
        let s = max(camera.scale, 0.0001)
        let local = CGPoint(x: (pWorld.x - camera.offsetWorld.x) * s,
                            y: (pWorld.y - camera.offsetWorld.y) * s)
        return CGPoint(x: viewport.screenRect.minX + local.x,
                       y: viewport.screenRect.minY + local.y)
    }
}

