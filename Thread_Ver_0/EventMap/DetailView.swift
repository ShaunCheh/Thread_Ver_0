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
        needsDisplayOnBoundsChange = true
        contentsScale = {
            #if os(iOS)
            return UIScreen.main.scale
            #elseif os(macOS)
            return NSScreen.main?.backingScaleFactor ?? 2.0
            #endif
        }()
    }

    override init(layer: Any) {
        super.init(layer: layer)
        needsDisplayOnBoundsChange = true
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        needsDisplayOnBoundsChange = true
    }

    override func draw(in ctx: CGContext) {
        let rect = bounds
        guard rect.width > 1, rect.height > 1 else { return }

        // background
        #if os(iOS)
        let bg = UIColor.secondarySystemBackground.cgColor
        let textColor = UIColor.label
        let font = UIFont.systemFont(ofSize: 16, weight: .semibold)
        #elseif os(macOS)
        let bg = NSColor.windowBackgroundColor.withAlphaComponent(0.95).cgColor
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
        drawLayer.contentsScale = UIScreen.main.scale
        drawLayer.frame = bounds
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
        drawLayer.contentsScale = window?.backingScaleFactor ?? NSScreen.main?.backingScaleFactor ?? 2.0
        drawLayer.frame = bounds
        drawLayer.setNeedsDisplay()
    }
}

#endif

