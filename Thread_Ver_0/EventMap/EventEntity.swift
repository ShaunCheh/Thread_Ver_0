//
//  EventEntity.swift
//  Thread_Ver_0
//
//  Created by Shaun on 2025/10/7.
//

import Foundation
import CoreGraphics

#if os(iOS)
import UIKit
#elseif os(macOS)
import AppKit
#endif

/// EventEntity - 纯绘制逻辑类（不是 SwiftUI View）
/// 负责在给定的 CGRect 区域内绘制单个 Record
/// 由 EventList 调用进行批量绘制
class EventEntity {
    /// 基础文本高度
    // 需要在 detail 下方增加一行 type 标签（cue/move），因此适当提高行高避免重叠
    static let baseItemHeight: CGFloat = 78
    
    /// 项目间距
    static let itemSpacing: CGFloat = 8
    
    /// 保持向后兼容的静态属性
    static let itemHeight: CGFloat = baseItemHeight
    
    /// 动态计算行高（现在不再需要额外高度，因为用圆圈表示）
    /// - Parameter record: 要显示的记录
    /// - Returns: 该记录所需的高度
    static func itemHeight(for record: Record) -> CGFloat {
        return baseItemHeight
    }
    
    /// 在指定区域绘制 Record
    /// - Parameters:
    ///   - record: 要绘制的记录
    ///   - rect: 绘制区域
    ///   - context: 图形上下文
    static func draw(record: Record, in rect: CGRect, context: CGContext) {
        draw(record: record, in: rect, context: context, dateHeader: nil)
    }
    
    /// 在指定区域绘制 Record（可选绘制日期 Header）
    /// - Parameters:
    ///   - record: 要绘制的记录
    ///   - rect: 绘制区域
    ///   - context: 图形上下文
    ///   - dateHeader: 若不为 nil，则在卡片顶部绘制一行日期文本（用于“按日期分组”的视觉分割）
    static func draw(record: Record, in rect: CGRect, context: CGContext, dateHeader: String?) {
        #if os(iOS)
        // 旧 API：保持默认灰底（不随缩放染色）
        drawBackground(record: record, in: rect, context: context, tintProgress: 0)
        drawContent(record: record, in: rect, context: context, dateHeader: dateHeader)
        #elseif os(macOS)
        // 旧 API：保持默认灰底（不随缩放染色）
        drawBackground(record: record, in: rect, context: context, tintProgress: 0)
        drawContent(record: record, in: rect, context: context, dateHeader: dateHeader)
        #endif
    }

    // MARK: - Split Draw (方案C：背景层 / 内容层)

    /// 绘制卡片背景与边框（不绘制文本/标签）
    /// - tintProgress: 0=使用默认灰底；1=变为与 cue/move 标签相同的底色（含 alpha=0.9）
    static func drawBackground(record: Record, in rect: CGRect, context: CGContext, tintProgress: CGFloat) {
        #if os(iOS)
        drawBackgroundIOS(record: record, in: rect, context: context, tintProgress: tintProgress)
        #elseif os(macOS)
        drawBackgroundMacOS(record: record, in: rect, context: context, tintProgress: tintProgress)
        #endif
    }

    /// 绘制卡片内容（文本 + cue/move 标签），不包含背景与边框
    static func drawContent(record: Record, in rect: CGRect, context: CGContext, dateHeader: String? = nil) {
        #if os(iOS)
        drawContentIOS(record: record, in: rect, context: context, dateHeader: dateHeader)
        #elseif os(macOS)
        drawContentMacOS(record: record, in: rect, context: context, dateHeader: dateHeader)
        #endif
    }

    private static func clamp01(_ x: CGFloat) -> CGFloat { max(0, min(1, x)) }
    
    #if os(iOS)
    /// iOS 平台绘制实现
    private static func drawIOS(record: Record, in rect: CGRect, context: CGContext, dateHeader: String?) {
        drawBackgroundIOS(record: record, in: rect, context: context, tintProgress: 0)
        drawContentIOS(record: record, in: rect, context: context, dateHeader: dateHeader)
    }

    private static func resolved(_ c: UIColor) -> UIColor {
        // 解析动态色到当前屏幕 trait（用于深浅色正确插值）
        c.resolvedColor(with: UIScreen.main.traitCollection)
    }

    private static func rgba(_ c: UIColor) -> (CGFloat, CGFloat, CGFloat, CGFloat)? {
        let cc = resolved(c)
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        guard cc.getRed(&r, green: &g, blue: &b, alpha: &a) else { return nil }
        return (r, g, b, a)
    }

    private static func lerpColor(_ a: UIColor, _ b: UIColor, t: CGFloat) -> UIColor {
        let tt = clamp01(t)
        guard let A = rgba(a), let B = rgba(b) else { return tt >= 0.999 ? resolved(b) : resolved(a) }
        let r = A.0 + (B.0 - A.0) * tt
        let g = A.1 + (B.1 - A.1) * tt
        let bb = A.2 + (B.2 - A.2) * tt
        let alpha = A.3 + (B.3 - A.3) * tt
        return UIColor(red: r, green: g, blue: bb, alpha: alpha)
    }

