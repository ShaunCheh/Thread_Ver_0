//
//  EventList.swift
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

/// EventList - 自绘制的列表视图组件
/// 使用 ViewRepresentable 包装原生视图，一次性绘制所有 EventEntity
struct EventList: View {
    let records: [Record]
    
    var body: some View {
        #if os(iOS)
        EventListViewiOS(records: records)
            .onAppear {
                Debugger.log("📋 EventList显示(iOS)，记录数: \(records.count)")
                for (index, record) in records.enumerated() {
                    Debugger.log("📋 EventEntity[\(index)]: \(record.detail.prefix(30))...")
                }
            }
        #elseif os(macOS)
        EventListViewMacOS(records: records)
            .onAppear {
                Debugger.log("📋 EventList显示(macOS)，记录数: \(records.count)")
                for (index, record) in records.enumerated() {
                    Debugger.log("📋 EventEntity[\(index)]: \(record.detail.prefix(30))...")
                }
            }
        #endif
    }
}

// MARK: - iOS Implementation

#if os(iOS)

/// iOS平台：UIViewRepresentable包装器
/// 文件路径：Thread_Ver_0/EventList.swift
struct EventListViewiOS: UIViewRepresentable {
    let records: [Record]
    
    func makeUIView(context: Context) -> EventListDrawView {
        let view = EventListDrawView()
        view.records = records
        view.backgroundColor = .clear
        return view
    }
    
    func updateUIView(_ uiView: EventListDrawView, context: Context) {
        uiView.records = records
        uiView.setNeedsDisplay()  // 触发重绘
    }
}

/// iOS平台：自定义绘制视图
/// 功能：在一个 UIView 中批量绘制所有 EventEntity
class EventListDrawView: UIView {
    var records: [Record] = [] {
        didSet {
            // 更新内容大小
            updateContentSize()
        }
    }
    
    /// 更新视图的内容大小（intrinsicContentSize）
    private func updateContentSize() {
        let totalHeight = calculateTotalHeight()
        invalidateIntrinsicContentSize()
    }
    
    /// 计算所有 EventEntity 的总高度
    private func calculateTotalHeight() -> CGFloat {
        guard !records.isEmpty else { return 0 }
        let itemCount = CGFloat(records.count)
        let spacingCount = CGFloat(max(0, records.count - 1))
        return itemCount * EventEntity.itemHeight + spacingCount * EventEntity.itemSpacing + 24  // 上下各12px padding
    }
    
    override var intrinsicContentSize: CGSize {
        return CGSize(width: UIView.noIntrinsicMetric, height: calculateTotalHeight())
    }
    
    /// 绘制所有 EventEntity
    override func draw(_ rect: CGRect) {
        guard let context = UIGraphicsGetCurrentContext() else { return }
        
        var yOffset: CGFloat = 12  // 顶部 padding
        
        for (index, record) in records.enumerated() {
            let itemRect = CGRect(
                x: 12,  // 左边距
                y: yOffset,
                width: bounds.width - 24,  // 左右各12px
                height: EventEntity.itemHeight
            )
            
            // 调用 EventEntity 的静态绘制方法
            EventEntity.draw(record: record, in: itemRect, context: context)
            
            // 移动到下一个 EventEntity 的位置
            yOffset += EventEntity.itemHeight + EventEntity.itemSpacing
        }
    }
}

#endif

// MARK: - macOS Implementation

#if os(macOS)

/// macOS平台：NSViewRepresentable包装器
/// 文件路径：Thread_Ver_0/EventList.swift
struct EventListViewMacOS: NSViewRepresentable {
    let records: [Record]
    
    func makeNSView(context: Context) -> EventListDrawViewMac {
        let view = EventListDrawViewMac()
        view.records = records
        return view
    }
    
    func updateNSView(_ nsView: EventListDrawViewMac, context: Context) {
        nsView.records = records
        nsView.needsDisplay = true  // 触发重绘
    }
}

/// macOS平台：自定义绘制视图
/// 功能：在一个 NSView 中批量绘制所有 EventEntity
class EventListDrawViewMac: NSView {
    var records: [Record] = [] {
        didSet {
            updateContentSize()
        }
    }
    
    override var isFlipped: Bool { true }  // 坐标系原点在左上角
    
    /// 更新视图的内容大小
    private func updateContentSize() {
        invalidateIntrinsicContentSize()
    }
    
    /// 计算所有 EventEntity 的总高度
    private func calculateTotalHeight() -> CGFloat {
        guard !records.isEmpty else { return 0 }
        let itemCount = CGFloat(records.count)
        let spacingCount = CGFloat(max(0, records.count - 1))
        return itemCount * EventEntity.itemHeight + spacingCount * EventEntity.itemSpacing + 24
    }
    
    override var intrinsicContentSize: NSSize {
        return NSSize(width: NSView.noIntrinsicMetric, height: calculateTotalHeight())
    }
    
    /// 绘制所有 EventEntity
    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        
        guard let context = NSGraphicsContext.current?.cgContext else { return }
        
        var yOffset: CGFloat = 12  // 顶部 padding
        
        for (index, record) in records.enumerated() {
            let itemRect = CGRect(
                x: 12,  // 左边距
                y: yOffset,
                width: bounds.width - 24,  // 左右各12px
                height: EventEntity.itemHeight
            )
            
            // 调用 EventEntity 的静态绘制方法
            EventEntity.draw(record: record, in: itemRect, context: context)
            
            // 移动到下一个 EventEntity 的位置
            yOffset += EventEntity.itemHeight + EventEntity.itemSpacing
        }
    }
}

#endif

// MARK: - Preview

#Preview {
    let sampleRecords = [
        Record(type: .cue, detail: "第一条记录"),
        Record(type: .move, detail: "第二条记录：使用Core Graphics一次性绘制所有EventEntity"),
        Record(type: .cue, detail: "第三条记录：性能更优秀")
    ]
    
    return ScrollView {
        EventList(records: sampleRecords)
    }
}
