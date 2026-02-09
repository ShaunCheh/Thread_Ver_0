//
//  DetailView.swift
//  Thread_Ver_0
//
//  EventMap Detail view (CALayer self-draw)
//

import Foundation
import CoreGraphics
import QuartzCore

#if os(iOS)
import UIKit
#elseif os(macOS)
import AppKit
#endif

/// DetailDrawLayer
/// - Purpose: 以 CALayer 自绘方式渲染 Detail 区域（当前仅绘制 “Detail” 文本）
final class DetailDrawLayer: CALayer {
    override init() {
        super.init()
        commonInit()
    }

    override init(layer: Any) {
        super.init(layer: layer)
        commonInit()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        commonInit()
    }
    
    private func commonInit() {
        needsDisplayOnBoundsChange = true
        
        // 禁用隐式动画（根因修复）：
        // DetailView 在拖拽分割线时会频繁更新 drawLayer.frame（本质是 bounds/position）。
        // drawLayer 作为手动添加的 CALayer 子层，默认会走 CoreAnimation 的隐式 actions，
        // 造成“绿色区域追帧扩张/不能即时铺满”。
        actions = [
            "bounds": NSNull(),
            "position": NSNull(),
            "contents": NSNull()
        ]
        
        contentsScale = {
            #if os(iOS)
            return UIScreen.main.scale
            #elseif os(macOS)
            return NSScreen.main?.backingScaleFactor ?? 2.0
            #endif
        }()
    }

    override func draw(in ctx: CGContext) {
        let rect = bounds
        guard rect.width > 1, rect.height > 1 else { return }

        // background
        #if os(iOS)
        let bg = UIColor.systemGreen.cgColor
        let textColor = UIColor.label
        let font = UIFont.systemFont(ofSize: 16, weight: .semibold)
        #elseif os(macOS)
        let bg = NSColor.systemGreen.cgColor
        let textColor = NSColor.labelColor
        let font = NSFont.systemFont(ofSize: 16, weight: .semibold)
        #endif

        ctx.saveGState()
        ctx.setFillColor(bg)
        ctx.fill(rect)

        // title text: "Detail"
        let title = "Detail" as NSString
        let paragraphStyle = NSMutableParagraphStyle()
        paragraphStyle.alignment = .left
        paragraphStyle.lineBreakMode = .byTruncatingTail
        let attrs: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: textColor,
            .paragraphStyle: paragraphStyle
        ]
        let textRect = rect.insetBy(dx: 16, dy: 12)
        title.draw(in: textRect, withAttributes: attrs)

        ctx.restoreGState()
    }
}

#if os(iOS)

/// DetailView (iOS)
/// - Purpose: 承载 DetailDrawLayer，负责 frame/scale 同步与重绘触发
final class DetailView: UIView {
    let drawLayer = DetailDrawLayer()

    override init(frame: CGRect) {
        super.init(frame: frame)
        commonInit()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        commonInit()
    }

    private func commonInit() {
        backgroundColor = .clear
        layer.addSublayer(drawLayer)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        drawLayer.removeAllAnimations()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        drawLayer.contentsScale = UIScreen.main.scale
        drawLayer.frame = bounds
        CATransaction.commit()
        drawLayer.setNeedsDisplay()
    }
}

#elseif os(macOS)

/// DetailView (macOS)
/// - Purpose: 承载 DetailDrawLayer，负责 frame/scale 同步与重绘触发
final class DetailView: NSView {
    let drawLayer = DetailDrawLayer()

    override var isFlipped: Bool { true }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        commonInit()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        commonInit()
    }

    private func commonInit() {
        wantsLayer = true
        layer?.backgroundColor = nil
        layer?.addSublayer(drawLayer)
    }

    override func layout() {
        super.layout()
        drawLayer.removeAllAnimations()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        drawLayer.contentsScale = window?.backingScaleFactor ?? NSScreen.main?.backingScaleFactor ?? 2.0
        drawLayer.frame = bounds
        CATransaction.commit()
        drawLayer.setNeedsDisplay()
    }
}

#endif

