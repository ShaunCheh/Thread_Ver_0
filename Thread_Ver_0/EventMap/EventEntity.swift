//
//  EventEntity.swift
//  Thread_Ver_0
//
//  Created by Shaun on 2025/10/7.
//

import Foundation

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
        drawIOS(record: record, in: rect, context: context, dateHeader: dateHeader)
        #elseif os(macOS)
        drawMacOS(record: record, in: rect, context: context, dateHeader: dateHeader)
        #endif
    }
    
    #if os(iOS)
    /// iOS 平台绘制实现
    private static func drawIOS(record: Record, in rect: CGRect, context: CGContext, dateHeader: String?) {
        // 1. 绘制圆角矩形背景
        let backgroundPath = UIBezierPath(roundedRect: rect, cornerRadius: 8)
        context.setFillColor(UIColor.systemGray6.cgColor)
        backgroundPath.fill()
        
        // 2. 绘制边框
        context.setStrokeColor(UIColor.systemGray4.cgColor)
        context.setLineWidth(1)
        backgroundPath.stroke()
        
        // 3. 绘制文本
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
        
        // 4. 绘制 type 标签（cue/move）— 位于 detail 下方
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
        
        let tagBgColor: UIColor = (record.type == .cue)
            ? UIColor.systemOrange.withAlphaComponent(0.9)
            : UIColor.systemGreen.withAlphaComponent(0.9)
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
        // 1. 绘制圆角矩形背景
        let backgroundPath = NSBezierPath(roundedRect: rect, xRadius: 8, yRadius: 8)
        NSColor.systemGray.withAlphaComponent(0.1).setFill()
        backgroundPath.fill()
        
        // 2. 绘制边框
        context.setStrokeColor(NSColor.systemGray.withAlphaComponent(0.3).cgColor)
        context.setLineWidth(1)
        backgroundPath.stroke()
        
        // 3. 绘制文本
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
        
        // 4. 绘制 type 标签（cue/move）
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
        
        let tagBgColor: NSColor = (record.type == .cue)
            ? NSColor.systemOrange.withAlphaComponent(0.9)
            : NSColor.systemGreen.withAlphaComponent(0.9)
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