    private static func tagBgColorIOS(for record: Record) -> UIColor {
        (record.type == .cue)
            ? UIColor.systemOrange.withAlphaComponent(0.9)
            : UIColor.systemGreen.withAlphaComponent(0.9)
    }

    private static func drawBackgroundIOS(record: Record, in rect: CGRect, context: CGContext, tintProgress: CGFloat) {
        let backgroundPath = UIBezierPath(roundedRect: rect, cornerRadius: 8)

        // base（旧行为）
        let baseFill = UIColor.systemGray6
        let baseStroke = UIColor.systemGray4

        // target（与标签底色一致，含 alpha=0.9）
        let target = tagBgColorIOS(for: record)

        let t = clamp01(tintProgress)
        let fill = lerpColor(baseFill, target, t: t)
        let stroke = lerpColor(baseStroke, target, t: t)

        context.setFillColor(fill.cgColor)
        backgroundPath.fill()

        context.setStrokeColor(stroke.cgColor)
        context.setLineWidth(1)
        backgroundPath.stroke()
    }

    private static func drawContentIOS(record: Record, in rect: CGRect, context: CGContext, dateHeader: String?) {
        // 仅绘制文本 + 标签（背景/边框由 drawBackgroundIOS 负责）
        let baseTextRect = rect.insetBy(dx: 12, dy: 10)
        let paragraphStyle = NSMutableParagraphStyle()
        paragraphStyle.lineBreakMode = .byTruncatingTail
        paragraphStyle.alignment = .left

        let detailAttributes: [NSAttributedString.Key: Any] = [
            .font: UIFont.systemFont(ofSize: 16, weight: .medium),
            .foregroundColor: UIColor.label,
            .paragraphStyle: paragraphStyle
        ]

        // 预留底部区域绘制 type 标签
        let tagHeight: CGFloat = 20
        let tagGap: CGFloat = 8
        let contentRect = CGRect(
            x: baseTextRect.minX,
            y: baseTextRect.minY,
            width: baseTextRect.width,
            height: max(0, baseTextRect.height - tagHeight - tagGap)
        )

        if let dateHeader, !dateHeader.isEmpty {
            let headerHeight: CGFloat = 14
            let headerRect = CGRect(x: contentRect.minX, y: contentRect.minY, width: contentRect.width, height: headerHeight)
            let headerAttributes: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: 12, weight: .semibold),
                .foregroundColor: UIColor.secondaryLabel,
                .paragraphStyle: paragraphStyle
            ]
            (dateHeader as NSString).draw(in: headerRect, withAttributes: headerAttributes)

