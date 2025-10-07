//
//  Item.swift
//  Thread_Ver_0
//
//  Created by Shaun on 2025/10/7.
//

import SwiftUI

#if os(iOS)
import UIKit
#elseif os(macOS)
import AppKit
#endif

/// Item - 使用Core Graphics自绘制的Record展示组件
/// 通过 UIViewRepresentable/NSViewRepresentable 实现底层绘制
/// 仅显示Record的detail字段
struct Item: View {
    let record: Record
    
    var body: some View {
        #if os(iOS)
        ItemViewiOS(record: record)
            .frame(height: 60)
            .onAppear {
                Debugger.log("📋 Item绘制(iOS): \(record.detail.prefix(30))...")
            }
        #elseif os(macOS)
        ItemViewMacOS(record: record)
            .frame(height: 60)
            .onAppear {
                Debugger.log("📋 Item绘制(macOS): \(record.detail.prefix(30))...")
            }
        #endif
    }
}

// MARK: - iOS Implementation

#if os(iOS)

/// iOS平台：UIViewRepresentable包装器
/// 文件路径：Thread_Ver_0/Item.swift
struct ItemViewiOS: UIViewRepresentable {
    let record: Record
    
    func makeUIView(context: Context) -> ItemDrawView {
        let view = ItemDrawView()
        view.record = record
        view.backgroundColor = .clear
        return view
    }
    
    func updateUIView(_ uiView: ItemDrawView, context: Context) {
        uiView.record = record
        uiView.setNeedsDisplay()  // 触发重绘
    }
}

/// iOS平台：使用Core Graphics绘制的自定义UIView
/// 文件路径：Thread_Ver_0/Item.swift
class ItemDrawView: UIView {
    var record: Record?
    
    override func draw(_ rect: CGRect) {
        guard let record = record,
              let context = UIGraphicsGetCurrentContext() else { return }
        
        // 1. 绘制圆角矩形背景
        let backgroundPath = UIBezierPath(roundedRect: bounds, cornerRadius: 8)
        context.setFillColor(UIColor.systemGray6.cgColor)
        backgroundPath.fill()
        
        // 2. 绘制边框
        context.setStrokeColor(UIColor.systemGray4.cgColor)
        context.setLineWidth(1)
        backgroundPath.stroke()
        
        // 3. 绘制文本（使用NSString的draw方法，基于Core Text）
        let textRect = bounds.insetBy(dx: 12, dy: 12)
        let paragraphStyle = NSMutableParagraphStyle()
        paragraphStyle.lineBreakMode = .byTruncatingTail
        paragraphStyle.alignment = .left
        
        let attributes: [NSAttributedString.Key: Any] = [
            .font: UIFont.systemFont(ofSize: 16, weight: .medium),
            .foregroundColor: UIColor.label,
            .paragraphStyle: paragraphStyle
        ]
        
        (record.detail as NSString).draw(in: textRect, withAttributes: attributes)
    }
}

#endif

// MARK: - macOS Implementation

#if os(macOS)

/// macOS平台：NSViewRepresentable包装器
/// 文件路径：Thread_Ver_0/Item.swift
struct ItemViewMacOS: NSViewRepresentable {
    let record: Record
    
    func makeNSView(context: Context) -> ItemDrawViewMac {
        let view = ItemDrawViewMac()
        view.record = record
        return view
    }
    
    func updateNSView(_ nsView: ItemDrawViewMac, context: Context) {
        nsView.record = record
        nsView.needsDisplay = true  // 触发重绘
    }
}

/// macOS平台：使用Core Graphics绘制的自定义NSView
/// 文件路径：Thread_Ver_0/Item.swift
class ItemDrawViewMac: NSView {
    var record: Record?
    
    override var isFlipped: Bool { true }  // 让坐标系与iOS一致（左上角为原点）
    
    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        
        guard let record = record,
              let context = NSGraphicsContext.current?.cgContext else { return }
        
        // 1. 绘制圆角矩形背景
        let backgroundPath = NSBezierPath(roundedRect: bounds, xRadius: 8, yRadius: 8)
        NSColor.systemGray.withAlphaComponent(0.1).setFill()
        backgroundPath.fill()
        
        // 2. 绘制边框
        context.setStrokeColor(NSColor.systemGray.withAlphaComponent(0.3).cgColor)
        context.setLineWidth(1)
        
        let bezierPath = NSBezierPath(roundedRect: bounds, xRadius: 8, yRadius: 8)
        bezierPath.stroke()
        
        // 3. 绘制文本（使用NSString的draw方法）
        let textRect = bounds.insetBy(dx: 12, dy: 12)
        let paragraphStyle = NSMutableParagraphStyle()
        paragraphStyle.lineBreakMode = .byTruncatingTail
        paragraphStyle.alignment = .left
        
        let attributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 16, weight: .medium),
            .foregroundColor: NSColor.labelColor,
            .paragraphStyle: paragraphStyle
        ]
        
        (record.detail as NSString).draw(in: textRect, withAttributes: attributes)
    }
}

#endif

// MARK: - Preview

#Preview {
    VStack(spacing: 8) {
        Item(record: Record(type: .cue, detail: "这是一个测试记录的详细内容"))
        Item(record: Record(type: .move, detail: "第二条记录：使用Core Graphics绘制，性能更好"))
        Item(record: Record(type: .cue, detail: "支持iOS和macOS双平台，使用原生绘制API"))
    }
    .padding()
}
