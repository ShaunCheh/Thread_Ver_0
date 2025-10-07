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
    let width: CGFloat?                   // 可选的宽度设置
    let height: CGFloat?                  // 可选的高度设置
    let showBorder: Bool                  // 是否显示边界
    
    /// 初始化 EventList
    /// - Parameters:
    ///   - records: 记录数组
    ///   - width: 可选的宽度设置（nil 则使用视图 bounds 宽度）
    ///   - height: 可选的高度设置（nil 则使用视图 bounds 高度）
    ///   - showBorder: 是否显示边界，默认为 true
    init(records: [Record], width: CGFloat? = nil, height: CGFloat? = nil, showBorder: Bool = true) {
        self.records = records
        self.width = width
        self.height = height
        self.showBorder = showBorder
    }
    
    var body: some View {
        #if os(iOS)
        EventListViewiOS(records: records, width: width, height: 400, showBorder: showBorder)
            .onAppear {
                Debugger.log("📋 EventList显示(iOS)，记录数: \(records.count)")
                Debugger.log("📋 宽度: \(width.map { "\($0)" } ?? "自动")")
                Debugger.log("📋 高度: \(height.map { "\($0)" } ?? "自动")")
                Debugger.log("📋 显示边界: \(showBorder)")
                for (index, record) in records.enumerated() {
                    Debugger.log("📋 EventEntity[\(index)]: \(record.detail.prefix(30))...")
                }
            }
        #elseif os(macOS)
        EventListViewMacOS(records: records, width: width, height: height, showBorder: showBorder)
            .onAppear {
                Debugger.log("📋 EventList显示(macOS)，记录数: \(records.count)")
                Debugger.log("📋 宽度: \(width.map { "\($0)" } ?? "自动")")
                Debugger.log("📋 高度: \(height.map { "\($0)" } ?? "自动")")
                Debugger.log("📋 显示边界: \(showBorder)")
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
    let width: CGFloat?
    let height: CGFloat?
    let showBorder: Bool
    
    func makeUIView(context: Context) -> EventListDrawView {
        // 输出屏幕尺寸信息
        let screen = UIScreen.main
        Debugger.log("📱 iOS 屏幕尺寸信息:")
        Debugger.log("📱 屏幕 bounds: width=\(screen.bounds.width), height=\(screen.bounds.height)")
        Debugger.log("📱 屏幕 nativeBounds: width=\(screen.nativeBounds.width), height=\(screen.nativeBounds.height)")
        Debugger.log("📱 屏幕 scale: \(screen.scale)")
        
        let view = EventListDrawView()
        view.records = records
        view.customWidth = width
        view.customHeight = height
        view.showBorder = showBorder
        view.backgroundColor = .clear
        return view
    }
    
    func updateUIView(_ uiView: EventListDrawView, context: Context) {
        uiView.records = records
        uiView.customWidth = width
        uiView.customHeight = height
        uiView.showBorder = showBorder
        uiView.setNeedsDisplay()  // 触发重绘
    }
}

/// iOS平台：自定义绘制视图
/// 功能：在一个 UIView 中批量绘制所有 EventEntity，支持手动滚动
class EventListDrawView: UIView {
    var records: [Record] = [] {
        didSet {
            // 更新内容大小
            updateContentSize()
        }
    }
    
    var customWidth: CGFloat? = nil {
        didSet {
            setNeedsDisplay()
        }
    }
    
    var customHeight: CGFloat? = nil {
        didSet {
            setNeedsDisplay()
        }
    }
    
    var showBorder: Bool = false {
        didSet {
            setNeedsDisplay()
        }
    }
    
    // 滚动偏移量（向上滚动时增加）
    var contentOffset: CGFloat = 0 {
        didSet {
            // 限制滚动范围：不能滚动到负值，也不能超出内容
            let maxOffset = max(0, calculateTotalHeight() - (customHeight ?? bounds.height))
            contentOffset = max(0, min(contentOffset, maxOffset))
            
            // 触发重绘
            setNeedsDisplay()
            
            Debugger.log("📱 滚动偏移: \(contentOffset), 最大偏移: \(maxOffset)")
        }
    }
    
    private var panGestureRecognizer: UIPanGestureRecognizer!
    
    override init(frame: CGRect) {
        super.init(frame: frame)
        setupGestures()
    }
    
    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setupGestures()
    }
    
    private func setupGestures() {
        // 添加拖动手势识别
        panGestureRecognizer = UIPanGestureRecognizer(target: self, action: #selector(handlePan(_:)))
        addGestureRecognizer(panGestureRecognizer)
        Debugger.log("📱 手势识别器已添加")
    }
    
    @objc private func handlePan(_ gesture: UIPanGestureRecognizer) {
        let translation = gesture.translation(in: self)
        
        // 更新 contentOffset（注意：向上滑动时 translation.y 为负，contentOffset 应增加）
        contentOffset -= translation.y
        
        // 重置 translation，确保下次获取的是增量
        gesture.setTranslation(.zero, in: self)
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
        // 优先使用自定义尺寸，否则使用计算值
        let width = customWidth ?? UIView.noIntrinsicMetric
        let height = customHeight ?? calculateTotalHeight()
        
        Debugger.log("📱 iOS intrinsicContentSize: width=\(width == UIView.noIntrinsicMetric ? "自动" : "\(width)"), height=\(height)")
        
        return CGSize(width: width, height: height)
    }
    
    /// 绘制所有 EventEntity（带虚拟化渲染优化）
    override func draw(_ rect: CGRect) {
        guard let context = UIGraphicsGetCurrentContext() else { return }
        
        // 输出屏幕可用区域调试信息
        Debugger.log("📱 iOS EventList 绘制区域信息:")
        Debugger.log("📱 视图 bounds: width=\(bounds.width), height=\(bounds.height)")
        Debugger.log("📱 自定义尺寸: width=\(customWidth.map { "\($0)" } ?? "nil"), height=\(customHeight.map { "\($0)" } ?? "nil")")
        
        // 确定绘制区域：根据 customWidth 和 customHeight 构造，或使用 bounds
        let drawingWidth = customWidth ?? bounds.width
        let drawingHeight = customHeight ?? bounds.height
        let drawingBounds = CGRect(x: 0, y: 0, width: drawingWidth, height: drawingHeight)
        
        Debugger.log("📱 实际绘制区域: width=\(drawingBounds.width), height=\(drawingBounds.height)")
        
        // 保存上下文状态并添加裁剪区域（防止超出边界绘制）
        context.saveGState()
        context.clip(to: drawingBounds)
        
        var yOffset: CGFloat = 12 - contentOffset  // 顶部 padding - 滚动偏移
        
        // 虚拟化渲染统计
        var visibleCount = 0
        var skippedCount = 0
        
        for (index, record) in records.enumerated() {
            let itemRect = CGRect(
                x: drawingBounds.minX + 12,  // 左边距
                y: drawingBounds.minY + yOffset,
                width: drawingBounds.width - 24,  // 左右各12px
                height: EventEntity.itemHeight
            )
            
            // 虚拟化渲染：只绘制在可见区域内的 EventEntity
            if itemRect.maxY >= drawingBounds.minY && itemRect.minY <= drawingBounds.maxY {
                // 在可见区域内，执行绘制
                EventEntity.draw(record: record, in: itemRect, context: context)
                visibleCount += 1
            } else {
                // 不在可见区域内，跳过绘制
                skippedCount += 1
            }
            
            // 移动到下一个 EventEntity 的位置
            yOffset += EventEntity.itemHeight + EventEntity.itemSpacing
            
            // 提前退出优化：如果当前 item 已完全超出底部，后续 item 都不可见
            if itemRect.minY > drawingBounds.maxY {
                let remainingCount = records.count - index - 1
                skippedCount += remainingCount
                Debugger.log("📱 EventEntity[\(index)] 已超出可见区域底部，跳过剩余 \(remainingCount) 个")
                break
            }
        }
        
        // 最后绘制边框（确保边框在所有 EventEntity 之上，不被遮挡）
        if showBorder {
            let borderPath = UIBezierPath(rect: drawingBounds)
            context.setStrokeColor(UIColor.systemBlue.cgColor)
            context.setLineWidth(2)
            borderPath.stroke()
        }
        
        // 恢复上下文状态
        context.restoreGState()
        
        // 输出虚拟化渲染统计
        Debugger.log("📱 虚拟化渲染统计:")
        Debugger.log("📱   - 总 EventEntity 数: \(records.count)")
        Debugger.log("📱   - 实际绘制数: \(visibleCount)")
        Debugger.log("📱   - 跳过绘制数: \(skippedCount)")
        if records.count > 0 {
            let efficiency = Double(visibleCount) / Double(records.count) * 100
            Debugger.log("📱   - 渲染效率: \(String(format: "%.1f%%", efficiency)) (仅绘制可见部分)")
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
    let width: CGFloat?
    let height: CGFloat?
    let showBorder: Bool
    
    func makeNSView(context: Context) -> EventListDrawViewMac {
        // 输出屏幕尺寸信息
        if let screen = NSScreen.main {
            Debugger.log("💻 macOS 屏幕尺寸信息:")
            Debugger.log("💻 屏幕 frame: width=\(screen.frame.width), height=\(screen.frame.height)")
            Debugger.log("💻 屏幕 visibleFrame: width=\(screen.visibleFrame.width), height=\(screen.visibleFrame.height)")
            Debugger.log("💻 屏幕 backingScaleFactor: \(screen.backingScaleFactor)")
        }
        
        let view = EventListDrawViewMac()
        view.records = records
        view.customWidth = width
        view.customHeight = height
        view.showBorder = showBorder
        return view
    }
    
    func updateNSView(_ nsView: EventListDrawViewMac, context: Context) {
        nsView.records = records
        nsView.customWidth = width
        nsView.customHeight = height
        nsView.showBorder = showBorder
        nsView.needsDisplay = true  // 触发重绘
    }
}

/// macOS平台：自定义绘制视图
/// 功能：在一个 NSView 中批量绘制所有 EventEntity，支持手动滚动
class EventListDrawViewMac: NSView {
    var records: [Record] = [] {
        didSet {
            updateContentSize()
        }
    }
    
    var customWidth: CGFloat? = nil {
        didSet {
            needsDisplay = true
        }
    }
    
    var customHeight: CGFloat? = nil {
        didSet {
            needsDisplay = true
        }
    }
    
    var showBorder: Bool = false {
        didSet {
            needsDisplay = true
        }
    }
    
    // 滚动偏移量（向上滚动时增加）
    var contentOffset: CGFloat = 0 {
        didSet {
            // 限制滚动范围：不能滚动到负值，也不能超出内容
            let maxOffset = max(0, calculateTotalHeight() - (customHeight ?? bounds.height))
            contentOffset = max(0, min(contentOffset, maxOffset))
            
            // 触发重绘
            needsDisplay = true
            
            Debugger.log("💻 滚动偏移: \(contentOffset), 最大偏移: \(maxOffset)")
        }
    }
    
    override var isFlipped: Bool { true }  // 坐标系原点在左上角
    
    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        setupTracking()
    }
    
    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setupTracking()
    }
    
    private func setupTracking() {
        // 启用鼠标事件追踪
        Debugger.log("💻 鼠标事件追踪已启用")
    }
    
    // 处理滚轮事件
    override func scrollWheel(with event: NSEvent) {
        // 更新 contentOffset（注意：向上滚动时 deltaY 为正，contentOffset 应增加）
        contentOffset += event.deltaY
    }
    
    // 处理鼠标拖动（可选，如果想支持拖动滚动）
    override func mouseDragged(with event: NSEvent) {
        // 更新 contentOffset（注意：向上拖动时 deltaY 为负，contentOffset 应增加）
        contentOffset -= event.deltaY
    }
    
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
        // 优先使用自定义尺寸，否则使用计算值
        let width = customWidth ?? NSView.noIntrinsicMetric
        let height = customHeight ?? calculateTotalHeight()
        
        Debugger.log("💻 macOS intrinsicContentSize: width=\(width == NSView.noIntrinsicMetric ? "自动" : "\(width)"), height=\(height)")
        
        return NSSize(width: width, height: height)
    }
    
    /// 绘制所有 EventEntity（带虚拟化渲染优化）
    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        
        guard let context = NSGraphicsContext.current?.cgContext else { return }
        
        // 输出屏幕可用区域调试信息
        Debugger.log("💻 macOS EventList 绘制区域信息:")
        Debugger.log("💻 视图 bounds: width=\(bounds.width), height=\(bounds.height)")
        Debugger.log("💻 自定义尺寸: width=\(customWidth.map { "\($0)" } ?? "nil"), height=\(customHeight.map { "\($0)" } ?? "nil")")
        
        // 确定绘制区域：根据 customWidth 和 customHeight 构造，或使用 bounds
        let drawingWidth = customWidth ?? bounds.width
        let drawingHeight = customHeight ?? bounds.height
        let drawingBounds = CGRect(x: 0, y: 0, width: drawingWidth, height: drawingHeight)
        
        Debugger.log("💻 实际绘制区域: width=\(drawingBounds.width), height=\(drawingBounds.height)")
        
        // 保存上下文状态并添加裁剪区域（防止超出边界绘制）
        context.saveGState()
        context.clip(to: drawingBounds)
        
        var yOffset: CGFloat = 12 - contentOffset  // 顶部 padding - 滚动偏移
        
        // 虚拟化渲染统计
        var visibleCount = 0
        var skippedCount = 0
        
        for (index, record) in records.enumerated() {
            let itemRect = CGRect(
                x: drawingBounds.minX + 12,  // 左边距
                y: drawingBounds.minY + yOffset,
                width: drawingBounds.width - 24,  // 左右各12px
                height: EventEntity.itemHeight
            )
            
            // 虚拟化渲染：只绘制在可见区域内的 EventEntity
            if itemRect.maxY >= drawingBounds.minY && itemRect.minY <= drawingBounds.maxY {
                // 在可见区域内，执行绘制
                EventEntity.draw(record: record, in: itemRect, context: context)
                visibleCount += 1
            } else {
                // 不在可见区域内，跳过绘制
                skippedCount += 1
            }
            
            // 移动到下一个 EventEntity 的位置
            yOffset += EventEntity.itemHeight + EventEntity.itemSpacing
            
            // 提前退出优化：如果当前 item 已完全超出底部，后续 item 都不可见
            if itemRect.minY > drawingBounds.maxY {
                let remainingCount = records.count - index - 1
                skippedCount += remainingCount
                Debugger.log("💻 EventEntity[\(index)] 已超出可见区域底部，跳过剩余 \(remainingCount) 个")
                break
            }
        }
        
        // 最后绘制边框（确保边框在所有 EventEntity 之上，不被遮挡）
        if showBorder {
            let borderPath = NSBezierPath(rect: drawingBounds)
            NSColor.systemBlue.setStroke()
            borderPath.lineWidth = 2
            borderPath.stroke()
        }
        
        // 恢复上下文状态
        context.restoreGState()
        
        // 输出虚拟化渲染统计
        Debugger.log("💻 虚拟化渲染统计:")
        Debugger.log("💻   - 总 EventEntity 数: \(records.count)")
        Debugger.log("💻   - 实际绘制数: \(visibleCount)")
        Debugger.log("💻   - 跳过绘制数: \(skippedCount)")
        if records.count > 0 {
            let efficiency = Double(visibleCount) / Double(records.count) * 100
            Debugger.log("💻   - 渲染效率: \(String(format: "%.1f%%", efficiency)) (仅绘制可见部分)")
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