            let detailRect = CGRect(
                x: contentRect.minX,
                y: contentRect.minY + headerHeight + 6,
                width: contentRect.width,
                height: max(0, contentRect.height - headerHeight - 6)
            )
            (record.detail as NSString).draw(in: detailRect, withAttributes: detailAttributes)
        } else {
            (record.detail as NSString).draw(in: contentRect, withAttributes: detailAttributes)
        }

        // 绘制 type 标签（cue/move）— 位于 detail 下方
        let tagText = record.type.rawValue as NSString
        let tagFont = UIFont.systemFont(ofSize: 12, weight: .semibold)
        let tagPaddingX: CGFloat = 10
        let tagTextSize = tagText.size(withAttributes: [.font: tagFont])
        let tagWidth = min(baseTextRect.width, tagTextSize.width + tagPaddingX * 2)
        let tagRect = CGRect(
            x: baseTextRect.minX,
            y: baseTextRect.maxY - tagHeight,
            width: tagWidth,
            height: tagHeight
        )

        let tagBgColor = tagBgColorIOS(for: record)
        let tagPath = UIBezierPath(roundedRect: tagRect, cornerRadius: tagHeight / 2)
        context.setFillColor(tagBgColor.cgColor)
        tagPath.fill()

        let tagAttributes: [NSAttributedString.Key: Any] = [
            .font: tagFont,
            .foregroundColor: UIColor.white,
            .paragraphStyle: paragraphStyle
        ]
        // 垂直居中绘制，避免字形下半部被裁剪
        let textX = tagRect.minX + tagPaddingX
        let textY = tagRect.midY - tagTextSize.height / 2
        tagText.draw(at: CGPoint(x: textX, y: textY), withAttributes: tagAttributes)
    }
    #endif
    
    #if os(macOS)
    /// macOS 平台绘制实现
    private static func drawMacOS(record: Record, in rect: CGRect, context: CGContext, dateHeader: String?) {
        drawBackgroundMacOS(record: record, in: rect, context: context, tintProgress: 0)
        drawContentMacOS(record: record, in: rect, context: context, dateHeader: dateHeader)
    }

    private static func rgba(_ c: NSColor) -> (CGFloat, CGFloat, CGFloat, CGFloat)? {
        guard let rgb = c.usingColorSpace(.deviceRGB) else { return nil }
        return (rgb.redComponent, rgb.greenComponent, rgb.blueComponent, rgb.alphaComponent)
    }

    private static func lerpColor(_ a: NSColor, _ b: NSColor, t: CGFloat) -> NSColor {
        let tt = clamp01(t)
        guard let A = rgba(a), let B = rgba(b) else { return tt >= 0.999 ? b : a }
        let r = A.0 + (B.0 - A.0) * tt
        let g = A.1 + (B.1 - A.1) * tt
        let bb = A.2 + (B.2 - A.2) * tt
        let alpha = A.3 + (B.3 - A.3) * tt
        return NSColor(deviceRed: r, green: g, blue: bb, alpha: alpha)
    }

    private static func tagBgColorMac(for record: Record) -> NSColor {
        (record.type == .cue)
            ? NSColor.systemOrange.withAlphaComponent(0.9)
            : NSColor.systemGreen.withAlphaComponent(0.9)
    }

    private static func drawBackgroundMacOS(record: Record, in rect: CGRect, context: CGContext, tintProgress: CGFloat) {
        let backgroundPath = NSBezierPath(roundedRect: rect, xRadius: 8, yRadius: 8)

        // base（旧行为）
        let baseFill = NSColor.systemGray.withAlphaComponent(0.1)
        let baseStroke = NSColor.systemGray.withAlphaComponent(0.3)

        // target（与标签底色一致，含 alpha=0.9）
        let target = tagBgColorMac(for: record)

        let t = clamp01(tintProgress)
        let fill = lerpColor(baseFill, target, t: t)
        let stroke = lerpColor(baseStroke, target, t: t)

        fill.setFill()
        backgroundPath.fill()

        context.setStrokeColor(stroke.cgColor)
        context.setLineWidth(1)
        backgroundPath.stroke()
    }

    private static func drawContentMacOS(record: Record, in rect: CGRect, context: CGContext, dateHeader: String?) {
        // 仅绘制文本 + 标签（背景/边框由 drawBackgroundMacOS 负责）
        let baseTextRect = rect.insetBy(dx: 12, dy: 10)
        let paragraphStyle = NSMutableParagraphStyle()
        paragraphStyle.lineBreakMode = .byTruncatingTail
        paragraphStyle.alignment = .left

        let detailAttributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 16, weight: .medium),
            .foregroundColor: NSColor.labelColor,
            .paragraphStyle: paragraphStyle
        ]

        // 预留底部区域绘制 type 标签
        let tagHeight: CGFloat = 20
        let tagGap: CGFloat = 8
        let contentRect = CGRect(
            x: baseTextRect.minX,
            y: baseTextRect.minY,
            width: baseTextRect.width,
            height: max(0, baseTextRect.height - tagHeight - tagGap)
        )

        if let dateHeader, !dateHeader.isEmpty {
            let headerHeight: CGFloat = 14
            let headerRect = CGRect(x: contentRect.minX, y: contentRect.minY, width: contentRect.width, height: headerHeight)
            let headerAttributes: [NSAttributedString.Key: Any] = [
                .font: NSFont.systemFont(ofSize: 12, weight: .semibold),
                .foregroundColor: NSColor.secondaryLabelColor,
                .paragraphStyle: paragraphStyle
            ]
            (dateHeader as NSString).draw(in: headerRect, withAttributes: headerAttributes)

            let detailRect = CGRect(
                x: contentRect.minX,
                y: contentRect.minY + headerHeight + 6,
                width: contentRect.width,
                height: max(0, contentRect.height - headerHeight - 6)
            )
            (record.detail as NSString).draw(in: detailRect, withAttributes: detailAttributes)
        } else {
            (record.detail as NSString).draw(in: contentRect, withAttributes: detailAttributes)
        }

        // 绘制 type 标签（cue/move）
        let tagText = record.type.rawValue as NSString
        let tagFont = NSFont.systemFont(ofSize: 12, weight: .semibold)
        let tagPaddingX: CGFloat = 10
        let tagTextSize = tagText.size(withAttributes: [.font: tagFont])
        let tagWidth = min(baseTextRect.width, tagTextSize.width + tagPaddingX * 2)
        let tagRect = CGRect(
            x: baseTextRect.minX,
            y: baseTextRect.maxY - tagHeight,
            width: tagWidth,
            height: tagHeight
        )

        let tagBgColor = tagBgColorMac(for: record)
        let tagPath = NSBezierPath(roundedRect: tagRect, xRadius: tagHeight / 2, yRadius: tagHeight / 2)
        tagBgColor.setFill()
        tagPath.fill()

        let tagAttributes: [NSAttributedString.Key: Any] = [
            .font: tagFont,
            .foregroundColor: NSColor.white,
            .paragraphStyle: paragraphStyle
        ]
        // 垂直居中绘制，避免字形下半部被裁剪
        let textX = tagRect.minX + tagPaddingX
        let textY = tagRect.midY - tagTextSize.height / 2
        tagText.draw(at: CGPoint(x: textX, y: textY), withAttributes: tagAttributes)
    }
    #endif
}
