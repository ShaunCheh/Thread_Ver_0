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

// MARK: - Image Preview Item
/// 图片预览 sheet 的状态载体（供 EventList 与其平台桥接层共用）
/// - Note: 此类型需要在同文件内被 `EventListViewiOS` / `EventListViewMac` 的 `@Binding` 引用，
///         因此不能是 `fileprivate`（否则会触发“属性必须降级为 fileprivate”编译错误）。
struct ImagePreviewItem: Identifiable {
    let id: String              // 当前图片ID（Identifiable）
    let imageIds: [String]      // 全部图片ID
    let index: Int              // 当前索引
}

/// EventListCamera - 画布相机状态（单一真源）
/// - scale: 缩放比例（1.0=100%）
/// - offset: 世界坐标系中视口的原点偏移（x/y）
struct EventListCamera: Equatable {
    var scale: CGFloat
    var offset: CGPoint
    
    static let `default` = EventListCamera(scale: 1.0, offset: .zero)
}

fileprivate let eventListDecorVisibilityEpsilon: CGFloat = 0.001

/// 泳道 pseudo UUID：用于“无 Thread / refs 全部失效”的独立泳道
/// - Note: 仅用于绘制/分组，不会写入数据文件
fileprivate let eventListUnthreadedLaneUUID: String = "__lane_unthreaded__"
fileprivate let eventListUnthreadedLaneTitle: String = "无Thread"

/// 解锁过渡（FeatureScale 补齐 tween）期间是否禁用“列表内容区”交互
/// - 含：pinch/magnify、双指平移、滚动、圆圈拖拽/点击等
/// - 不含：HUD（顶部栏）交互仍可用
fileprivate let eventListDisableListGesturesDuringUnlockTween: Bool = true

/// 圆圈装饰可见度：1=完全显示，0=完全隐藏（用于“缩放<100% 时圆圈消失”）
/// - 当 zoomScale < 1.0：开始淡出并以圆心缩小
/// - fadeEnd: 缩小到该比例后认为完全消失（越接近 0，越“更晚才完全消失”）
fileprivate func eventListDecorVisibility(zoomScale: CGFloat, fadeEnd: CGFloat = 0.95) -> CGFloat {
    let fadeStart: CGFloat = 1.0
    let s = max(0.0001, zoomScale)
    if s >= fadeStart { return 1.0 }
    if s <= fadeEnd { return 0.0 }
    let t = (s - fadeEnd) / (fadeStart - fadeEnd) // 0..1
    let x = max(0.0, min(1.0, t))
    // smoothstep: 平滑淡出曲线（避免突兀）
    return x * x * (3 - 2 * x)
}

/// EventList - 自绘制的列表视图组件
/// 使用 ViewRepresentable 包装原生视图，一次性绘制所有 EventEntity
struct EventList: View {
    let records: [Record]
    /// Thread 树（用于按层级缩进；若为空则所有记录视为 level=0）
    let threads: [Thread]
    let width: CGFloat?                   // 可选的宽度设置
    let height: CGFloat?                  // 可选的高度设置
    let showBorder: Bool                  // 是否显示边界
    let scrollMultiplier: CGFloat         // 滚动倍数（输入到列表移动的比例）
    @Binding var camera: EventListCamera  // 画布相机（可外部持久化）
    
    /// 顶部筛选（Thread/Type），由外部（RecordList）持有单一真源
    @Binding var selectedThreadUUID: String?
    @Binding var selectedRecordType: Record.RecordType?

    /// Thread 高亮（不影响筛选，仅影响渲染置灰），由外部持有单一真源（@AppStorage 持久化）
    @Binding var highlightThreadUUID: String?
    
    /// 刷新按钮状态与回调（由外部单一真源控制）
    let isLoading: Bool
    let onRefreshRequested: (() -> Void)?
    
    /// 图片预览状态
    @State private var previewImageItem: ImagePreviewItem? = nil
    /// 记录编辑状态
    @State private var editingRecord: Record? = nil
    
    /// 初始化 EventList
    /// - Parameters:
    ///   - records: 记录数组
    ///   - width: 可选的宽度设置（nil 则使用视图 bounds 宽度）
    ///   - height: 可选的高度设置（nil 则使用视图 bounds 高度）
    ///   - showBorder: 是否显示边界，默认为 true
    ///   - scrollMultiplier: 滚动倍数，默认为 1.0（1单位输入 = 1单位滚动）
    ///   - camera: 相机状态（默认 scale=1, offset=0）；可用 @AppStorage 持久化
    init(
        records: [Record],
        threads: [Thread] = [],
        width: CGFloat? = nil,
        height: CGFloat? = nil,
        showBorder: Bool = true,
        scrollMultiplier: CGFloat = 1.0,
        camera: Binding<EventListCamera> = .constant(.default),
        selectedThreadUUID: Binding<String?> = .constant(nil),
        selectedRecordType: Binding<Record.RecordType?> = .constant(nil),
        highlightThreadUUID: Binding<String?> = .constant(nil),
        isLoading: Bool = false,
        onRefreshRequested: (() -> Void)? = nil
    ) {
        self.records = records
        self.threads = threads
        self.width = width
        self.height = height
        self.showBorder = showBorder
        self.scrollMultiplier = scrollMultiplier
        self._camera = camera
        self._selectedThreadUUID = selectedThreadUUID
        self._selectedRecordType = selectedRecordType
        self._highlightThreadUUID = highlightThreadUUID
        self.isLoading = isLoading
        self.onRefreshRequested = onRefreshRequested
    }
    
    var body: some View {
        #if os(iOS)
        EventListViewiOS(
            records: records,
            threads: threads,
            width: width,
            height: height,
            showBorder: showBorder,
            scrollMultiplier: scrollMultiplier,
            camera: $camera,
            selectedThreadUUID: $selectedThreadUUID,
            selectedRecordType: $selectedRecordType,
            highlightThreadUUID: $highlightThreadUUID,
            isLoading: isLoading,
            onRefreshRequested: onRefreshRequested,
            previewImageItem: $previewImageItem,
            editingRecord: $editingRecord
        )
        .sheet(item: $previewImageItem) { item in
            ImagePreviewSheet(
                imageIds: item.imageIds,
                initialIndex: item.index,
                onDelete: {
                    // 图片删除逻辑可以在这里处理
                    previewImageItem = nil
                }
            )
        }
        .onAppear {
            Debugger.log("📋 EventList显示(iOS)，记录数: \(records.count)")
            Debugger.log("📋 宽度: \(width.map { "\($0)" } ?? "自动")")
            Debugger.log("📋 高度: \(height.map { "\($0)" } ?? "自动")")
            Debugger.log("📋 显示边界: \(showBorder)")
            Debugger.log("📋 滚动倍数: \(scrollMultiplier)x")
            for (index, record) in records.enumerated() {
                Debugger.log("📋 EventEntity[\(index)]: \(record.detail.prefix(30))...")
            }
        }
        .sheet(item: $editingRecord) { record in
            RecordEditSheet(record: record) {
                Debugger.log("🧵 编辑完成，记录 uuid=\(record.uuid)")
                DispatchQueue.main.async {
                    self.onRefreshRequested?()
                }
            }
        }
        #elseif os(macOS)
        EventListViewMacOS(
            records: records,
            threads: threads,
            width: width,
            height: height ?? 500,
            showBorder: showBorder,
            scrollMultiplier: scrollMultiplier,
            camera: $camera,
            selectedThreadUUID: $selectedThreadUUID,
            selectedRecordType: $selectedRecordType,
            highlightThreadUUID: $highlightThreadUUID,
            isLoading: isLoading,
            onRefreshRequested: onRefreshRequested
        )
            .onAppear {
                Debugger.log("📋 EventList显示(macOS)，记录数: \(records.count)")
                Debugger.log("📋 宽度: \(width.map { "\($0)" } ?? "自动")")
                Debugger.log("📋 高度: \(height.map { "\($0)" } ?? "自动")")
                Debugger.log("📋 显示边界: \(showBorder)")
                Debugger.log("📋 滚动倍数: \(scrollMultiplier)x")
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
    let threads: [Thread]
    let width: CGFloat?
    let height: CGFloat?
    let showBorder: Bool
    let scrollMultiplier: CGFloat
    @Binding var camera: EventListCamera
    @Binding var selectedThreadUUID: String?
    @Binding var selectedRecordType: Record.RecordType?
    @Binding var highlightThreadUUID: String?
    let isLoading: Bool
    let onRefreshRequested: (() -> Void)?
    @Binding var previewImageItem: ImagePreviewItem?
    @Binding var editingRecord: Record?

    final class Coordinator {
        var camera: Binding<EventListCamera>
        var isApplyingFromSwiftUI: Bool = false
        
        var selectedThreadUUID: Binding<String?>
        var selectedRecordType: Binding<Record.RecordType?>
        var isApplyingFilterFromSwiftUI: Bool = false

        var highlightThreadUUID: Binding<String?>
        var isApplyingHighlightFromSwiftUI: Bool = false

        init(
            camera: Binding<EventListCamera>,
            selectedThreadUUID: Binding<String?>,
            selectedRecordType: Binding<Record.RecordType?>,
            highlightThreadUUID: Binding<String?>
        ) {
            self.camera = camera
            self.selectedThreadUUID = selectedThreadUUID
            self.selectedRecordType = selectedRecordType
            self.highlightThreadUUID = highlightThreadUUID
        }
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(
            camera: $camera,
            selectedThreadUUID: $selectedThreadUUID,
            selectedRecordType: $selectedRecordType,
            highlightThreadUUID: $highlightThreadUUID
        )
    }
    
    func makeUIView(context: Context) -> EventListDetailSplitContainerView {
        let container = EventListDetailSplitContainerView()
        let view = container.listView
        view.records = records
        view.threads = threads
        view.showBorder = showBorder
        view.scrollMultiplier = scrollMultiplier
        view.isLoading = isLoading
        view.onRefreshRequested = onRefreshRequested
        view.backgroundColor = .clear

        // 点击行矩形：展开 DetailView（分割线动画上移至中线）
        view.onRecordRectTap = { [weak container] _, _ in
            container?.showDetail(animated: true)
        }
        
        // 设置图片圆圈点击回调
        view.onImageCircleTap = { imageIds, clickedIndex in
            Debugger.log("🔵 EventList: onImageCircleTap fired with \(imageIds.count) images, index: \(clickedIndex)")
            DispatchQueue.main.async {
                self.previewImageItem = ImagePreviewItem(id: imageIds[clickedIndex], imageIds: imageIds, index: clickedIndex)
                Debugger.log("🔵 EventList: previewImageItem set with \(imageIds.count) images")
            }
        }
        view.onEditCircleTap = { record in
            Debugger.log("🟠 EventList: onEditCircleTap fired for uuid=\(record.uuid)")
            DispatchQueue.main.async {
                self.editingRecord = record
            }
        }

        view.onCameraChanged = { newCamera in
            // 回写到 SwiftUI（避免 updateUIView 设置时形成回环）
            guard !context.coordinator.isApplyingFromSwiftUI else { return }
            DispatchQueue.main.async {
                context.coordinator.camera.wrappedValue = newCamera
            }
        }
        
        view.onFilterChanged = { newThreadUUID, newType in
            guard !context.coordinator.isApplyingFilterFromSwiftUI else { return }
            DispatchQueue.main.async {
                context.coordinator.selectedThreadUUID.wrappedValue = newThreadUUID
                context.coordinator.selectedRecordType.wrappedValue = newType
            }
        }

        view.highlightThreadUUID = highlightThreadUUID
        view.onHighlightChanged = { newUUID in
            guard !context.coordinator.isApplyingHighlightFromSwiftUI else { return }
            DispatchQueue.main.async {
                context.coordinator.highlightThreadUUID.wrappedValue = newUUID
            }
        }
        
        return container
    }
    
    func updateUIView(_ uiView: EventListDetailSplitContainerView, context: Context) {
        let listView = uiView.listView
        listView.records = records
        listView.threads = threads
        listView.showBorder = showBorder
        listView.scrollMultiplier = scrollMultiplier
        listView.isLoading = isLoading
        listView.onRefreshRequested = onRefreshRequested

        // 点击行矩形：展开 DetailView（分割线动画上移至中线）
        listView.onRecordRectTap = { [weak uiView] _, _ in
            uiView?.showDetail(animated: true)
        }
        
        // 更新图片圆圈点击回调
        listView.onImageCircleTap = { imageIds, clickedIndex in
            Debugger.log("🔵 EventList: onImageCircleTap fired with \(imageIds.count) images, index: \(clickedIndex)")
            DispatchQueue.main.async {
                self.previewImageItem = ImagePreviewItem(id: imageIds[clickedIndex], imageIds: imageIds, index: clickedIndex)
                Debugger.log("🔵 EventList: previewImageItem set with \(imageIds.count) images")
            }
        }
        listView.onEditCircleTap = { record in
            Debugger.log("🟠 EventList: onEditCircleTap fired for uuid=\(record.uuid)")
            DispatchQueue.main.async {
                self.editingRecord = record
            }
        }

        // SwiftUI -> 原生视图：外部复位/持久化恢复时应用 Camera
        // 交互中不下发（避免与 pinch/平移 抢写导致“缩放突然停住/抖动”）
        if !listView.isPinching && !listView.isPanning && listView.camera != camera {
            context.coordinator.isApplyingFromSwiftUI = true
            listView.setCameraFromExternal(camera, animated: false)
            context.coordinator.isApplyingFromSwiftUI = false
        }
        
        // SwiftUI -> 原生视图：同步筛选条件（下拉框单一真源在 RecordList）
        if !listView.isHudDropdownOpen && (listView.selectedThreadUUID != selectedThreadUUID || listView.selectedRecordType != selectedRecordType) {
            context.coordinator.isApplyingFilterFromSwiftUI = true
            listView.selectedThreadUUID = selectedThreadUUID
            listView.selectedRecordType = selectedRecordType
            context.coordinator.isApplyingFilterFromSwiftUI = false
        }

        // SwiftUI -> 原生视图：同步高亮条件（同样在 RecordList 持久化）
        if !listView.isHudDropdownOpen && listView.highlightThreadUUID != highlightThreadUUID {
            context.coordinator.isApplyingHighlightFromSwiftUI = true
            listView.highlightThreadUUID = highlightThreadUUID
            context.coordinator.isApplyingHighlightFromSwiftUI = false
        }
        
        listView.setNeedsDisplay()  // 触发重绘
    }
}

// MARK: - Touch Responder Protocol

/// Touch 响应者协议
/// 定义了处理触摸事件的统一接口
protocol TouchResponder: AnyObject {
    /// 处理触摸移动
    func handleMove(touch: UITouch, in view: UIView)
    
    /// 处理触摸结束
    func handleEnd(touch: UITouch)
    
    /// 处理触摸取消
    func handleCancel(touch: UITouch)
}

// 提供默认实现
extension TouchResponder {
    func handleCancel(touch: UITouch) {
        // 默认与 handleEnd 行为相同
        handleEnd(touch: touch)
    }
}

// MARK: - Circle Responder

/// 圆圈响应者
/// 负责处理触摸在圆圈上的交互
class CircleResponder: TouchResponder {
    /// 锁定的圆圈索引（records 数组的索引）
    let circleIndex: Int
    
    /// 锁定的记录引用（用于日志输出）
    let record: Record
    
    /// 初始触摸位置
    let initialLocation: CGPoint
    
    init(circleIndex: Int, record: Record, initialLocation: CGPoint) {
        self.circleIndex = circleIndex
        self.record = record
        self.initialLocation = initialLocation
    }
    
    func handleMove(touch: UITouch, in view: UIView) {
        let currentLocation = touch.location(in: view)
        // 压缩单行输出（不显示记录类型与内容）
        let dx = currentLocation.x - initialLocation.x
        let dy = currentLocation.y - initialLocation.y
        Debugger.log(
            "🎯 圆圈移动 | 索引=#\(circleIndex) | 起点=(\(String(format: "%.1f", initialLocation.x)), \(String(format: "%.1f", initialLocation.y))) | 当前位置=(\(String(format: "%.1f", currentLocation.x)), \(String(format: "%.1f", currentLocation.y))) | Δ=(\(String(format: "%+.1f", dx)), \(String(format: "%+.1f", dy)))"
        )
    }
    
    func handleEnd(touch: UITouch) {
        Debugger.log("🎯 [触摸结束-圆圈] 索引: #\(circleIndex)，解除锁定")
    }
}

// MARK: - Scroll Responder

/// 滚动响应者
/// 负责处理触摸在空白区域的滚动交互
class ScrollResponder: TouchResponder {
    /// 上一次触摸的Y坐标
    var lastY: CGFloat
    
    /// 上一次采样时间戳（用于速度计算）
    private var lastTimestamp: TimeInterval? = nil
    
    /// 最近一小段时间内的 offset 速度采样（pt/s），用于抬手时估算初速度
    private var velocitySamples: [(t: TimeInterval, v: CGFloat)] = []
    
    /// 弱引用到滚动视图（避免循环引用）
    weak var scrollView: EventListDrawView?
    
    init(lastY: CGFloat, scrollView: EventListDrawView) {
        self.lastY = lastY
        self.scrollView = scrollView
    }
    
    func handleMove(touch: UITouch, in view: UIView) {
        guard let scrollView = scrollView else { return }

        // 缩放/双指平移手势进行中：禁止滚动，但同步位置信息避免抬手后跳变
        if scrollView.isPinching || scrollView.isPanning {
            synchronizePosition(with: touch, in: view)
            return
        }

        let timestamp = touch.timestamp
        let currentY = touch.location(in: view).y
        let deltaY = currentY - lastY

        // 如果变化量为0，不处理
        if deltaY == 0 { return }

        // 更新 contentOffset
        let oldOffset = scrollView.contentOffset
        // “屏幕像素滚动”语义：屏幕输入 deltaY(px) -> 世界位移 deltaWorld = deltaY / scale
        scrollView.contentOffset -= (deltaY * scrollView.scrollMultiplier) / scrollView.zoomScale
        let newOffset = scrollView.contentOffset

        // 更新锚定状态：决定顶部/底部固定
        scrollView.updateAnchorPinning(oldOffset: oldOffset, newOffset: newOffset)
        
        // 采样 offset 速度（pt/s），用于惯性滚动
        if let lastT = lastTimestamp {
            // 防止极小 dt 导致速度异常
            let dt = max(1.0 / 240.0, timestamp - lastT)
            let v = (newOffset - oldOffset) / dt
            velocitySamples.append((t: timestamp, v: v))
            // 只保留最近约 0.12s 的采样
            let cutoff = timestamp - 0.12
            velocitySamples.removeAll { $0.t < cutoff }
        }
        lastTimestamp = timestamp

        // 压缩单行日志输出
        let inputDirection = deltaY > 0 ? "向下↓" : "向上↑"
        if newOffset != oldOffset {
            let offsetChange = newOffset - oldOffset
            let arrow = offsetChange > 0 ? "↑" : "↓"
            let visible = scrollView.calculateVisibleIndices()
            let visibleSummary: String = {
                if let first = visible.first, let last = visible.last {
                    return "#\(first)~#\(last) (\(visible.indices.count))"
                } else { return "无" }
            }()
            Debugger.log("📱 滚动 | \(inputDirection) Δy=\(String(format: "%.2f", deltaY)) | offset \(String(format: "%.1f", oldOffset))→\(String(format: "%.1f", newOffset)) (\(String(format: "%+.2f", offsetChange)) \(arrow)) | 可见: \(visibleSummary)")
        } else {
            let boundary = oldOffset == 0 ? "顶部" : "底部"
            Debugger.log("📱 滚动 | \(inputDirection) Δy=\(String(format: "%.2f", deltaY)) | 到达\(boundary) offset=\(String(format: "%.1f", oldOffset))")
        }

        lastY = currentY
    }

    func handleEnd(touch: UITouch) {
        // 缩放/双指平移手势期间不启动惯性
        if scrollView?.isPinching == true || scrollView?.isPanning == true { return }
        // 根据最近采样估算抬手瞬间速度，交由视图在合适时机启动惯性
        let v0 = estimateReleaseVelocity()
        scrollView?.pendingInertiaVelocity = v0
        Debugger.log("📱 [触摸结束-滚动] 触摸点已移除 v0=\(String(format: "%.1f", v0))pt/s")
    }

    /// 仅同步位置信息，避免被抑制滚动时跳变
    func synchronizePosition(with touch: UITouch, in view: UIView) {
        lastY = touch.location(in: view).y
        lastTimestamp = touch.timestamp
    }
    
    /// 估算抬手时的 offset 初速度（pt/s）：取最近窗口的加权平均（越近权重越高）
    private func estimateReleaseVelocity() -> CGFloat {
        guard !velocitySamples.isEmpty else { return 0 }
        // 取最后最多 8 个点做加权平均，避免噪声
        let samples = velocitySamples.suffix(8)
        var sum: CGFloat = 0
        var wsum: CGFloat = 0
        var w: CGFloat = 1
        for s in samples.reversed() {
            sum += s.v * w
            wsum += w
            w *= 0.8
        }
        let v = (wsum > 0) ? (sum / wsum) : 0
        // 限制极端速度，防止异常 dt 带来的爆速
        let maxV: CGFloat = 8000
        return max(-maxV, min(maxV, v))
    }
}

// MARK: - Row Tap / Scroll Responder (iOS)

/// RowTapOrScrollResponder
/// - Purpose: 在“行矩形区域”起手时同时支持：\n
///   1) 小位移=点击行（用于展开 DetailView）\n
///   2) 超阈值拖动=滚动（复用 ScrollResponder 的惯性与日志语义）\n
/// - Note: 继承 ScrollResponder，使 touchesMoved 的“单一 ScrollResponder”门控逻辑保持不变。
final class RowTapOrScrollResponder: ScrollResponder {
    private let beginPoint: CGPoint
    private let beginIndex: Int?
    private var hasBecomeScroll: Bool = false

    /// tap 与 scroll 的分界阈值（pt）
    private let moveThreshold: CGFloat = 6

    init(beginPoint: CGPoint, scrollView: EventListDrawView) {
        self.beginPoint = beginPoint
        self.beginIndex = scrollView.indexAt(point: beginPoint)
        super.init(lastY: beginPoint.y, scrollView: scrollView)
    }

    override func handleMove(touch: UITouch, in view: UIView) {
        let p = touch.location(in: view)

        if !hasBecomeScroll {
            let dx = p.x - beginPoint.x
            let dy = p.y - beginPoint.y
            // 以垂直为主的位移超过阈值 -> 视为滚动
            if abs(dy) > moveThreshold, abs(dy) > abs(dx) {
                hasBecomeScroll = true
            } else {
                // 未进入滚动：保持为“点击候选”，不更新 lastY，避免滚动初次位移被吞
                return
            }
        }

        super.handleMove(touch: touch, in: view)
    }

    override func handleEnd(touch: UITouch) {
        guard let sv = scrollView else { return }

        if hasBecomeScroll {
            super.handleEnd(touch: touch)
            return
        }

        let endPoint = touch.location(in: sv)
        let dx = endPoint.x - beginPoint.x
        let dy = endPoint.y - beginPoint.y
        if abs(dx) > moveThreshold || abs(dy) > moveThreshold { return }

        guard let idx = sv.indexAt(point: endPoint) ?? beginIndex else { return }
        guard idx >= 0, idx < sv.records.count else { return }
        sv.onRecordRectTap?(idx, sv.records[idx])
    }
}

// MARK: - EventListDrawView

/// iOS平台：自定义绘制视图
/// 功能：在一个 UIView 中批量绘制所有 EventEntity，支持手动滚动（多点触摸）
class EventListDrawView: UIView, UIGestureRecognizerDelegate {
    // MARK: - Zoom / World coordinates (iOS)
    /// 当前缩放比例（1.0=100%）
    fileprivate private(set) var zoomScale: CGFloat = 1.0
    /// 缩放语义锁定：锁定时 pinch 仍会改变 zoomScale（画面缩放），但“语义缩放”冻结在锁定瞬间
    fileprivate private(set) var isZoomLocked: Bool = false
    /// 锁定时冻结的“语义缩放比例”（FeatureScale）
    private var lockedFeatureZoomScale: CGFloat = 1.0
    /// 解锁过渡：临时覆盖的 FeatureScale（用于从 lockedFeatureZoomScale 平滑补齐到 zoomScale）
    private var featureZoomScaleOverride: CGFloat? = nil
    /// 语义缩放口径（FeatureScale）：优先使用 override；否则锁定时使用冻结值；未锁定时与 zoomScale 同步
    private var featureZoomScale: CGFloat { featureZoomScaleOverride ?? (isZoomLocked ? lockedFeatureZoomScale : zoomScale) }
    private let minZoomScale: CGFloat = 0.10
    private let maxZoomScale: CGFloat = 2.00
    fileprivate private(set) var isPinching: Bool = false
    fileprivate private(set) var isPanning: Bool = false

    /// 水平世界偏移（允许随捏合锚点变化；B1：支持双指平移）
    private var contentOffsetX: CGFloat = 0

    /// 相机（对外“单一真源”）
    var camera: EventListCamera {
        get { EventListCamera(scale: zoomScale, offset: CGPoint(x: contentOffsetX, y: contentOffset)) }
        set { applyCamera(newValue) }
    }

    /// 方案A：当 viewport 尺寸未就绪（例如 bounds/width=0）时，外部 camera 不立即 apply，
    /// 而是缓存，等待 layout 后再 apply 一次，避免 clampOffsetsToBounds() 把 offsetX 夹成 0 并回写持久化。
    private var pendingExternalCamera: EventListCamera? = nil
    private var isApplyingDeferredExternalCamera: Bool = false

    private var pinchStartScale: CGFloat = 1.0
    private var pinchStartOffset: CGPoint = .zero     // (x: contentOffsetX, y: contentOffset)
    private var pinchAnchorScreen: CGPoint = .zero
    private var pinchAnchorWorld: CGPoint = .zero

    private var zoomDisplayLink: CADisplayLink? = nil
    private var zoomAnimStartTime: CFTimeInterval = 0
    private let zoomAnimDuration: CFTimeInterval = 0.28
    private var zoomAnimFromScale: CGFloat = 1.0
    private var zoomAnimToScale: CGFloat = 1.0
    private var zoomAnimAnchorScreen: CGPoint = .zero
    private var zoomAnimAnchorWorld: CGPoint = .zero

    // MARK: - Unlock FeatureScale tween (iOS)
    /// 解锁过渡动画：让 featureZoomScale 从“锁定冻结值”平滑补齐到当前 zoomScale，避免语义效果瞬切
    private var unlockFeatureDisplayLink: CADisplayLink? = nil
    private var unlockFeatureStartTime: CFTimeInterval = 0
    private let unlockFeatureDuration: CFTimeInterval = 0.20
    private var unlockFeatureFrom: CGFloat = 1.0
    private var unlockFeatureTo: CGFloat = 1.0

    private var isUnlockFeatureTweenActive: Bool { unlockFeatureDisplayLink != nil }
    private var isListGesturesDisabledDuringUnlockTween: Bool {
        eventListDisableListGesturesDuringUnlockTween && isUnlockFeatureTweenActive
    }

    // MARK: - Horizontal bounce (iOS)
    private var offsetXDisplayLink: CADisplayLink? = nil
    private var offsetXAnimStartTime: CFTimeInterval = 0
    private let offsetXAnimDuration: CFTimeInterval = 0.28
    private var offsetXAnimFrom: CGFloat = 0
    private var offsetXAnimTo: CGFloat = 0

    private lazy var pinchRecognizer: UIPinchGestureRecognizer = {
        let r = UIPinchGestureRecognizer(target: self, action: #selector(handlePinch(_:)))
        r.cancelsTouchesInView = true
        r.delegate = self
        return r
    }()

    private var panStartOffset: CGPoint = .zero
    private lazy var twoFingerPanRecognizer: UIPanGestureRecognizer = {
        let r = UIPanGestureRecognizer(target: self, action: #selector(handleTwoFingerPan(_:)))
        r.minimumNumberOfTouches = 2
        r.maximumNumberOfTouches = 2
        r.cancelsTouchesInView = true
        r.delegate = self
        return r
    }()

    override init(frame: CGRect) {
        super.init(frame: frame)
        commonInit()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        commonInit()
    }

    private func commonInit() {
        addGestureRecognizer(pinchRecognizer)
        addGestureRecognizer(twoFingerPanRecognizer)
        // pinch 优先：当用户确实在缩放时，不让 pan 抢走手势
        twoFingerPanRecognizer.require(toFail: pinchRecognizer)
    }

    // MARK: - Inertia (iOS)
    /// ScrollResponder 抬手估算的初速度（pt/s，contentOffset 方向：向上滚动为正）
    fileprivate var pendingInertiaVelocity: CGFloat = 0
    
    private var displayLink: CADisplayLink? = nil
    private var inertiaVelocity: CGFloat = 0
    private var lastInertiaTimestamp: CFTimeInterval? = nil
    private let inertiaRate: CGFloat = UIScrollView.DecelerationRate.normal.rawValue
    
    private var isDecelerating: Bool { displayLink != nil }
    
    private func stopDeceleration() {
        displayLink?.invalidate()
        displayLink = nil
        inertiaVelocity = 0
        lastInertiaTimestamp = nil
        pendingInertiaVelocity = 0
    }

    private func stopZoomAnimation() {
        zoomDisplayLink?.invalidate()
        zoomDisplayLink = nil
    }

    private func stopUnlockFeatureTween() {
        unlockFeatureDisplayLink?.invalidate()
        unlockFeatureDisplayLink = nil
        featureZoomScaleOverride = nil
    }

    private func stopOffsetXAnimation() {
        offsetXDisplayLink?.invalidate()
        offsetXDisplayLink = nil
    }

    private func isViewportReady() -> Bool {
        let s = viewportScreenSize()
        return s.width > 1 && s.height > 1
    }

    override func layoutSubviews() {
        super.layoutSubviews()

        // 缩放交互中不回放外部 camera，避免与 pinch 抢写
        if isPinching { return }
        if isApplyingDeferredExternalCamera { return }

        guard isViewportReady(), let cam = pendingExternalCamera else { return }
        pendingExternalCamera = nil

        isApplyingDeferredExternalCamera = true
        Debugger.log(
            "📷 applyDeferredExternalCamera(iOS) | scale=\(String(format: "%.4f", cam.scale)) offset=(\(String(format: "%.2f", cam.offset.x)), \(String(format: "%.2f", cam.offset.y))) | customW=\(String(format: "%.1f", (customWidth ?? -1))) boundsW=\(String(format: "%.1f", bounds.width))"
        )
        setCameraFromExternal(cam, animated: false)
        isApplyingDeferredExternalCamera = false
    }

    private func viewportScreenSize() -> CGSize {
        let w = customWidth ?? bounds.width
        let fullH = customHeight ?? bounds.height
        let top = listViewportTopYScreen()
        return CGSize(width: w, height: max(0, fullH - top))
    }

    private func listViewportRectScreen() -> CGRect {
        let w = customWidth ?? bounds.width
        let fullH = customHeight ?? bounds.height
        let top = listViewportTopYScreen()
        return CGRect(x: 0, y: top, width: w, height: max(0, fullH - top))
    }

    private func worldTransformForCurrentViewport() -> CanvasWorldTransform {
        let viewport = CanvasViewport(screenRect: listViewportRectScreen())
        let camera = CanvasCamera2D(scale: zoomScale, offsetWorld: CGPoint(x: contentOffsetX, y: contentOffset))
        return CanvasWorldTransform(camera: camera, viewport: viewport)
    }

    private func viewportWorldSize() -> CGSize {
        let screen = viewportScreenSize()
        let s = max(zoomScale, 0.0001)
        return CGSize(width: screen.width / s, height: screen.height / s)
    }

    private func screenToWorld(_ p: CGPoint) -> CGPoint {
        worldTransformForCurrentViewport().screenToWorld(p)
    }

    private func clampOffsetsToBounds() {
        let beforeX = contentOffsetX

        // Y：世界坐标滚动边界
        let maxOffsetY = max(0, calculateTotalHeight() - viewportWorldSize().height)
        if contentOffset > maxOffsetY { contentOffset = maxOffsetY }
        if contentOffset < 0 { contentOffset = 0 }

        // X：水平画板（允许随缩放/双指平移变化）
        // - 非 laneMode：左对齐语义，minX=0
        // - laneMode：纯相机露出左侧泳道区域，允许 minX<0
        let viewportW = viewportScreenSize().width
        let viewportWorldW = viewportWorldSize().width
        let contentWorldW = contentWorldWidth()
        let branch: String
        // 方案A：viewportW 未就绪时不要做 X clamp（否则会把 offsetX 夹成 0，污染持久化）
        if viewportW <= 1 {
            branch = "skipX(viewportNotReady)"
        } else {
            let minX: CGFloat = laneModeMinOffsetX()
            let laneMode = minX < -0.0001
            branch = laneMode ? "clampLaneLeftAlign" : "clampLeft"
            let maxX: CGFloat = max(0, contentWorldW - viewportWorldW)
            contentOffsetX = max(minX, min(contentOffsetX, maxX))
        }

        // 证明用日志：当视口 width 未就绪（0/极小）或 X 发生明显变化时输出
        let boundsW = bounds.width
        let customW = customWidth ?? -1
        if viewportW <= 1 || abs(contentOffsetX - beforeX) >= 0.5 {
            Debugger.log(
                "📷 clampOffsetsToBounds(iOS) | branch=\(branch) | customW=\(String(format: "%.1f", customW)) boundsW=\(String(format: "%.1f", boundsW)) viewportW=\(String(format: "%.1f", viewportW)) worldW=\(String(format: "%.1f", viewportWorldW)) | scale=\(String(format: "%.4f", zoomScale)) | offsetX \(String(format: "%.2f", beforeX))→\(String(format: "%.2f", contentOffsetX))"
            )
        }
    }

    private func rubberBandScale(_ raw: CGFloat) -> CGFloat {
        if raw < minZoomScale {
            let excess = minZoomScale - raw
            let rubber = excess / (1 + excess * 6.0)
            return minZoomScale - rubber
        }
        if raw > maxZoomScale {
            let excess = raw - maxZoomScale
            let rubber = excess / (1 + excess * 6.0)
            return maxZoomScale + rubber
        }
        return raw
    }

    private func setZoomScaleKeepingAnchor(_ newScale: CGFloat, anchorScreen: CGPoint, anchorWorld: CGPoint) {
        zoomScale = max(0.0001, newScale)
        if isZoomLocked {
            // 锁定：像缩放图片一样，仅按 pinch 锚点缩放（不走 laneMode 的“方向2强制左对齐”语义）
            contentOffsetX = anchorWorld.x - anchorScreen.x / zoomScale
        } else {
            // 方向2：laneMode 下缩放强制 X 左对齐（牺牲 pinch 的 X 锚点稳定性）
            let minX = laneModeMinOffsetX()
            if minX < -0.0001 {
                contentOffsetX = minX
            } else {
                contentOffsetX = anchorWorld.x - anchorScreen.x / zoomScale
            }
        }
        contentOffset = anchorWorld.y - anchorScreen.y / zoomScale
        clampOffsetsToBounds()
        pinnedTopRecordUUIDs = computePinnedTopCandidates()
        pinnedBottomRecordUUIDs = computePinnedBottomCandidates()

        // 诊断：缩放时为何“没有缩进”
        // - indentWorldPerLevel() 是 world 单位；乘以 zoomScale 得到屏幕像素语义下的每级缩进 px
        let bucket = Int((zoomScale * 100).rounded())
        if lastIndentRuntimeBucket != bucket {
            lastIndentRuntimeBucket = bucket
            let maxLevel = levelByRecordIndex.values.max() ?? 0
            let indentWorld = indentWorldPerLevel()
            let indentPx = indentWorld * zoomScale
            Debugger.log("🧵 IndentRuntime(iOS) | scale=\(String(format: "%.4f", zoomScale)) bucket=\(bucket)% | indentPxPerLevel=\(String(format: "%.2f", indentPx)) | maxLevel=\(maxLevel)")
        }

        Debugger.log(
            "📷 onCameraChanged(iOS) | source=pinch | scale=\(String(format: "%.4f", camera.scale)) offset=(\(String(format: "%.2f", camera.offset.x)), \(String(format: "%.2f", camera.offset.y))) | boundsW=\(String(format: "%.1f", bounds.width))"
        )
        onCameraChanged?(camera)
        setNeedsDisplay()
    }

    private func startZoomBounceIfNeeded(anchorScreen: CGPoint) {
        let target = max(minZoomScale, min(maxZoomScale, zoomScale))
        guard abs(target - zoomScale) > 0.0005 else { return }

        stopZoomAnimation()
        zoomAnimStartTime = CACurrentMediaTime()
        zoomAnimFromScale = zoomScale
        zoomAnimToScale = target
        zoomAnimAnchorScreen = anchorScreen
        zoomAnimAnchorWorld = screenToWorld(anchorScreen)

        let link = CADisplayLink(target: self, selector: #selector(stepZoomBounce(_:)))
        link.add(to: .main, forMode: .common)
        zoomDisplayLink = link
    }

    @objc private func stepZoomBounce(_ link: CADisplayLink) {
        let elapsed = max(0, link.timestamp - zoomAnimStartTime)
        let t = max(0, min(1, elapsed / zoomAnimDuration))

        // 欠阻尼 step response（轻微回弹）
        let zeta: CGFloat = 0.82
        let omega0: CGFloat = 14.0
        let wd = omega0 * sqrt(max(0.0001, 1 - zeta * zeta))
        let tt = CGFloat(elapsed)
        let expTerm = exp(-zeta * omega0 * tt)
        let c = cos(wd * tt)
        let s = sin(wd * tt)
        let inv = zeta / sqrt(max(0.0001, 1 - zeta * zeta))
        let step = 1 - expTerm * (c + inv * s)

        let scaleNow = zoomAnimFromScale + (zoomAnimToScale - zoomAnimFromScale) * step
        setZoomScaleKeepingAnchor(scaleNow, anchorScreen: zoomAnimAnchorScreen, anchorWorld: zoomAnimAnchorWorld)

        if t >= 1 {
            stopZoomAnimation()
            setZoomScaleKeepingAnchor(zoomAnimToScale, anchorScreen: zoomAnimAnchorScreen, anchorWorld: zoomAnimAnchorWorld)
        }
    }

    private func startUnlockFeatureTween(from: CGFloat, to: CGFloat) {
        stopUnlockFeatureTween()
        let f = max(0.0001, from)
        let t = max(0.0001, to)
        guard abs(f - t) > 0.0005 else { return }

        unlockFeatureStartTime = CACurrentMediaTime()
        unlockFeatureFrom = f
        unlockFeatureTo = t
        featureZoomScaleOverride = f

        let link = CADisplayLink(target: self, selector: #selector(stepUnlockFeatureTween(_:)))
        link.add(to: .main, forMode: .common)
        unlockFeatureDisplayLink = link
    }

    @objc private func stepUnlockFeatureTween(_ link: CADisplayLink) {
        let elapsed = max(0, link.timestamp - unlockFeatureStartTime)
        let tt = max(0, min(1, elapsed / unlockFeatureDuration))
        let x = CGFloat(tt)
        let eased = x * x * (3 - 2 * x) // smoothstep
        featureZoomScaleOverride = unlockFeatureFrom + (unlockFeatureTo - unlockFeatureFrom) * eased
        setNeedsDisplay()

        if tt >= 1 {
            stopUnlockFeatureTween() // 清空 override，回到 featureZoomScale==zoomScale
            setNeedsDisplay()
        }
    }

    @objc private func handlePinch(_ r: UIPinchGestureRecognizer) {
        let anchor = r.location(in: self)
        switch r.state {
        case .began:
            stopDeceleration()
            stopZoomAnimation()
            stopOffsetXAnimation()
            isPinching = true
            pinchStartScale = zoomScale
            pinchStartOffset = CGPoint(x: contentOffsetX, y: contentOffset)
            pinchAnchorScreen = anchor
            pinchAnchorWorld = screenToWorld(anchor)

            // 缩放时禁止滚动：清空触摸响应者（避免 ScrollResponder 继续推进）
            touchResponders.removeAll()
            latestTouchPositions.removeAll()
        case .changed:
            let raw = pinchStartScale * r.scale
            let rubber = rubberBandScale(raw)
            setZoomScaleKeepingAnchor(rubber, anchorScreen: pinchAnchorScreen, anchorWorld: pinchAnchorWorld)
        case .ended, .cancelled, .failed:
            isPinching = false
            startZoomBounceIfNeeded(anchorScreen: anchor)
        default:
            break
        }
    }

    // MARK: - Two-finger pan (iOS) + horizontal rubber band
    /// laneMode 下相机 X 的最小值（纯相机“强制左对齐”）
    /// - 目标：确保 lane0 的节点圆点在屏幕左侧不会被裁切（center >= nodeRadiusPx + edgePaddingPx）
    /// - 注意：这是“方向2”的语义，会牺牲 pinch 的 X 锚点稳定性（缩放时横向可能跳动）
    private func laneModeMinOffsetX() -> CGFloat {
        let perLevelW = indentWorldPerLevel()
        // laneMode 属于“语义缩放”效果：锁定时也应以 featureZoomScale 判定
        let laneMode = (featureZoomScale < 0.999 && perLevelW > 0.0001)
        guard laneMode else { return 0 }

        let s = max(zoomScale, 0.0001)
        let nodeRadiusPx: CGFloat = 2.5
        let edgePaddingPx: CGFloat = 0.5
        let minCenterPx: CGFloat = nodeRadiusPx + edgePaddingPx // 3.0px：保证圆点左边缘不被 clip
        let minCenterW: CGFloat = minCenterPx / s

        // lane panel（world 负 X）几何：与 draw(_:) lane block 保持一致
        let gapW = laneToCardGapWorld()
        let lanePanelShiftW = gapW
        let baseLeftW: CGFloat = 12
        let lane0RawX: CGFloat = baseLeftW - gapW - lanePanelShiftW

        // (lane0RawX - offsetX) * scale >= minCenterPx  =>  offsetX <= lane0RawX - minCenterPx/scale
        return lane0RawX - minCenterW
    }

    private func offsetXBounds() -> (minX: CGFloat, maxX: CGFloat) {
        let viewportWorldW = viewportWorldSize().width
        let contentW = contentWorldWidth()
        let maxX = max(0, contentW - viewportWorldW)

        // 方向2：laneMode 下强制左对齐（minX < 0），确保 lane0 不裁切
        return (laneModeMinOffsetX(), maxX)
    }

    private func rubberBandOffset(_ raw: CGFloat, min: CGFloat, max: CGFloat) -> CGFloat {
        if raw < min {
            let excess = min - raw
            let rubber = excess / (1 + excess * 0.35)
            return min - rubber
        }
        if raw > max {
            let excess = raw - max
            let rubber = excess / (1 + excess * 0.35)
            return max + rubber
        }
        return raw
    }

    private func clampedOffsetX(_ x: CGFloat) -> CGFloat {
        let b = offsetXBounds()
        return max(b.minX, min(x, b.maxX))
    }

    private func startOffsetXBounceIfNeeded() {
        // 仅处理 X 回弹（Y 仍沿用列表滚动 clamp）
        let target = clampedOffsetX(contentOffsetX)
        guard abs(target - contentOffsetX) > 0.2 else { return }

        stopOffsetXAnimation()
        offsetXAnimStartTime = CACurrentMediaTime()
        offsetXAnimFrom = contentOffsetX
        offsetXAnimTo = target

        let link = CADisplayLink(target: self, selector: #selector(stepOffsetXBounce(_:)))
        link.add(to: .main, forMode: .common)
        offsetXDisplayLink = link
    }

    @objc private func stepOffsetXBounce(_ link: CADisplayLink) {
        let now = CACurrentMediaTime()
        let elapsed = max(0, now - offsetXAnimStartTime)
        let t = max(0, min(1, elapsed / offsetXAnimDuration))

        // 临界阻尼弹簧（与缩放回弹一致的手感）
        let zeta: CGFloat = 0.82
        let omega0: CGFloat = 14.0
        let wd = omega0 * sqrt(max(0.0001, 1 - zeta * zeta))
        let tt = CGFloat(elapsed)
        let expTerm = exp(-zeta * omega0 * tt)
        let c = cos(wd * tt)
        let s = sin(wd * tt)
        let inv = zeta / sqrt(max(0.0001, 1 - zeta * zeta))
        let step = 1 - expTerm * (c + inv * s)

        contentOffsetX = offsetXAnimFrom + (offsetXAnimTo - offsetXAnimFrom) * step
        setNeedsDisplay()

        if t >= 1 {
            stopOffsetXAnimation()
            contentOffsetX = offsetXAnimTo
            Debugger.log(
                "📷 onCameraChanged(iOS) | source=panBounceX | scale=\(String(format: "%.4f", camera.scale)) offset=(\(String(format: "%.2f", camera.offset.x)), \(String(format: "%.2f", camera.offset.y))) | boundsW=\(String(format: "%.1f", bounds.width))"
            )
            onCameraChanged?(camera)
            setNeedsDisplay()
        }
    }

    @objc private func handleTwoFingerPan(_ r: UIPanGestureRecognizer) {
        // 缩放进行中：不允许同时平移
        if isPinching { return }

        switch r.state {
        case .began:
            stopDeceleration()
            stopZoomAnimation()
            stopOffsetXAnimation()
            isPanning = true
            panStartOffset = CGPoint(x: contentOffsetX, y: contentOffset)

            // 平移时同样禁止单指滚动响应者继续推进
            touchResponders.removeAll()
            latestTouchPositions.removeAll()

        case .changed:
            let translation = r.translation(in: self)
            let s = max(zoomScale, 0.0001)
            let rawX = panStartOffset.x - translation.x / s
            let rawY = panStartOffset.y - translation.y / s

            let b = offsetXBounds()
            contentOffsetX = rubberBandOffset(rawX, min: b.minX, max: b.maxX)
            contentOffset = rawY // y 通过 didSet clamp
            setNeedsDisplay()

        case .ended, .cancelled, .failed:
            isPanning = false
            startOffsetXBounceIfNeeded()
            Debugger.log(
                "📷 onCameraChanged(iOS) | source=panEnd | scale=\(String(format: "%.4f", camera.scale)) offset=(\(String(format: "%.2f", camera.offset.x)), \(String(format: "%.2f", camera.offset.y))) | boundsW=\(String(format: "%.1f", bounds.width))"
            )
            onCameraChanged?(camera)
            setNeedsDisplay()

        default:
            break
        }
    }

    // MARK: - UIGestureRecognizerDelegate
    override func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        // 解锁过渡期：禁用列表内容区的手势（HUD 不受影响）
        if isListGesturesDisabledDuringUnlockTween {
            if gestureRecognizer === pinchRecognizer { return false }
            if gestureRecognizer === twoFingerPanRecognizer { return false }
        }

        // 正在连线/圆圈交互时，禁止进入 pinch（避免状态冲突）
        if gestureRecognizer === pinchRecognizer {
            if linkingState != nil { return false }
            if touchResponders.values.contains(where: { $0 is CircleResponder }) { return false }
        }
        if gestureRecognizer === twoFingerPanRecognizer {
            if linkingState != nil { return false }
            if touchResponders.values.contains(where: { $0 is CircleResponder }) { return false }
        }
        return true
    }
    
    private func startDecelerationIfNeeded() {
        let v0 = pendingInertiaVelocity
        pendingInertiaVelocity = 0
        
        // 起步阈值：太小就不启动惯性（避免抖动）
        guard abs(v0) > 30 else { return }
        
        stopDeceleration()
        inertiaVelocity = v0
        
        let link = CADisplayLink(target: self, selector: #selector(stepInertia(_:)))
        link.add(to: .main, forMode: .common)
        displayLink = link
    }
    
    @objc private func stepInertia(_ link: CADisplayLink) {
        // 计算 dt（秒）
        let now = link.timestamp
        let dt: CFTimeInterval
        if let last = lastInertiaTimestamp {
            dt = max(1.0 / 120.0, now - last)
        } else {
            dt = max(1.0 / 120.0, link.duration)
        }
        lastInertiaTimestamp = now
        
        let oldOffset = contentOffset
        contentOffset += inertiaVelocity * CGFloat(dt)
        let newOffset = contentOffset
        
        // 保持锚定逻辑与手动滚动一致
        updateAnchorPinning(oldOffset: oldOffset, newOffset: newOffset)
        
        // 指数衰减（模拟 UIScrollView decelerationRate）
        inertiaVelocity *= pow(inertiaRate, CGFloat(dt) * 1000)
        
        // 停止条件：速度很小或已经撞到边界（offset 被 clamp 后不再变化）
        if abs(inertiaVelocity) < 8 || newOffset == oldOffset {
            stopDeceleration()
        }
    }
    
    // MARK: - Anchoring / linking state (iOS) - Shared models (see EventListInteractionModels.swift)
    /// 锚定行：使用 Record.uuid 作为稳定身份（避免筛选/重排导致 index 过期）
    private var anchoredRecordUUID: String? = nil
    private var anchoredEdge: AnchorEdge = .none
    // 多行顶部堆叠（同侧悬浮）支持：被选中的多行可在顶部按“抵达顺序”堆叠
    private var pinnedTopRecordUUIDs: [String] = []
    // 多行底部堆叠（同侧悬浮）支持：被选中的多行可在底部按“抵达顺序”堆叠
    private var pinnedBottomRecordUUIDs: [String] = []
    private let edgePadding: CGFloat = 12

    /// 统一的连线状态（仅用于绿圈“连线状态”会话）
    private var linkingState: LinkingState? = nil
    /// 红圈“被选中状态”的多选集合（蓝色高亮）
    private var selectedRecordUUIDs: Set<String> = []
    /// 锚定需求栈：选中先入栈，连线后入栈；结束连线或取消选中时出栈
    private var anchorStack: [AnchorLayer] = []
    
    /// 当前 records 的 uuid -> index 映射（records 更新时重建）
    private var recordIndexByUUID: [String: Int] = [:]
    
    private func resolveIndex(_ uuid: String) -> Int? {
        recordIndexByUUID[uuid]
    }
    
    private func uuidForIndex(_ idx: Int) -> String? {
        guard idx >= 0 && idx < records.count else { return nil }
        return records[idx].uuid
    }
    
    // MARK: - Legacy index views (derived from UUID state)
    // 说明：为减少大范围重写，部分绘制/命中逻辑仍以 recordIndex(Int) 作为入参。
    // 这些计算属性把“稳定 UUID 状态”映射为“当前 records 的 index 视图”，避免筛选后 index 过期导致越界。
    private var anchoredIndex: Int? {
        guard let uuid = anchoredRecordUUID else { return nil }
        return resolveIndex(uuid)
    }
    private var pinnedTopIndices: [Int] {
        pinnedTopRecordUUIDs.compactMap { resolveIndex($0) }
    }
    private var pinnedBottomIndices: [Int] {
        pinnedBottomRecordUUIDs.compactMap { resolveIndex($0) }
    }
    private var selectedIndices: Set<Int> {
        Set(selectedRecordUUIDs.compactMap { resolveIndex($0) })
    }

    /// 记录所有活动触点的最新位置（用于红圈模式下的浅蓝高亮）
    private var latestTouchPositions: [UITouch: CGPoint] = [:]

    // MARK: - Thread hierarchy / indentation (iOS)
    /// Thread 列表（用于按“最近更新的靠左”进行缩进；若为空则所有记录视为 level=0）
    var threads: [Thread] = [] {
        didSet {
            rebuildThreadLevelsCache()
            rebuildRecordLevelsCache()
            setNeedsDisplay()
        }
    }

    /// 缩进参数：在最小缩放时，每级缩进的屏幕像素（px）
    private let maxIndentPxPerLevelAtMinScale: CGFloat = 50

    /// Thread 最新活动时间（用于“最近更新的靠左”）
    /// - 取值规则：max(该 thread 关联的 record.time, thread.createdAt)
    /// - 时间字符串格式均为 yyyyMMdd_HHmmss，按字典序可比较新旧
    private var lastActivityByThreadUUID: [String: String] = [:]
    private var levelByThreadUUID: [String: Int] = [:]
    /// records 索引 -> level（用于绘制/命中）
    private var levelByRecordIndex: [Int: Int] = [:]
    /// 避免刷屏：仅当缩进诊断信息变化时输出
    private var lastIndentDiagnostics: (threads: Int, anyParent: Bool, records: Int, recordsWithRefs: Int, maxLevel: Int)? = nil
    /// pinch 过程中用于诊断：按 scale bucket 降采样
    private var lastIndentRuntimeBucket: Int? = nil

    // MARK: - Lane diagnostics (iOS)
    /// 泳道诊断：仅在缩小进入泳道模式时输出（避免刷屏）
    private var laneDiagWasActive: Bool = false
    private var laneDiagLastBucket: Int? = nil              // scale*1000 bucket
    private var laneDiagLastLaneCount: Int? = nil
    private var laneDiagLastFirstLaneUUID: String? = nil
    private var laneDiagLastFirstLaneCount: Int? = nil
    
    // MARK: - HUD (iOS, screen-space) - TopBar “栏目” (CanvasUI 方案A)
    private let canvasHudID: CanvasUIID = CanvasUIID(raw: "eventlist.hud")
    private var canvasHudRuntime: CanvasUIRuntime = CanvasUIRuntime()
    fileprivate var isHudDropdownOpen: Bool { canvasHudIsDropdownOpen() }
    
    /// 顶部栏目在屏幕坐标中的“基准尺寸”（用于分区：栏目独占区域 + 列表视口从栏目底边开始）
    /// - 说明：栏目外框宽度实际会铺满可用宽度；这里的 width 主要用于内部内容布局基准
    private let hudBarSize: CGSize = CGSize(width: 680, height: 40)

    private func canvasHudIsDropdownOpen() -> Bool {
        let st = canvasHudRuntime.getState(canvasHudID, EventListCanvasHud.State.self) { .init() }
        return st.dropdown != .none
    }

    private func canvasHudEnv() -> CanvasUIEnv {
        CanvasUIEnv(bounds: bounds, safeInsets: CanvasInsets(safeAreaInsets), appearance: canvasUIAppearance())
    }

    private func canvasUIAppearance() -> CanvasUIAppearance {
        switch traitCollection.userInterfaceStyle {
        case .light: return .light
        case .dark: return .dark
        default: return .unspecified
        }
    }

    private func makeCanvasHud(onAction: @escaping (EventListCanvasHud.Action) -> Void) -> EventListCanvasHud {
        EventListCanvasHud(
            id: canvasHudID,
            model: .init(
                barSize: hudBarSize,
                align: .center,
                useRoundedCorners: false,
                zoomScale: zoomScale,
                isZoomLocked: isZoomLocked,
                threads: threads,
                selectedThreadUUID: selectedThreadUUID,
                highlightThreadUUID: highlightThreadUUID,
                selectedRecordType: selectedRecordType,
                isLoading: isLoading
            ),
            onAction: onAction
        )
    }

    private func handleCanvasHudAction(_ action: EventListCanvasHud.Action) {
        switch action {
        case .none:
            break
        case .reset:
            setCameraFromExternal(.default, animated: false)
        case .refresh:
            if !isLoading { onRefreshRequested?() }
        case .toggleZoomLock:
            setZoomLocked(!isZoomLocked, source: "hud")
        case .toggleThreadDropdown, .toggleHighlightThreadDropdown, .toggleTypeDropdown, .closeDropdown, .threadPageUp, .threadPageDown:
            break
        case .selectThread(let uuid):
            selectedThreadUUID = uuid
            onFilterChanged?(selectedThreadUUID, selectedRecordType)
        case .selectHighlightThread(let uuid):
            highlightThreadUUID = uuid
            onHighlightChanged?(highlightThreadUUID)
        case .selectType(let t):
            selectedRecordType = t
            onFilterChanged?(selectedThreadUUID, selectedRecordType)
        }
        setNeedsDisplay()
    }

    private func setZoomLocked(_ locked: Bool, source: String) {
        guard locked != isZoomLocked else { return }
        if locked {
            // 锁定开启：冻结“当前语义缩放状态”（若处于解锁过渡中，则以 override 为准）
            let currentFeature = featureZoomScale
            stopUnlockFeatureTween()
            lockedFeatureZoomScale = max(minZoomScale, min(maxZoomScale, currentFeature))
            isZoomLocked = true
        } else {
            // 解锁：启动一次性补齐 tween，让语义从冻结值平滑过渡到当前 zoomScale
            let from = lockedFeatureZoomScale
            let to = zoomScale
            isZoomLocked = false
            startUnlockFeatureTween(from: from, to: to)
        }

        // 锁定切换时：语义缩放口径改变（laneMode/minX 等），需要重新 clamp 并回写外部 camera
        if !isZoomLocked {
            // 解锁：若当前已缩小进入 laneMode，则对齐到 laneModeMinOffsetX（方向2语义）
            let minX = laneModeMinOffsetX()
            if minX < -0.0001 { contentOffsetX = minX }
        }
        clampOffsetsToBounds()
        pinnedTopRecordUUIDs = computePinnedTopCandidates()
        pinnedBottomRecordUUIDs = computePinnedBottomCandidates()

        Debugger.log(
            "🔒 zoomLock(iOS) | \(source) | locked=\(isZoomLocked) | render=\(String(format: "%.4f", zoomScale)) feature=\(String(format: "%.4f", featureZoomScale)) offset=(\(String(format: "%.2f", contentOffsetX)), \(String(format: "%.2f", contentOffset)))"
        )
        onCameraChanged?(camera)
        setNeedsDisplay()
    }

    private func canvasHudFrame() -> CGRect {
        makeCanvasHud(onAction: { _ in }).layout(env: canvasHudEnv(), rt: canvasHudRuntime)
    }

    @discardableResult
    private func dispatchCanvasHudPointer(
        id: Int,
        phase: CanvasPointerPhase,
        location: CGPoint,
        delta: CGPoint = .zero
    ) -> Bool {
        let env = canvasHudEnv()
        let element = makeCanvasHud(onAction: { [weak self] action in self?.handleCanvasHudAction(action) })
        let frame = element.layout(env: env, rt: canvasHudRuntime)
        return element.handle(CanvasPointerEvent(id: id, phase: phase, location: location, delta: delta, flags: 0), frame: frame, env: env, rt: canvasHudRuntime)
    }
    
    /// 外部筛选单一真源（来自 RecordList）
    var selectedThreadUUID: String? = nil {
        didSet {
            if oldValue != selectedThreadUUID {
                Debugger.log(
                    "🎛️ filter(thread) | \(String(describing: oldValue)) → \(String(describing: selectedThreadUUID)) | records.count=\(records.count) | anchoredUUID=\(String(describing: anchoredRecordUUID)) anchoredEdge=\(anchoredEdge) | pinnedTop=\(pinnedTopRecordUUIDs.count) pinnedBottom=\(pinnedBottomRecordUUIDs.count) | selected.count=\(selectedRecordUUIDs.count)"
                )
            }
            setNeedsDisplay()
        }
    }
    var selectedRecordType: Record.RecordType? = nil {
        didSet {
            if oldValue != selectedRecordType {
                Debugger.log(
                    "🎛️ filter(type) | \(String(describing: oldValue)) → \(String(describing: selectedRecordType)) | records.count=\(records.count) | anchoredUUID=\(String(describing: anchoredRecordUUID)) anchoredEdge=\(anchoredEdge) | pinnedTop=\(pinnedTopRecordUUIDs.count) pinnedBottom=\(pinnedBottomRecordUUIDs.count) | selected.count=\(selectedRecordUUIDs.count)"
                )
            }
            setNeedsDisplay()
        }
    }
    
    /// Thread 高亮单一真源（来自 RecordList/@AppStorage），不影响筛选，仅用于渲染置灰
    var highlightThreadUUID: String? = nil {
        didSet {
            if oldValue != highlightThreadUUID {
                Debugger.log(
                    "🎛️ highlight(thread) | \(String(describing: oldValue)) → \(String(describing: highlightThreadUUID)) | records.count=\(records.count)"
                )
            }
            setNeedsDisplay()
        }
    }
    /// 内部点击 HUD 改变筛选时回调到 SwiftUI
    var onFilterChanged: ((String?, Record.RecordType?) -> Void)? = nil
    /// 内部点击 HUD 改变高亮时回调到 SwiftUI
    var onHighlightChanged: ((String?) -> Void)? = nil
    
    /// 顶部栏“刷新”回调（由 SwiftUI 提供具体实现）
    var onRefreshRequested: (() -> Void)? = nil
    /// 刷新中：用于 HUD 按钮禁用态展示
    var isLoading: Bool = false { didSet { setNeedsDisplay() } }
    
    // MARK: - HUD press/scroll state
    // 已迁移到 CanvasUIRuntime 的 retained state（EventListCanvasHud.State）
    
    /// 方案A：计算顶部冻结区在“屏幕坐标”的底边（用于 HUD 避让）
    private func topFrozenScreenBottomY() -> CGFloat {
        let stackCount = pinnedTopRecordUUIDs.count
        let extraAnchoredTop: Int = {
            guard anchoredEdge == .top, let a = anchoredRecordUUID else { return 0 }
            if pinnedTopRecordUUIDs.contains(a) { return 0 }
            if pinnedBottomRecordUUIDs.contains(a) { return 0 }
            return 1
        }()
        let count = stackCount + extraAnchoredTop
        guard count > 0 else { return 0 }
        let strideWorld = EventEntity.itemHeight + EventEntity.itemSpacing
        let bottomWorld = edgePadding + CGFloat(count - 1) * strideWorld + EventEntity.itemHeight
        return bottomWorld * zoomScale
    }

    /// 顶部栏目独占区域后：顶部悬停/顶部堆叠的“世界坐标”起点（等于列表视口顶部）
    /// - 语义：列表视口的屏幕 y=0 已对应“顶部栏目外框底边”，因此这里不再叠加栏目高度/间距
    /// - 参数 offset: 当前 contentOffset（世界坐标视口原点 y）
    private func topPinnedBaseYWorld(offset: CGFloat) -> CGFloat {
        offset
    }
    
    /// 分区：列表视口在屏幕坐标中的 top（等于顶部栏目外框底边）
    private func listViewportTopYScreen() -> CGFloat {
        (safeAreaInsets.top + 8) + hudBarSize.height
    }
    
    /// 在屏幕坐标系绘制顶部栏目（CanvasUI 方案A）
    private func drawHUDScreenSpace(context: CGContext) {
        canvasHudRuntime.beginFrame()
        let env = canvasHudEnv()
        let element = makeCanvasHud(onAction: { [weak self] action in self?.handleCanvasHudAction(action) })
        let barFrame = element.layout(env: env, rt: canvasHudRuntime)
        element.draw(ctx: CanvasUIRenderContext(cg: context, env: env), frame: barFrame, rt: canvasHudRuntime)
    }

    override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        if previousTraitCollection?.userInterfaceStyle != traitCollection.userInterfaceStyle {
            setNeedsDisplay()
        }
    }

    var records: [Record] = [] {
        didSet {
            // records 更新（筛选/刷新/插删）后：重建 uuid->index 映射，并收敛交互状态（根治 index 过期）
            var tmpIndexByUUID: [String: Int] = [:]
            var dupIndicesByUUID: [String: [Int]] = [:]
            for (i, r) in records.enumerated() {
                if tmpIndexByUUID[r.uuid] == nil {
                    tmpIndexByUUID[r.uuid] = i
                } else {
                    dupIndicesByUUID[r.uuid, default: [tmpIndexByUUID[r.uuid]!]].append(i)
                }
            }
            if !dupIndicesByUUID.isEmpty {
                let sample = dupIndicesByUUID.prefix(3).map { (uuid, indices) -> String in
                    let parts = indices.prefix(3).compactMap { idx -> String? in
                        guard idx >= 0, idx < records.count else { return nil }
                        let rr = records[idx]
                        return "#\(idx)(time=\(rr.time), type=\(rr.type.rawValue), detail=\(rr.detail.prefix(12))…)"
                    }.joined(separator: ", ")
                    return "\(String(uuid.prefix(8)))… -> [\(parts)]"
                }.joined(separator: " | ")
                Debugger.error("🧨 duplicateRecordUUID detected | count=\(dupIndicesByUUID.count) | sample=\(sample)")
            }
            recordIndexByUUID = tmpIndexByUUID
            let currentUUIDs = Set(recordIndexByUUID.keys)
            
            // 收敛：selected/pinned/anchored/anchorStack 只保留仍存在于当前 records 的 uuid
            selectedRecordUUIDs = selectedRecordUUIDs.intersection(currentUUIDs)
            pinnedTopRecordUUIDs = pinnedTopRecordUUIDs.filter { currentUUIDs.contains($0) }
            pinnedBottomRecordUUIDs = pinnedBottomRecordUUIDs.filter { currentUUIDs.contains($0) }
            anchorStack = anchorStack.filter { currentUUIDs.contains($0.uuid) }
            
            if let a = anchoredRecordUUID, !currentUUIDs.contains(a) {
                anchoredRecordUUID = nil
                anchoredEdge = .none
            }
            if let ls = linkingState, !currentUUIDs.contains(ls.sourceUUID) {
                linkingState = nil
            }
            if !circleLineStates.isEmpty {
                circleLineStates = circleLineStates.filter { currentUUIDs.contains($0.value.circleRecordUUID) }
            }
            
            Debugger.log(
                "🧾 recordsDidSet(EventListDrawView) | \(oldValue.count) → \(records.count) | anchoredUUID=\(String(describing: anchoredRecordUUID)) edge=\(anchoredEdge) | pinnedTop=\(pinnedTopRecordUUIDs.count) pinnedBottom=\(pinnedBottomRecordUUIDs.count) | selected.count=\(selectedRecordUUIDs.count)"
            )
            rebuildDisplayModel()
            rebuildThreadLevelsCache()
            rebuildRecordLevelsCache()
            updateContentSize()
        }
    }

    // MARK: - Date header rows (display model)
    /// 将“日期”作为独立一行插入到自绘制列表中（不带圆圈/不可交互）
    private typealias DisplayItem = EventListDisplayItem
    
    private let dateHeaderHeight: CGFloat = 24
    private var displayItems: [DisplayItem] = []
    /// 每个 display item 的内容内起始 y（不包含 drawingBounds.minY 与 contentOffset）
    private var displayBaseMinY: [CGFloat] = []
    /// recordIndex -> displayIndex，用于命中/锚定计算
    private var recordIndexToDisplayIndex: [Int: Int] = [:]
    /// 缓存：总内容高度（用于滚动边界）
    private var cachedTotalHeight: CGFloat = 0
    
    private func displayItemHeight(_ item: DisplayItem) -> CGFloat {
        switch item {
        case .dateHeader:
            return dateHeaderHeight
        case .record:
            return EventEntity.itemHeight
        }
    }
    
    private func rebuildDisplayModel() {
        displayItems.removeAll(keepingCapacity: true)
        displayBaseMinY.removeAll(keepingCapacity: true)
        recordIndexToDisplayIndex.removeAll(keepingCapacity: true)
        cachedTotalHeight = 0
        
        guard !records.isEmpty else { return }
        
        var currentDayKey: String? = nil
        for i in stride(from: records.count - 1, through: 0, by: -1) {
            let key = dayKey(from: records[i])
            if key != currentDayKey {
                displayItems.append(.dateHeader(formatDayKey(key)))
                currentDayKey = key
            }
            displayItems.append(.record(i))
        }
        
        var y: CGFloat = edgePadding
        for (displayIndex, item) in displayItems.enumerated() {
            displayBaseMinY.append(y)
            if case .record(let recordIndex) = item {
                recordIndexToDisplayIndex[recordIndex] = displayIndex
            }
            y += displayItemHeight(item) + EventEntity.itemSpacing
        }
        if !displayItems.isEmpty {
            y -= EventEntity.itemSpacing // 移除末尾多余间距
        }
        cachedTotalHeight = y + edgePadding
    }

    /// 根据“最近更新的 Thread 靠左”计算 level：
    /// - level=0 最靠左（最新活跃）
    /// - 无层级上限：thread 越多越往右（通过画板水平平移查看）
    private func rebuildThreadLevelsCache() {
        lastActivityByThreadUUID.removeAll(keepingCapacity: true)
        levelByThreadUUID.removeAll(keepingCapacity: true)

        // 1) 先用 thread.createdAt 作为兜底活动时间
        for t in threads {
            lastActivityByThreadUUID[t.uuid] = t.createdAt
        }

        // 2) 用 records 的最新 time 覆盖（字典序可比较新旧）
        for r in records {
            guard let refs = r.threadRefs, !refs.isEmpty else { continue }
            for uuid in refs {
                let current = lastActivityByThreadUUID[uuid]
                if current == nil || r.time > (current ?? "") {
                    lastActivityByThreadUUID[uuid] = r.time
                }
            }
        }

        // 3) 排序：最近更新靠左（desc）
        let sorted = threads.sorted { a, b in
            let ta = lastActivityByThreadUUID[a.uuid] ?? a.createdAt
            let tb = lastActivityByThreadUUID[b.uuid] ?? b.createdAt
            if ta != tb { return ta > tb }
            if a.createdAt != b.createdAt { return a.createdAt > b.createdAt }
            return a.title < b.title
        }

        for (idx, t) in sorted.enumerated() {
            // 方案一（无Thread泳道放最左）：为无Thread预留 level=0，真实 Thread 从 level=1 开始
            levelByThreadUUID[t.uuid] = idx + 1
        }
    }

    private func rebuildRecordLevelsCache() {
        // level 依赖 records（最近活动排序），这里兜底确保最新
        rebuildThreadLevelsCache()

        levelByRecordIndex.removeAll(keepingCapacity: true)
        guard !records.isEmpty else { return }

        var recordsWithRefs = 0
        for (i, r) in records.enumerated() {
            let level: Int = {
                guard let refs = r.threadRefs, !refs.isEmpty else { return 0 }
                recordsWithRefs += 1
                let knownLevels = refs.compactMap { levelByThreadUUID[$0] }
                // refs 全部失效（threads 中找不到）：归入“无Thread泳道”（level=0）
                guard !knownLevels.isEmpty else { return 0 }
                return knownLevels.max() ?? 0
            }()
            levelByRecordIndex[i] = level
        }

        // 诊断：为什么“缩小后没有缩进”
        let anyParent = threads.contains(where: { $0.parentUUID != nil })
        let maxLevel = levelByRecordIndex.values.max() ?? 0
        let diag = (threads: threads.count, anyParent: anyParent, records: records.count, recordsWithRefs: recordsWithRefs, maxLevel: maxLevel)
        if lastIndentDiagnostics == nil
            || lastIndentDiagnostics?.threads != diag.threads
            || lastIndentDiagnostics?.anyParent != diag.anyParent
            || lastIndentDiagnostics?.records != diag.records
            || lastIndentDiagnostics?.recordsWithRefs != diag.recordsWithRefs
            || lastIndentDiagnostics?.maxLevel != diag.maxLevel
        {
            lastIndentDiagnostics = diag
            Debugger.log("🧵 IndentDiag(iOS) | threads=\(diag.threads) anyParent=\(diag.anyParent) | records=\(diag.records) recordsWithThreadRefs=\(diag.recordsWithRefs) | maxLevel=\(diag.maxLevel)")
            // 采样前几条（避免刷屏）
            for i in 0..<min(5, records.count) {
                let refs = records[i].threadRefs ?? []
                let lvl = levelByRecordIndex[i] ?? 0
                Debugger.log("🧵 IndentSample(iOS) | record[\(i)] refs=\(refs) -> level=\(lvl)")
            }
        }
    }

    private func indentWorldPerLevel() -> CGFloat {
        // 仅在缩小（scale<1）时引入缩进；缩小越多缩进越大
        let s = max(featureZoomScale, 0.0001)
        if s >= 0.999 { return 0 }
        let denom = max(0.0001, 1 - minZoomScale)
        let t = max(0, min(1, (1 - s) / denom)) // 0..1
        let indentPx = maxIndentPxPerLevelAtMinScale * t
        return indentPx / s  // 屏幕像素语义 -> 世界单位
    }

    /// 泳道“左侧露出区域”的基准宽度（屏幕像素语义）
    /// - scale>=100%：返回 0（不允许向左露出）
    /// - scale<100% 且开始缩进：返回固定 10px 对应的 world 宽度
    /// - Note: 该值目前同时用于
    ///   1) 相机 X 方向允许的负 offset 范围（纯相机露出 lane panel）
    ///   2) 泳道线额外左移到 world 负 X（lanePanelShiftW）
    private func laneToCardGapWorld() -> CGFloat {
        let s = max(featureZoomScale, 0.0001)
        if s >= 0.999 { return 0 }
        let gapPx: CGFloat = 10
        return gapPx / s
    }

    private func indentWorld(for recordIndex: Int) -> CGFloat {
        let perLevel = indentWorldPerLevel()
        if perLevel <= 0.0001 { return 0 }
        let level = levelByRecordIndex[recordIndex] ?? 0
        // 语义：卡片位置只由 level 缩进决定；lane→card 的 gap 通过“泳道线左移”实现（见 draw(_:) laneX）
        return CGFloat(level) * perLevel
    }

    private func contentWorldWidth() -> CGFloat {
        let viewportW = viewportScreenSize().width
        guard viewportW > 0 else { return viewportW }
        let maxLevel = levelByRecordIndex.values.max() ?? 0
        let perLevel = indentWorldPerLevel()
        if perLevel <= 0.0001 { return viewportW }
        // 卡片 content 的宽度不再包含 lane→card gap（gap 由泳道线左移体现，不占用 content 宽度）
        return viewportW + CGFloat(maxLevel) * perLevel
    }
    
    /// 根据 records 原始索引计算其“内容区”中的 rect（非 pinned 情况）
    private func contentRectForRecordIndex(_ recordIndex: Int, in drawingBounds: CGRect, offset: CGFloat) -> CGRect? {
        guard let displayIndex = recordIndexToDisplayIndex[recordIndex],
              displayIndex >= 0,
              displayIndex < displayItems.count,
              displayIndex < displayBaseMinY.count else { return nil }
        guard case .record = displayItems[displayIndex] else { return nil }
        
        // 世界坐标：行的自然 y 不随滚动偏移变化（滚动通过 contentOffset + CTM 平移实现）
        let itemMinY = drawingBounds.minY + displayBaseMinY[displayIndex]
        let dx = indentWorld(for: recordIndex)
        return CGRect(
            x: drawingBounds.minX + 12 + dx,
            y: itemMinY,
            width: drawingBounds.width - 24,
            height: EventEntity.itemHeight
        )
    }
    
    /// 在“内容区 y 坐标”（point.y + contentOffset - drawingBounds.minY）中定位 displayIndex（二分），用于命中测试
    private func displayIndexAtContentY(_ contentY: CGFloat) -> Int? {
        guard !displayBaseMinY.isEmpty else { return nil }
        var lo = 0
        var hi = displayBaseMinY.count - 1
        var best: Int? = nil
        while lo <= hi {
            let mid = (lo + hi) / 2
            if displayBaseMinY[mid] <= contentY {
                best = mid
                lo = mid + 1
            } else {
                hi = mid - 1
            }
        }
        guard let idx = best, idx >= 0, idx < displayItems.count else { return nil }
        let maxY = displayBaseMinY[idx] + displayItemHeight(displayItems[idx])
        return (contentY <= maxY) ? idx : nil
    }
    
    /// 从 Record.time 提取 dayKey（yyyyMMdd）
    private func dayKey(from record: Record) -> String {
        let t = record.time
        guard t.count >= 8 else { return "" }
        return String(t.prefix(8))
    }
    
    /// 将 yyyyMMdd 转为 yyyy-MM-dd
    private func formatDayKey(_ key: String) -> String {
        guard key.count == 8 else { return key }
        let y = key.prefix(4)
        let m = key.dropFirst(4).prefix(2)
        let d = key.suffix(2)
        return "\(y)-\(m)-\(d)"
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
    
    var scrollMultiplier: CGFloat = 1.0  // 滚动倍数（输入到列表移动的比例）
    
    /// 图片圆圈点击回调（传递图片ID）
    // 图片圆圈点击回调：传递所有图片IDs和当前索引
    var onImageCircleTap: (([String], Int) -> Void)?
    var onEditCircleTap: ((Record) -> Void)?
    /// 行矩形点击回调（非圆圈）：用于展开 DetailView
    var onRecordRectTap: ((Int, Record) -> Void)?
    var onCameraChanged: ((EventListCamera) -> Void)?

    /// 外部设置相机（例如 SwiftUI 复位/持久化恢复）
    func setCameraFromExternal(_ camera: EventListCamera, animated: Bool) {
        let targetScale = max(minZoomScale, min(maxZoomScale, camera.scale))
        let anchor = CGPoint(x: bounds.midX, y: bounds.midY)
        // 方案A：viewport 未就绪时不 apply，不 clamp，不回写；等待 layoutSubviews() 回放
        if !isViewportReady() {
            pendingExternalCamera = camera
            Debugger.log(
                "📷 deferExternalCamera(iOS) | reason=viewportNotReady | input scale=\(String(format: "%.4f", camera.scale)) offset=(\(String(format: "%.2f", camera.offset.x)), \(String(format: "%.2f", camera.offset.y))) | targetScale=\(String(format: "%.4f", targetScale)) | customW=\(String(format: "%.1f", (customWidth ?? -1))) boundsW=\(String(format: "%.1f", bounds.width))"
            )
            return
        }
        Debugger.log(
            "📷 setCameraFromExternal(iOS) | animated=\(animated) | input scale=\(String(format: "%.4f", camera.scale)) offset=(\(String(format: "%.2f", camera.offset.x)), \(String(format: "%.2f", camera.offset.y))) | targetScale=\(String(format: "%.4f", targetScale)) | customW=\(String(format: "%.1f", (customWidth ?? -1))) boundsW=\(String(format: "%.1f", bounds.width))"
        )
        stopDeceleration()
        stopZoomAnimation()
        stopOffsetXAnimation()
        if animated {
            // 仅对 scale 做动画；offset 直接应用（避免“中心锚点重算 offset”抢写）
            let anchorWorld = CGPoint(x: camera.offset.x + anchor.x / max(targetScale, 0.0001),
                                      y: camera.offset.y + anchor.y / max(targetScale, 0.0001))
            zoomAnimStartTime = CACurrentMediaTime()
            zoomAnimFromScale = zoomScale
            zoomAnimToScale = targetScale
            zoomAnimAnchorScreen = anchor
            zoomAnimAnchorWorld = anchorWorld
            let link = CADisplayLink(target: self, selector: #selector(stepZoomBounce(_:)))
            link.add(to: .main, forMode: .common)
            zoomDisplayLink = link
        } else {
            zoomScale = targetScale
            contentOffsetX = camera.offset.x
            contentOffset = camera.offset.y
            clampOffsetsToBounds()
            pinnedTopRecordUUIDs = computePinnedTopCandidates()
            pinnedBottomRecordUUIDs = computePinnedBottomCandidates()
            Debugger.log(
                "📷 onCameraChanged(iOS) | source=externalApply(non-animated) | scale=\(String(format: "%.4f", self.camera.scale)) offset=(\(String(format: "%.2f", self.camera.offset.x)), \(String(format: "%.2f", self.camera.offset.y))) | boundsW=\(String(format: "%.1f", bounds.width))"
            )
            onCameraChanged?(self.camera)
            setNeedsDisplay()
        }
    }

    private func applyCamera(_ camera: EventListCamera) {
        // 方案A：viewport 未就绪时不 apply，不 clamp，不回写；等待 layoutSubviews() 回放
        if !isViewportReady() {
            pendingExternalCamera = camera
            Debugger.log(
                "📷 deferApplyCamera(iOS) | reason=viewportNotReady | input scale=\(String(format: "%.4f", camera.scale)) offset=(\(String(format: "%.2f", camera.offset.x)), \(String(format: "%.2f", camera.offset.y))) | customW=\(String(format: "%.1f", (customWidth ?? -1))) boundsW=\(String(format: "%.1f", bounds.width))"
            )
            return
        }

        stopOffsetXAnimation()

        let clampedScale = max(minZoomScale, min(maxZoomScale, camera.scale))
        Debugger.log(
            "📷 applyCamera(iOS) | input scale=\(String(format: "%.4f", camera.scale)) offset=(\(String(format: "%.2f", camera.offset.x)), \(String(format: "%.2f", camera.offset.y))) | clampedScale=\(String(format: "%.4f", clampedScale)) | customW=\(String(format: "%.1f", (customWidth ?? -1))) boundsW=\(String(format: "%.1f", bounds.width))"
        )
        zoomScale = max(0.0001, clampedScale)
        contentOffsetX = camera.offset.x
        contentOffset = camera.offset.y
        clampOffsetsToBounds()
        pinnedTopRecordUUIDs = computePinnedTopCandidates()
        pinnedBottomRecordUUIDs = computePinnedBottomCandidates()
        Debugger.log(
            "📷 onCameraChanged(iOS) | source=applyCamera | scale=\(String(format: "%.4f", self.camera.scale)) offset=(\(String(format: "%.2f", self.camera.offset.x)), \(String(format: "%.2f", self.camera.offset.y))) | boundsW=\(String(format: "%.1f", bounds.width))"
        )
        onCameraChanged?(self.camera)
        setNeedsDisplay()
    }
    
    // 滚动偏移量（向上滚动时增加）
    var contentOffset: CGFloat = 0 {
        didSet {
            // 世界坐标滚动边界：maxOffset = totalHeightWorld - viewportWorldHeight
            let maxOffset = max(0, calculateTotalHeight() - viewportWorldSize().height)
            contentOffset = max(0, min(contentOffset, maxOffset))
            // 滚动期间动态更新顶部/底部堆叠集合
            pinnedTopRecordUUIDs = computePinnedTopCandidates()
            pinnedBottomRecordUUIDs = computePinnedBottomCandidates()
            setNeedsDisplay()
            // 仅在非主动滚动（没有 ScrollResponder）时输出单行偏移日志
            if !hasActiveScrollResponder && !isDecelerating {
                Debugger.log("📱 偏移更新 | offset=\(String(format: "%.1f", contentOffset)) / max=\(String(format: "%.1f", maxOffset))")
            }
        }
    }
    
    /// Touch 响应者字典：管理每个触摸点的响应者
    private var touchResponders: [UITouch: TouchResponder] = [:]

    /// 圆圈触摸的连线状态
    private var circleLineStates: [UITouch: CircleLineState] = [:]

    /// 检查当前是否存在可滚动的响应者
    private var hasActiveScrollResponder: Bool {
        touchResponders.values.contains { $0 is ScrollResponder }
    }
    
    /// 检测点击位置是否在某个绿色圆圈上
    private func checkCircleTap(at point: CGPoint) -> Int? {
        if eventListDecorVisibility(zoomScale: featureZoomScale) <= eventListDecorVisibilityEpsilon { return nil }
        let drawingWidth = customWidth ?? bounds.width
        let listH = viewportScreenSize().height
        let drawingBounds = CGRect(x: 0, y: 0, width: drawingWidth, height: listH)
        let worldPoint = screenToWorld(point)
        
        // 优先检测：若存在顶部/底部堆叠或单锚并贴边，使用固定 rect 的绿圈命中
        do {
            let circleRadius: CGFloat = 12
            if !pinnedTopRecordUUIDs.isEmpty {
                for (stackIdx, uuid) in pinnedTopRecordUUIDs.enumerated() {
                    guard let aIndex = resolveIndex(uuid) else { continue }
                    let pinnedRect = anchoredPinnedRect(in: drawingBounds, recordIndex: aIndex, stackOffset: stackIdx)
                    let circleCenterX = pinnedRect.maxX - circleRadius - 8
                    let circleCenterY = pinnedRect.midY
                    let dx = worldPoint.x - circleCenterX
                    let dy = worldPoint.y - circleCenterY
                    if (dx*dx + dy*dy) <= circleRadius*circleRadius { return aIndex }
                }
            }
            if !pinnedBottomRecordUUIDs.isEmpty {
                for (stackIdx, uuid) in pinnedBottomRecordUUIDs.enumerated() {
                    guard let aIndex = resolveIndex(uuid) else { continue }
                    let pinnedRect = anchoredPinnedRectBottom(in: drawingBounds, recordIndex: aIndex, stackOffset: stackIdx)
                    let circleCenterX = pinnedRect.maxX - circleRadius - 8
                    let circleCenterY = pinnedRect.midY
                    let dx = worldPoint.x - circleCenterX
                    let dy = worldPoint.y - circleCenterY
                    if (dx*dx + dy*dy) <= circleRadius*circleRadius { return aIndex }
                }
            }
            if let uuid = anchoredRecordUUID, anchoredEdge != .none, let aIndex = resolveIndex(uuid) {
                let pinnedRect = anchoredPinnedRect(in: drawingBounds, recordIndex: aIndex)
                let circleCenterX = pinnedRect.maxX - circleRadius - 8
                let circleCenterY = pinnedRect.midY
                let dx = worldPoint.x - circleCenterX
                let dy = worldPoint.y - circleCenterY
                if (dx*dx + dy*dy) <= circleRadius*circleRadius { return aIndex }
            }
        }

        let circleRadius: CGFloat = 12  // 与绘制时的半径保持一致
        let contentY = worldPoint.y - drawingBounds.minY
        guard let displayIndex = displayIndexAtContentY(contentY),
              displayIndex < displayItems.count,
              displayIndex < displayBaseMinY.count else { return nil }
        guard case .record(let recordIndex) = displayItems[displayIndex] else { return nil }
        
        // 如果该项处于顶部/底部堆叠或单锚固定状态，则已在上面检测，避免重复
        guard let recordUUID = uuidForIndex(recordIndex) else { return nil }
        if pinnedTopRecordUUIDs.contains(recordUUID)
            || pinnedBottomRecordUUIDs.contains(recordUUID)
            || (anchoredRecordUUID == recordUUID && anchoredEdge != .none) {
            return nil
        }
        
        guard let itemRect = contentRectForRecordIndex(recordIndex, in: drawingBounds, offset: contentOffset) else { return nil }
        
        // 计算圆圈中心位置
        let circleCenterX = itemRect.maxX - circleRadius - 8
        let circleCenterY = itemRect.midY
        
        let dx = worldPoint.x - circleCenterX
        let dy = worldPoint.y - circleCenterY
        return (dx*dx + dy*dy) <= circleRadius*circleRadius ? recordIndex : nil
    }

    /// 检测点击位置是否在某个红色圆圈上
    private func checkRedCircleTap(at point: CGPoint) -> Int? {
        if eventListDecorVisibility(zoomScale: featureZoomScale) <= eventListDecorVisibilityEpsilon { return nil }
        let drawingWidth = customWidth ?? bounds.width
        let listH = viewportScreenSize().height
        let drawingBounds = CGRect(x: 0, y: 0, width: drawingWidth, height: listH)
        let worldPoint = screenToWorld(point)

        // 优先检测：若存在顶部/底部堆叠或单锚并贴边，使用固定 rect 的红圈命中
        do {
            let circleRadius: CGFloat = 12
            let spacing: CGFloat = 8
            if !pinnedTopRecordUUIDs.isEmpty {
                for (stackIdx, uuid) in pinnedTopRecordUUIDs.enumerated() {
                    guard let aIndex = resolveIndex(uuid) else { continue }
                    let pinnedRect = anchoredPinnedRect(in: drawingBounds, recordIndex: aIndex, stackOffset: stackIdx)
                    let greenCenterX = pinnedRect.maxX - circleRadius - 8
                    let greenCenterY = pinnedRect.midY
                    let redCenterX = greenCenterX - (2 * circleRadius + spacing)
                    let redCenterY = greenCenterY
                    let dx = worldPoint.x - redCenterX
                    let dy = worldPoint.y - redCenterY
                    if (dx*dx + dy*dy) <= circleRadius*circleRadius { return aIndex }
                }
            }
            if !pinnedBottomRecordUUIDs.isEmpty {
                for (stackIdx, uuid) in pinnedBottomRecordUUIDs.enumerated() {
                    guard let aIndex = resolveIndex(uuid) else { continue }
                    let pinnedRect = anchoredPinnedRectBottom(in: drawingBounds, recordIndex: aIndex, stackOffset: stackIdx)
                    let greenCenterX = pinnedRect.maxX - circleRadius - 8
                    let greenCenterY = pinnedRect.midY
                    let redCenterX = greenCenterX - (2 * circleRadius + spacing)
                    let redCenterY = greenCenterY
                    let dx = worldPoint.x - redCenterX
                    let dy = worldPoint.y - redCenterY
                    if (dx*dx + dy*dy) <= circleRadius*circleRadius { return aIndex }
                }
            }
            if let uuid = anchoredRecordUUID, anchoredEdge != .none, let aIndex = resolveIndex(uuid) {
                let pinnedRect = anchoredPinnedRect(in: drawingBounds, recordIndex: aIndex)
                let greenCenterX = pinnedRect.maxX - circleRadius - 8
                let greenCenterY = pinnedRect.midY
                let redCenterX = greenCenterX - (2 * circleRadius + spacing)
                let redCenterY = greenCenterY
                let dx = worldPoint.x - redCenterX
                let dy = worldPoint.y - redCenterY
                if (dx*dx + dy*dy) <= circleRadius*circleRadius { return aIndex }
            }
        }

        let circleRadius: CGFloat = 12  // 红圈半径与绿圈一致
        let spacing: CGFloat = 8        // 红圈与绿圈之间的间距
        let contentY = worldPoint.y - drawingBounds.minY
        guard let displayIndex = displayIndexAtContentY(contentY),
              displayIndex < displayItems.count,
              displayIndex < displayBaseMinY.count else { return nil }
        guard case .record(let recordIndex) = displayItems[displayIndex] else { return nil }
        
        // 如果该项处于顶部/底部堆叠或单锚固定状态，则已在上面检测，避免重复
        guard let recordUUID = uuidForIndex(recordIndex) else { return nil }
        if pinnedTopRecordUUIDs.contains(recordUUID)
            || pinnedBottomRecordUUIDs.contains(recordUUID)
            || (anchoredRecordUUID == recordUUID && anchoredEdge != .none) {
            return nil
        }
        
        guard let itemRect = contentRectForRecordIndex(recordIndex, in: drawingBounds, offset: contentOffset) else { return nil }
        
        let greenCenterX = itemRect.maxX - circleRadius - 8
        let greenCenterY = itemRect.midY
        let redCenterX = greenCenterX - (2 * circleRadius + spacing)
        let redCenterY = greenCenterY
        
        let dx = worldPoint.x - redCenterX
        let dy = worldPoint.y - redCenterY
        return (dx*dx + dy*dy) <= circleRadius*circleRadius ? recordIndex : nil
    }
    
    /// 检测点击位置是否在某个橙色圆圈上（编辑）
    private func checkEditCircleTap(at point: CGPoint) -> Int? {
        if eventListDecorVisibility(zoomScale: featureZoomScale) <= eventListDecorVisibilityEpsilon { return nil }
        let drawingWidth = customWidth ?? bounds.width
        let listH = viewportScreenSize().height
        let drawingBounds = CGRect(x: 0, y: 0, width: drawingWidth, height: listH)
        let worldPoint = screenToWorld(point)
        
        do {
            let circleRadius: CGFloat = 12
            let spacing: CGFloat = 8
            if !pinnedTopRecordUUIDs.isEmpty {
                for (stackIdx, uuid) in pinnedTopRecordUUIDs.enumerated() {
                    guard let aIndex = resolveIndex(uuid) else { continue }
                    let pinnedRect = anchoredPinnedRect(in: drawingBounds, recordIndex: aIndex, stackOffset: stackIdx)
                    let greenCenterX = pinnedRect.maxX - circleRadius - 8
                    let greenCenterY = pinnedRect.midY
                    let redCenterX = greenCenterX - (2 * circleRadius + spacing)
                    let orangeCenterX = redCenterX - (2 * circleRadius + spacing)
                    let dx = worldPoint.x - orangeCenterX
                    let dy = worldPoint.y - greenCenterY
                    if (dx*dx + dy*dy) <= circleRadius*circleRadius { return aIndex }
                }
            }
            if !pinnedBottomRecordUUIDs.isEmpty {
                for (stackIdx, uuid) in pinnedBottomRecordUUIDs.enumerated() {
                    guard let aIndex = resolveIndex(uuid) else { continue }
                    let pinnedRect = anchoredPinnedRectBottom(in: drawingBounds, recordIndex: aIndex, stackOffset: stackIdx)
                    let greenCenterX = pinnedRect.maxX - circleRadius - 8
                    let greenCenterY = pinnedRect.midY
                    let redCenterX = greenCenterX - (2 * circleRadius + spacing)
                    let orangeCenterX = redCenterX - (2 * circleRadius + spacing)
                    let dx = worldPoint.x - orangeCenterX
                    let dy = worldPoint.y - greenCenterY
                    if (dx*dx + dy*dy) <= circleRadius*circleRadius { return aIndex }
                }
            }
            if let uuid = anchoredRecordUUID, anchoredEdge != .none, let aIndex = resolveIndex(uuid) {
                let pinnedRect = anchoredPinnedRect(in: drawingBounds, recordIndex: aIndex)
                let greenCenterX = pinnedRect.maxX - circleRadius - 8
                let greenCenterY = pinnedRect.midY
                let redCenterX = greenCenterX - (2 * circleRadius + spacing)
                let orangeCenterX = redCenterX - (2 * circleRadius + spacing)
                let dx = worldPoint.x - orangeCenterX
                let dy = worldPoint.y - greenCenterY
                if (dx*dx + dy*dy) <= circleRadius*circleRadius { return aIndex }
            }
        }
        
        let circleRadius: CGFloat = 12
        let spacing: CGFloat = 8
        let contentY = worldPoint.y - drawingBounds.minY
        guard let displayIndex = displayIndexAtContentY(contentY),
              displayIndex < displayItems.count,
              displayIndex < displayBaseMinY.count else { return nil }
        guard case .record(let recordIndex) = displayItems[displayIndex] else { return nil }
        
        guard let recordUUID2 = uuidForIndex(recordIndex) else { return nil }
        if pinnedTopRecordUUIDs.contains(recordUUID2)
            || pinnedBottomRecordUUIDs.contains(recordUUID2)
            || (anchoredRecordUUID == recordUUID2 && anchoredEdge != .none) {
            return nil
        }
        
        guard let itemRect = contentRectForRecordIndex(recordIndex, in: drawingBounds, offset: contentOffset) else { return nil }
        
        let greenCenterX = itemRect.maxX - circleRadius - 8
        let greenCenterY = itemRect.midY
        let redCenterX = greenCenterX - (2 * circleRadius + spacing)
        let orangeCenterX = redCenterX - (2 * circleRadius + spacing)
        
        let dx = worldPoint.x - orangeCenterX
        let dy = worldPoint.y - greenCenterY
        return (dx*dx + dy*dy) <= circleRadius*circleRadius ? recordIndex : nil
    }
    
    /// 检测点击位置是否在某个蓝色圆圈上（用于图片预览）
    /// - Returns: record索引，如果点击到蓝色圆圈
    private func checkBlueCircleTap(at point: CGPoint) -> Int? {
        if eventListDecorVisibility(zoomScale: featureZoomScale) <= eventListDecorVisibilityEpsilon { return nil }
        let drawingWidth = customWidth ?? bounds.width
        let listH = viewportScreenSize().height
        let drawingBounds = CGRect(x: 0, y: 0, width: drawingWidth, height: listH)
        let worldPoint = screenToWorld(point)

        // 优先检测：若存在顶部/底部堆叠或单锚并贴边，使用固定 rect 的蓝圈命中
        do {
            let circleRadius: CGFloat = 12
            let spacing: CGFloat = 8
            if !pinnedTopRecordUUIDs.isEmpty {
                for (stackIdx, uuid) in pinnedTopRecordUUIDs.enumerated() {
                    guard let aIndex = resolveIndex(uuid) else { continue }
                    let record = records[aIndex]
                    // 只有有“图片附件”的记录才有蓝色圆圈（历史语义保持不变；视频附件暂不在 EventList 蓝圈中体现）
                    let attachments = record.imageAttachmentIDs
                    guard !attachments.isEmpty else { continue }
                    
                    let pinnedRect = anchoredPinnedRect(in: drawingBounds, recordIndex: aIndex, stackOffset: stackIdx)
                    let greenCenterX = pinnedRect.maxX - circleRadius - 8
                    let greenCenterY = pinnedRect.midY
                    let redCenterX = greenCenterX - (2 * circleRadius + spacing)
                    let orangeCenterX = redCenterX - (2 * circleRadius + spacing)
                    let blueCenterX = orangeCenterX - (2 * circleRadius + spacing)
                    let dx = worldPoint.x - blueCenterX
                    let dy = worldPoint.y - greenCenterY
                    if (dx*dx + dy*dy) <= circleRadius*circleRadius { return aIndex }
                }
            }
            if !pinnedBottomRecordUUIDs.isEmpty {
                for (stackIdx, uuid) in pinnedBottomRecordUUIDs.enumerated() {
                    guard let aIndex = resolveIndex(uuid) else { continue }
                    let record = records[aIndex]
                    let attachments = record.imageAttachmentIDs
                    guard !attachments.isEmpty else { continue }
                    
                    let pinnedRect = anchoredPinnedRectBottom(in: drawingBounds, recordIndex: aIndex, stackOffset: stackIdx)
                    let greenCenterX = pinnedRect.maxX - circleRadius - 8
                    let greenCenterY = pinnedRect.midY
                    let redCenterX = greenCenterX - (2 * circleRadius + spacing)
                    let orangeCenterX = redCenterX - (2 * circleRadius + spacing)
                    let blueCenterX = orangeCenterX - (2 * circleRadius + spacing)
                    let dx = worldPoint.x - blueCenterX
                    let dy = worldPoint.y - greenCenterY
                    if (dx*dx + dy*dy) <= circleRadius*circleRadius { return aIndex }
                }
            }
            if let uuid = anchoredRecordUUID, anchoredEdge != .none, let aIndex = resolveIndex(uuid) {
                let record = records[aIndex]
                let attachments = record.imageAttachmentIDs
                guard !attachments.isEmpty else { return nil }
                
                let pinnedRect = anchoredPinnedRect(in: drawingBounds, recordIndex: aIndex)
                let greenCenterX = pinnedRect.maxX - circleRadius - 8
                let greenCenterY = pinnedRect.midY
                let redCenterX = greenCenterX - (2 * circleRadius + spacing)
                let orangeCenterX = redCenterX - (2 * circleRadius + spacing)
                let blueCenterX = orangeCenterX - (2 * circleRadius + spacing)
                let dx = worldPoint.x - blueCenterX
                let dy = worldPoint.y - greenCenterY
                if (dx*dx + dy*dy) <= circleRadius*circleRadius { return aIndex }
            }
        }

        let circleRadius: CGFloat = 12
        let spacing: CGFloat = 8
        let contentY = worldPoint.y - drawingBounds.minY
        guard let displayIndex = displayIndexAtContentY(contentY),
              displayIndex < displayItems.count,
              displayIndex < displayBaseMinY.count else { return nil }
        guard case .record(let recordIndex) = displayItems[displayIndex] else { return nil }
        
        guard let recordUUID = uuidForIndex(recordIndex) else { return nil }
        if pinnedTopRecordUUIDs.contains(recordUUID)
            || pinnedBottomRecordUUIDs.contains(recordUUID)
            || (anchoredRecordUUID == recordUUID && anchoredEdge != .none) {
            return nil
        }
        
        let record = records[recordIndex]
        let attachments = record.imageAttachmentIDs
        guard !attachments.isEmpty else { return nil }
        _ = attachments // 仅用于判空；实际打开预览由外部回调处理
        
        guard let itemRect = contentRectForRecordIndex(recordIndex, in: drawingBounds, offset: contentOffset) else { return nil }
        
        let greenCenterX = itemRect.maxX - circleRadius - 8
        let greenCenterY = itemRect.midY
        let redCenterX = greenCenterX - (2 * circleRadius + spacing)
        let orangeCenterX = redCenterX - (2 * circleRadius + spacing)
        let blueCenterX = orangeCenterX - (2 * circleRadius + spacing)
        
        let dx = worldPoint.x - blueCenterX
        let dy = worldPoint.y - greenCenterY
        return (dx*dx + dy*dy) <= circleRadius*circleRadius ? recordIndex : nil
    }

    /// 根据当前状态（优先连线，其次被选中）刷新锚定行
    // MARK: - Anchor Stack Helpers
    private func pushSelected(_ uuid: String) {
        // 允许多选：追加该 uuid 的 selected 层
        anchorStack.append(AnchorLayer(type: .selected, uuid: uuid))
        updateAnchoringFromStack(reason: "选中入栈(多选)")
    }
    private func popSelected(_ uuid: String) {
        // 允许多选：移除该 uuid 对应的所有 selected 层
        let before = anchorStack
        anchorStack.removeAll { $0.type == .selected && $0.uuid == uuid }
        if before.count != anchorStack.count {
            logAnchorStack(tag: "选中出栈(多选)")
            updateAnchoringFromStack(reason: "选中出栈(多选)")
        }
    }
    private func pushLinking(_ uuid: String) {
        // 连线层可能与 selected 同 uuid；直接追加
        anchorStack.append(AnchorLayer(type: .linking, uuid: uuid))
        updateAnchoringFromStack(reason: "连线入栈")
    }
    private func popLinking(_ uuid: String) {
        let before = anchorStack
        // 移除最顶层的 linking 层（从后往前找第一个 linking 对应 uuid）
        if let lastIdx = anchorStack.lastIndex(where: { $0.type == .linking && $0.uuid == uuid }) {
            anchorStack.remove(at: lastIdx)
        }
        if before.count != anchorStack.count {
            logAnchorStack(tag: "连线出栈")
            updateAnchoringFromStack(reason: "连线出栈")
        }
    }
    /// 调试：打印当前锚定栈内容（自底向顶）
    private func logAnchorStack(tag: String) {
        if anchorStack.isEmpty {
            Debugger.log("🧱 [锚定栈] \(tag): <empty>")
            return
        }
        let items = anchorStack.enumerated().map { (i, layer) -> String in
            let t = (layer.type == .linking) ? "linking" : "selected"
            return "#\(i): (\(t), uuid=\(String(layer.uuid.prefix(8)))…)"
        }.joined(separator: " | ")
        Debugger.log("🧱 [锚定栈] \(tag): \(items)")
    }
    private func updateAnchoringFromStack(reason: String) {
        let prevUUID = anchoredRecordUUID
        let prevEdge = anchoredEdge

        // 根据栈从底到顶去重提取索引，最后一个为最高优先级
        var orderedByPriority: [String] = []
        for layer in anchorStack {
            if !orderedByPriority.contains(layer.uuid) {
                orderedByPriority.append(layer.uuid)
            }
        }
        if let topUUID = orderedByPriority.last {
            anchoredRecordUUID = topUUID
            if prevUUID == topUUID {
                anchoredEdge = prevEdge
                Debugger.log("📌 锚定保持 uuid=\(String(topUUID.prefix(8)))… edge=\(anchoredEdge == .none ? "none" : (anchoredEdge == .top ? "top" : "bottom")) 原因: \(reason)")
            } else {
                anchoredEdge = .none
                Debugger.log("📌 锚定切换 uuid=\(String(topUUID.prefix(8)))… edge=none 原因: \(reason)")
            }
        } else {
            anchoredRecordUUID = nil
            anchoredEdge = .none
            Debugger.log("📌 锚定清除 (栈空) 原因: \(reason)")
        }

        // 计算顶部/底部堆叠集合
        pinnedTopRecordUUIDs = computePinnedTopCandidates()
        pinnedBottomRecordUUIDs = computePinnedBottomCandidates()
        setNeedsDisplay()
    }

    /// 计算应当堆叠在顶部的索引（多选，按到达顺序 + 动态边界）
    /// 原则：使用“顶部内边距 + 已堆叠高度”作为动态阈值，一旦某行的自然 top
    /// 越过该阈值，就立即进入堆叠；从而保证“越过已堆叠行的下边缘即可悬浮”。
    private func computePinnedTopCandidates() -> [String] {
        guard !selectedRecordUUIDs.isEmpty else { return [] }
        let drawingBounds = CGRect(x: 0, y: 0, width: customWidth ?? bounds.width, height: viewportScreenSize().height)
        // 世界坐标阈值：顶部悬停边界改为“顶部栏目底部 + 额外间距”
        let topY = topPinnedBaseYWorld(offset: contentOffset)
        let stride = EventEntity.itemHeight + EventEntity.itemSpacing
        
        // 收集候选并按实际 position.top 升序排序（越靠上越先处理）
        let candidates: [(uuid: String, idx: Int, minY: CGFloat)] = selectedRecordUUIDs.compactMap { uuid in
            guard let idx = resolveIndex(uuid) else { return nil }
            guard let rect = contentRectForRecordIndex(idx, in: drawingBounds, offset: contentOffset) else { return nil }
            return (uuid: uuid, idx: idx, minY: rect.minY)
        }.sorted { lhs, rhs in
            if lhs.minY == rhs.minY { return lhs.idx < rhs.idx }
            return lhs.minY < rhs.minY
        }
        if candidates.isEmpty { return [] }
        
        var result: [String] = []
        for candidate in candidates {
            let dynamicThreshold = topY + CGFloat(result.count) * stride
            if candidate.minY <= dynamicThreshold {
                result.append(candidate.uuid)
            }
        }
        return result
    }
    
    /// 计算应当堆叠在底部的索引（多选，按到达顺序 + 动态边界）
    /// 原则：使用“底部内边距减去已堆叠高度”作为动态阈值，一旦某行的自然 bottom
    /// 越过该阈值，就立即进入堆叠；实现“越过已堆叠行的上边缘即可悬浮”。
    private func computePinnedBottomCandidates() -> [String] {
        guard !selectedRecordUUIDs.isEmpty else { return [] }
        let drawingBounds = CGRect(x: 0, y: 0, width: customWidth ?? bounds.width, height: viewportScreenSize().height)
        // 世界坐标阈值：底部内边距在世界中固定为 contentOffset + viewportWorldHeight - edgePadding
        let bottomY = contentOffset + viewportWorldSize().height - edgePadding
        let stride = EventEntity.itemHeight + EventEntity.itemSpacing
        
        let candidates: [(uuid: String, idx: Int, maxY: CGFloat)] = selectedRecordUUIDs.compactMap { uuid in
            guard let idx = resolveIndex(uuid) else { return nil }
            guard let rect = contentRectForRecordIndex(idx, in: drawingBounds, offset: contentOffset) else { return nil }
            return (uuid: uuid, idx: idx, maxY: rect.maxY)
        }.sorted { lhs, rhs in
            if lhs.maxY == rhs.maxY { return lhs.idx > rhs.idx } // 靠后的记录优先保持稳定
            return lhs.maxY > rhs.maxY
        }
        if candidates.isEmpty { return [] }
        
        var result: [String] = []
        for candidate in candidates {
            let dynamicThreshold = bottomY - CGFloat(result.count) * stride
            if candidate.maxY >= dynamicThreshold {
                result.append(candidate.uuid)
            }
        }
        return result
    }

    /// 创建或更新连线状态
    private func createLineState(for touch: UITouch, circleRecordUUID: String, point: CGPoint) {
        circleLineStates[touch] = CircleLineState(circleRecordUUID: circleRecordUUID, touchPoint: screenToWorld(point), lastHapticTargetUUID: nil)
        setNeedsDisplay()
    }

    private func updateLineState(for touch: UITouch, point: CGPoint) {
        guard var state = circleLineStates[touch] else { return }
        state.touchPoint = screenToWorld(point)

        // 检测是否进入了某一行的绿色圆圈区域（不包含源行）
        if let enteredIndex = circleIndexAt(worldPoint: state.touchPoint),
           let enteredUUID = uuidForIndex(enteredIndex),
           enteredUUID != state.circleRecordUUID
        {
            if state.lastHapticTargetUUID != enteredUUID {
                // 首次进入该目标圆圈，触发触感反馈
                let generator = UIImpactFeedbackGenerator(style: .medium)
                generator.prepare()
                generator.impactOccurred()
                state.lastHapticTargetUUID = enteredUUID
                // Debug 日志
                Debugger.log("📳 触感反馈：进入圆圈 uuid=\(String(enteredUUID.prefix(8)))…")
            }
        } else {
            // 离开所有目标圆圈时，清空记录，便于下次再次进入可触发
            state.lastHapticTargetUUID = nil
        }

        circleLineStates[touch] = state
        setNeedsDisplay()
    }

    private func removeLineState(for touch: UITouch) {
        guard circleLineStates.removeValue(forKey: touch) != nil else { return }
        setNeedsDisplay()
    }

    /// 根据触点位置计算其当前所在的行索引（records 原始索引）
    /// - Parameter point: 触点在本视图坐标系中的位置
    /// - Returns: 命中的行索引；未命中则为 nil
    fileprivate func indexAt(point: CGPoint) -> Int? {
        indexAt(worldPoint: screenToWorld(point))
    }

    /// 世界坐标版本：用于缩放场景下的严格几何命中
    private func indexAt(worldPoint: CGPoint) -> Int? {
        let drawingWidth = customWidth ?? bounds.width
        let listH = viewportScreenSize().height
        let drawingBounds = CGRect(x: 0, y: 0, width: drawingWidth, height: listH)
        // 顶部堆叠命中优先
        if !pinnedTopRecordUUIDs.isEmpty {
            for (stackIdx, uuid) in pinnedTopRecordUUIDs.enumerated() {
                guard let idx = resolveIndex(uuid) else { continue }
                let itemRect = anchoredPinnedRect(in: drawingBounds, recordIndex: idx, stackOffset: stackIdx)
                if itemRect.contains(worldPoint) { return idx }
            }
        }
        // 底部堆叠命中
        if !pinnedBottomRecordUUIDs.isEmpty {
            for (stackIdx, uuid) in pinnedBottomRecordUUIDs.enumerated() {
                guard let idx = resolveIndex(uuid) else { continue }
                let itemRect = anchoredPinnedRectBottom(in: drawingBounds, recordIndex: idx, stackOffset: stackIdx)
                if itemRect.contains(worldPoint) { return idx }
            }
        }

        let contentY = worldPoint.y - drawingBounds.minY
        guard let displayIndex = displayIndexAtContentY(contentY),
              displayIndex < displayItems.count else { return nil }
        if case .record(let recordIndex) = displayItems[displayIndex] {
            return recordIndex
        }
        return nil
    }

    /// 计算圆圈中心位置，用于绘制连线
    private func circleCenter(for index: Int, in drawingBounds: CGRect) -> CGPoint? {
        if eventListDecorVisibility(zoomScale: featureZoomScale) <= eventListDecorVisibilityEpsilon { return nil }
        guard index >= 0 && index < records.count else { return nil }
        guard let u = uuidForIndex(index) else { return nil }
        // 顶部堆叠位置优先
        if let stackPos = pinnedTopRecordUUIDs.firstIndex(of: u) {
            let pinnedRect = anchoredPinnedRect(in: drawingBounds, recordIndex: index, stackOffset: stackPos)
            let circleRadius: CGFloat = 12
            let circleCenterX = pinnedRect.maxX - circleRadius - 8
            let circleCenterY = pinnedRect.midY
            return CGPoint(x: circleCenterX, y: circleCenterY)
        }
        // 底部堆叠位置
        if let stackPosB = pinnedBottomRecordUUIDs.firstIndex(of: u) {
            let pinnedRect = anchoredPinnedRectBottom(in: drawingBounds, recordIndex: index, stackOffset: stackPosB)
            let circleRadius: CGFloat = 12
            let circleCenterX = pinnedRect.maxX - circleRadius - 8
            let circleCenterY = pinnedRect.midY
            return CGPoint(x: circleCenterX, y: circleCenterY)
        }
        // 兼容：单锚贴边
        if anchoredRecordUUID == u, anchoredEdge != .none {
            let pinnedRect = anchoredPinnedRect(in: drawingBounds, recordIndex: index)
            let circleRadius: CGFloat = 12
            let circleCenterX = pinnedRect.maxX - circleRadius - 8
            let circleCenterY = pinnedRect.midY
            return CGPoint(x: circleCenterX, y: circleCenterY)
        }

        // Default (non-anchored) position following contentOffset（考虑日期 header 行）
        guard let itemRect = contentRectForRecordIndex(index, in: drawingBounds, offset: contentOffset) else { return nil }
        let circleRadius: CGFloat = 12
        let circleCenterX = itemRect.maxX - circleRadius - 8
        let circleCenterY = itemRect.midY
        return CGPoint(x: circleCenterX, y: circleCenterY)
    }

    /// 计算触点是否落入某一行的绿色圆圈区域，返回该行原始索引
    /// - Parameter point: 触点位置（视图坐标系）
    /// - Returns: 命中的行索引（records 原始索引）；否则为 nil
    private func circleIndexAt(point: CGPoint) -> Int? {
        circleIndexAt(worldPoint: screenToWorld(point))
    }

    /// 世界坐标版本：用于缩放场景下的严格几何命中
    private func circleIndexAt(worldPoint: CGPoint) -> Int? {
        let drawingWidth = customWidth ?? bounds.width
        let listH = viewportScreenSize().height
        let drawingBounds = CGRect(x: 0, y: 0, width: drawingWidth, height: listH)

        let circleRadius: CGFloat = 12

        // 1) 顶部堆叠优先检测
        if !pinnedTopRecordUUIDs.isEmpty {
            for (stackIdx, uuid) in pinnedTopRecordUUIDs.enumerated() {
                guard let aIndex = resolveIndex(uuid) else { continue }
                let pinnedRect = anchoredPinnedRect(in: drawingBounds, recordIndex: aIndex, stackOffset: stackIdx)
                let center = CGPoint(x: pinnedRect.maxX - circleRadius - 8, y: pinnedRect.midY)
                let dx = worldPoint.x - center.x
                let dy = worldPoint.y - center.y
                if (dx*dx + dy*dy) <= circleRadius*circleRadius { return aIndex }
            }
        }
        // 2) 底部堆叠检测
        if !pinnedBottomRecordUUIDs.isEmpty {
            for (stackIdx, uuid) in pinnedBottomRecordUUIDs.enumerated() {
                guard let aIndex = resolveIndex(uuid) else { continue }
                let pinnedRect = anchoredPinnedRectBottom(in: drawingBounds, recordIndex: aIndex, stackOffset: stackIdx)
                let center = CGPoint(x: pinnedRect.maxX - circleRadius - 8, y: pinnedRect.midY)
                let dx = worldPoint.x - center.x
                let dy = worldPoint.y - center.y
                if (dx*dx + dy*dy) <= circleRadius*circleRadius { return aIndex }
            }
        }
        // 3) 单锚贴边
        if let uuid = anchoredRecordUUID, anchoredEdge != .none, let aIndex = resolveIndex(uuid) {
            let pinnedRect = anchoredPinnedRect(in: drawingBounds, recordIndex: aIndex)
            let center = CGPoint(x: pinnedRect.maxX - circleRadius - 8, y: pinnedRect.midY)
            let dx = worldPoint.x - center.x
            let dy = worldPoint.y - center.y
            if (dx*dx + dy*dy) <= circleRadius*circleRadius { return aIndex }
        }

        // 4) 常规（非固定）位置的圆圈命中检测（考虑日期 header 行）
        let contentY = worldPoint.y - drawingBounds.minY
        guard let displayIndex = displayIndexAtContentY(contentY),
              displayIndex < displayItems.count else { return nil }
        guard case .record(let recordIndex) = displayItems[displayIndex] else { return nil }
        
        guard let recordUUID = uuidForIndex(recordIndex) else { return nil }
        if pinnedTopRecordUUIDs.contains(recordUUID)
            || pinnedBottomRecordUUIDs.contains(recordUUID)
            || (anchoredRecordUUID == recordUUID && anchoredEdge != .none) {
            return nil
        }
        
        guard let itemRect = contentRectForRecordIndex(recordIndex, in: drawingBounds, offset: contentOffset) else { return nil }
        let center = CGPoint(x: itemRect.maxX - circleRadius - 8, y: itemRect.midY)
        let dx = worldPoint.x - center.x
        let dy = worldPoint.y - center.y
        return (dx*dx + dy*dy) <= circleRadius*circleRadius ? recordIndex : nil
    }
    
    // MARK: - 触摸事件处理
    
    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        // 任何新触摸开始都立即停止惯性，避免“惯性+手指接管”叠加
        stopDeceleration()
        
        // HUD 命中优先（CanvasUI 方案A：按下高亮；抬手触发；滑出取消；dropdown overlay 同规则）
        class HudTapResponder: TouchResponder {
            func handleMove(touch: UITouch, in view: UIView) {}
            func handleEnd(touch: UITouch) {}
        }
        class DisabledDuringUnlockTweenResponder: TouchResponder {
            func handleMove(touch: UITouch, in view: UIView) {}
            func handleEnd(touch: UITouch) {}
        }
        for touch in touches {
            let p = touch.location(in: self)
            if dispatchCanvasHudPointer(id: touch.hashValue, phase: .began, location: p) {
                touchResponders[touch] = HudTapResponder()
                setNeedsDisplay()
            }
        }

        // 为每个触摸点分配响应者
        for touch in touches {
            let touchLocation = touch.location(in: self)
            latestTouchPositions[touch] = touchLocation
            
            // 若该 touch 已被 HUD 吞掉，跳过后续命中逻辑
            if touchResponders[touch] != nil { continue }
            
            // 分区：列表命中仅在“列表视口”内（栏目区域不参与列表交互）
            if touchLocation.y < listViewportTopYScreen() { continue }

            // 解锁过渡期：禁用列表内容区交互（吞掉触点，避免触发滚动/圆圈/连线等）
            if isListGesturesDisabledDuringUnlockTween {
                touchResponders[touch] = DisabledDuringUnlockTweenResponder()
                continue
            }
            
            // 最优先检测蓝色圆圈（图片预览）
            if let blueIndex = checkBlueCircleTap(at: touchLocation) {
                // 明确打印：蓝色圆圈被点击
                Debugger.log("🔵 [蓝圈点击] 行: #\(blueIndex)")
                let record = records[blueIndex]
                let attachments = record.imageAttachmentIDs
                if !attachments.isEmpty {
                    Debugger.success("🔵 [蓝圈点击] 触发图片预览: \(attachments.count) 张图片")
                    // 触发回调，传递所有图片ID和初始索引0（点击蓝圈默认显示第一张）
                    onImageCircleTap?(attachments, 0)
                }
                
                // 吃掉本次触摸，避免触发其他操作
                class BlueTapResponder: TouchResponder {
                    func handleMove(touch: UITouch, in view: UIView) {}
                    func handleEnd(touch: UITouch) {}
                }
                touchResponders[touch] = BlueTapResponder()
                continue
            }
            
            // 优先检测橙色圆圈（编辑记录）
            if let editIndex = checkEditCircleTap(at: touchLocation) {
                Debugger.log("🟠 [橙圈点击] 行: #\(editIndex)")
                if editIndex >= 0, editIndex < records.count {
                    let record = records[editIndex]
                    DispatchQueue.main.async { [weak self] in
                        self?.onEditCircleTap?(record)
                    }
                }
                class EditTapResponder: TouchResponder {
                    func handleMove(touch: UITouch, in view: UIView) {}
                    func handleEnd(touch: UITouch) {}
                }
                touchResponders[touch] = EditTapResponder()
                continue
            }
            
            // 优先检测红色圆圈（被选中状态：蓝色高亮）
            if let redIndex = checkRedCircleTap(at: touchLocation) {
                // 明确打印：红色圆圈被点击
                Debugger.log("🔴 [红圈点击] 行: #\(redIndex)")
                // 若正在连线状态，红圈点击忽略，避免状态冲突
                if let ls = linkingState, ls.mode == .green {
                    Debugger.log("🔴 [红圈点击] 忽略（连线活动中），tap=#\(redIndex)")
                    class RedTapBlocker: TouchResponder { func handleMove(touch: UITouch, in view: UIView) {}; func handleEnd(touch: UITouch) {} }
                    touchResponders[touch] = RedTapBlocker()
                    continue
                }
                
                guard let redUUID = uuidForIndex(redIndex) else {
                    Debugger.error("🧨 [红圈点击] index 越界：#\(redIndex) records.count=\(records.count)")
                    class RedTapBlocker: TouchResponder { func handleMove(touch: UITouch, in view: UIView) {}; func handleEnd(touch: UITouch) {} }
                    touchResponders[touch] = RedTapBlocker()
                    continue
                }

                if selectedRecordUUIDs.contains(redUUID) {
                    // 取消被选中状态（多选）
                    selectedRecordUUIDs.remove(redUUID)
                    popSelected(redUUID)
                    Debugger.log("🔴 [红圈点击] 离开被选中: #\(redIndex)")
                } else {
                    // 进入被选中状态（多选）
                    selectedRecordUUIDs.insert(redUUID)
                    pushSelected(redUUID)
                    Debugger.success("🔴 [红圈点击] 进入被选中: #\(redIndex)")
                }
                // 已通过栈处理锚定

                // 吃掉本次触摸，避免触发滚动
                class RedTapResponder: TouchResponder {
                    func handleMove(touch: UITouch, in view: UIView) {}
                    func handleEnd(touch: UITouch) {}
                }
                touchResponders[touch] = RedTapResponder()
                continue
            }

            // 检测是否点击了圆圈
            if let tappedIndex = checkCircleTap(at: touchLocation) {
                // 创建圆圈响应者
                let record = records[tappedIndex]
                let tappedUUID = record.uuid
                let responder = CircleResponder(
                    circleIndex: tappedIndex,
                    record: record,
                    initialLocation: touchLocation
                )
                touchResponders[touch] = responder
                createLineState(for: touch, circleRecordUUID: tappedUUID, point: touchLocation)

                // 明确打印：绿色圆圈被点击
                Debugger.log("🟢 [绿圈点击] 行: #\(tappedIndex)")

                if linkingState == nil {
                    linkingState = LinkingState(mode: .green, sourceUUID: tappedUUID, greenTouchCount: 1)
                    pushLinking(tappedUUID)
                } else if var ls = linkingState {
                    ls.greenTouchCount += 1
                    linkingState = ls
                    // 若新触点与当前 sourceIndex 不同，可选：更新 sourceIndex；目前保持
                }

                // 栈模式：不直接操作 anchoredIndex，这里保留原日志可改为栈驱动
                // Debugger.log("📌 (栈) 保持锚定行逻辑由 pushLinking 控制")
                
                Debugger.success("🎯 [触摸开始-圆圈] Touch ID: \(touch.hashValue)")
                Debugger.log("🎯    → 分配响应者: CircleResponder")
                Debugger.log("🎯    → 锁定索引: #\(tappedIndex)")
                Debugger.log("🎯    → 记录类型: \(record.type.rawValue)")
                Debugger.log("🎯    → 记录内容: \(record.detail.prefix(20))...")
                Debugger.log("🎯    → 触摸位置: (\(String(format: "%.1f", touchLocation.x)), \(String(format: "%.1f", touchLocation.y)))")
            } else {
                // 行矩形点击/滚动二合一：小位移=点击行；超阈值=滚动
                let responder = RowTapOrScrollResponder(beginPoint: touchLocation, scrollView: self)
                touchResponders[touch] = responder
                
                Debugger.log("📱 [触摸开始-滚动] Touch ID: \(touch.hashValue)")
                Debugger.log("📱    → 分配响应者: RowTapOrScrollResponder")
                Debugger.log("📱    → 初始Y坐标: \(String(format: "%.1f", touchLocation.y))")
            }
        }
        
        // 输出当前活跃的触摸点统计
        Debugger.log("👆 当前活跃触摸点数: \(touchResponders.count)")
        let circleCount = touchResponders.values.filter { $0 is CircleResponder }.count
        let scrollCount = touchResponders.values.filter { $0 is ScrollResponder }.count
        Debugger.log("👆    → 圆圈响应者: \(circleCount)个")
        Debugger.log("👆    → 滚动响应者: \(scrollCount)个")
    }
    
    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        // 如果全部触摸点都锁定了圆圈，提前输出调试信息
        let hasAnyCircleResponder = touchResponders.values.contains { $0 is CircleResponder }
        if hasAnyCircleResponder && !hasActiveScrollResponder {
            Debugger.log("📱 [滚动] 所有触摸点都锁定了圆圈，列表不滚动")
        }

        var hasHandledScroll = false

        // 为每个触摸点调用对应的响应者
        for touch in touches {
            let p = touch.location(in: self)
            let prev = latestTouchPositions[touch] ?? p
            latestTouchPositions[touch] = p

            // HUD（CanvasUI）：若该 pointer 已在 HUD down/capture 中，则优先交给 HUD 处理并吞掉
            if canvasHudRuntime.downId(pointerId: touch.hashValue) == canvasHudID {
                let delta = CGPoint(x: p.x - prev.x, y: p.y - prev.y)
                _ = dispatchCanvasHudPointer(id: touch.hashValue, phase: .moved, location: p, delta: delta)
                setNeedsDisplay()
                continue
            }

            // 解锁过渡期：禁用列表内容区交互（HUD 已在上面处理）
            if isListGesturesDisabledDuringUnlockTween, p.y >= listViewportTopYScreen() {
                continue
            }

            guard let responder = touchResponders[touch] else {
                Debugger.error("⚠️ [触摸移动] Touch ID: \(touch.hashValue) 没有对应的响应者")
                continue
            }

            if let scrollResponder = responder as? ScrollResponder {
                if hasHandledScroll {
                    // 仍需同步位置，避免下一次变更出现跳跃
                    scrollResponder.synchronizePosition(with: touch, in: self)
                } else {
                    scrollResponder.handleMove(touch: touch, in: self)
                    hasHandledScroll = true
                }
            } else {
                responder.handleMove(touch: touch, in: self)
                updateLineState(for: touch, point: touch.location(in: self))
            }
        }
    }
    
    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        // 为每个触摸点调用结束回调并移除响应者
        for touch in touches {
            let p = touch.location(in: self)

            // HUD（CanvasUI）：抬手触发/滑出取消/横向滚动结束
            if canvasHudRuntime.downId(pointerId: touch.hashValue) == canvasHudID {
                _ = dispatchCanvasHudPointer(id: touch.hashValue, phase: .ended, location: p)
                latestTouchPositions.removeValue(forKey: touch)
                touchResponders.removeValue(forKey: touch)
                setNeedsDisplay()
                continue
            }

            // 解锁过渡期：禁用列表内容区交互（避免在 tween 期间触发圆圈连线/滚动等副作用）
            if isListGesturesDisabledDuringUnlockTween, p.y >= listViewportTopYScreen() {
                latestTouchPositions.removeValue(forKey: touch)
                if let responder = touchResponders.removeValue(forKey: touch) {
                    // 若是圆圈交互，清理连线状态（不写入 Edge）
                    if responder is CircleResponder {
                        removeLineState(for: touch)
                        if var ls = linkingState, ls.mode == .green {
                            ls.greenTouchCount = max(0, ls.greenTouchCount - 1)
                            if ls.greenTouchCount == 0 {
                                popLinking(ls.sourceUUID)
                                linkingState = nil
                            } else {
                                linkingState = ls
                            }
                        }
                    }
                }
                setNeedsDisplay()
                continue
            }

            latestTouchPositions.removeValue(forKey: touch)
            guard let responder = touchResponders[touch] else {
                Debugger.error("⚠️ [触摸结束] Touch ID: \(touch.hashValue) 没有对应的响应者")
                continue
            }
            
            responder.handleEnd(touch: touch)
            if let circleResponder = responder as? CircleResponder {
                // 明确打印：绿色圆圈松开
                Debugger.log("🟢 [绿圈松开] 行: #\(circleResponder.circleIndex)")
                // 在移除连线状态前，检查末端是否命中“另一行”的绿色圆圈
                if let state = circleLineStates[touch] {
                    let endPoint = state.touchPoint
                    if let hitIndex = circleIndexAt(worldPoint: endPoint),
                       let hitUUID = uuidForIndex(hitIndex),
                       hitUUID != state.circleRecordUUID
                    {
                        Debugger.log("🟡 [连线结束命中] 行: #\(hitIndex)")
                        // 命中另一行绿色圆圈：将 Edge 写入选中文件夹下的 edgeStore1.txt
                        if let srcIndex = resolveIndex(state.circleRecordUUID),
                           srcIndex >= 0, srcIndex < records.count,
                           hitIndex >= 0, hitIndex < records.count
                        {
                            let edge = Edge(source: records[srcIndex], target: records[hitIndex])
                            if let json = edge.toJSONString() {
                                Debugger.log("🟩 Edge: \(json)")
                            }
                            let result = EdgeFileWriter.appendEdgeToFolderStore(edge)
                            switch result {
                            case .success:
                                Debugger.success("🟩💾 Edge 已写入 edgeStore1.txt: #\(srcIndex) → #\(hitIndex)")
                            case .failure(let err):
                                Debugger.error("🟩💾 Edge 写入失败: \(err.localizedDescription)")
                            }
                        } else {
                            Debugger.error("🟩 Edge 写入失败：索引越界 srcUUID=\(String(state.circleRecordUUID.prefix(8)))… dst=#\(hitIndex)")
                        }
                    } else {
                        Debugger.log("🟡 [连线结束]")
                    }
                } else {
                    Debugger.log("🟡 [连线结束]")
                }
                removeLineState(for: touch)
                // 连线状态：减少触点计数，归零则离开连线并恢复被选中锚定
                if var ls = linkingState, ls.mode == .green {
                    ls.greenTouchCount = max(0, ls.greenTouchCount - 1)
                    if ls.greenTouchCount == 0 {
                        Debugger.log("🟡 [连线结束] 源: uuid=\(String(ls.sourceUUID.prefix(8)))…")
                        popLinking(ls.sourceUUID)
                        linkingState = nil
                    } else {
                        linkingState = ls
                    }
                }
            }
            touchResponders.removeValue(forKey: touch)

            // 栈模式：不在触点结束时直接修改 anchoredIndex，交由 anchorStack 决定
        }
        
        // 仅当所有触点都结束时，才启动惯性（避免另一根手指还在圆圈交互时列表自己滑）
        if touchResponders.isEmpty {
            startDecelerationIfNeeded()
        }
        
        // 输出当前活跃的触摸点统计
        if touchResponders.isEmpty {
            Debugger.log("👆 所有触摸点已结束")
        } else {
            Debugger.log("👆 当前剩余活跃触摸点数: \(touchResponders.count)")
        }
    }
    
    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        // 为每个触摸点调用取消回调并移除响应者
        for touch in touches {
            let p = touch.location(in: self)

            // HUD（CanvasUI）：取消
            if canvasHudRuntime.downId(pointerId: touch.hashValue) == canvasHudID {
                _ = dispatchCanvasHudPointer(id: touch.hashValue, phase: .cancelled, location: p)
                latestTouchPositions.removeValue(forKey: touch)
                touchResponders.removeValue(forKey: touch)
                setNeedsDisplay()
                continue
            }

            // 解锁过渡期：禁用列表内容区交互（取消触点，不触发任何列表副作用）
            if isListGesturesDisabledDuringUnlockTween, p.y >= listViewportTopYScreen() {
                latestTouchPositions.removeValue(forKey: touch)
                if let responder = touchResponders.removeValue(forKey: touch) {
                    if responder is CircleResponder {
                        removeLineState(for: touch)
                        if var ls = linkingState, ls.mode == .green {
                            ls.greenTouchCount = max(0, ls.greenTouchCount - 1)
                            if ls.greenTouchCount == 0 {
                                popLinking(ls.sourceUUID)
                                linkingState = nil
                            } else {
                                linkingState = ls
                            }
                        }
                    }
                }
                setNeedsDisplay()
                continue
            }

            latestTouchPositions.removeValue(forKey: touch)
            guard let responder = touchResponders[touch] else {
                Debugger.error("⚠️ [触摸取消] Touch ID: \(touch.hashValue) 没有对应的响应者")
                continue
            }
            
            responder.handleCancel(touch: touch)
            if responder is CircleResponder {
                removeLineState(for: touch)
                // 连线状态：取消同 touchesEnded 的处理
                if var ls = linkingState, ls.mode == .green {
                    ls.greenTouchCount = max(0, ls.greenTouchCount - 1)
                    if ls.greenTouchCount == 0 {
                        Debugger.log("🟡 [连线取消] 源: uuid=\(String(ls.sourceUUID.prefix(8)))…")
                        popLinking(ls.sourceUUID)
                        linkingState = nil
                    } else {
                        linkingState = ls
                    }
                }
            }
            touchResponders.removeValue(forKey: touch)

            // 栈模式：取消触点不直接切换或清除锚定
        }
        
        // 取消时同样遵循：仅当没有任何触点时才启动惯性
        if touchResponders.isEmpty {
            startDecelerationIfNeeded()
        }
        
        // 输出当前活跃的触摸点统计
        if touchResponders.isEmpty {
            Debugger.log("👆 所有触摸点已取消")
        } else {
            Debugger.log("👆 当前剩余活跃触摸点数: \(touchResponders.count)")
        }
    }
    
    /// 更新视图的内容大小（intrinsicContentSize）
    private func updateContentSize() {
        let totalHeight = calculateTotalHeight()
        invalidateIntrinsicContentSize()
    }
    
    /// 计算所有 EventEntity 的总高度
    private func calculateTotalHeight() -> CGFloat {
        cachedTotalHeight
    }
    
    /// 计算当前可见的条目索引范围
    /// 返回值：(firstVisibleIndex, lastVisibleIndex, visibleIndices)
    fileprivate func calculateVisibleIndices() -> (first: Int?, last: Int?, indices: [Int]) {
        guard !displayItems.isEmpty else { return (nil, nil, []) }
        
        let drawingBounds = CGRect(x: 0, y: 0, width: customWidth ?? bounds.width, height: viewportScreenSize().height)
        let topWorld = contentOffset
        let bottomWorld = contentOffset + viewportWorldSize().height
        
        var visibleIndices: [Int] = []

        let visibleRange = EventListCanvasWorldList.visibleDisplayIndexRange(
            drawingBoundsWorld: drawingBounds,
            topWorld: topWorld,
            bottomWorld: bottomWorld,
            displayItems: displayItems,
            displayBaseMinY: displayBaseMinY,
            dateHeaderHeight: dateHeaderHeight
        )
        visibleIndices.reserveCapacity(min(64, visibleRange.count))
        for displayIndex in visibleRange {
            if case .record(let recordIndex) = displayItems[displayIndex] {
                visibleIndices.append(recordIndex)
            }
        }
        
        return (visibleIndices.first, visibleIndices.last, visibleIndices)
    }

    /// 根据当前 contentOffset 和锚定行的位置，决定是否需要在顶部或底部固定该行
    fileprivate func updateAnchorPinning(oldOffset: CGFloat, newOffset: CGFloat) {
        guard let aUUID = anchoredRecordUUID, let aIndex = resolveIndex(aUUID) else {
            anchoredEdge = .none
            return
        }

        let drawingBounds = CGRect(x: 0, y: 0, width: customWidth ?? bounds.width, height: viewportScreenSize().height)

        // 计算该行在内容世界坐标中的自然位置（不随 offset 变化）
        guard let rect = contentRectForRecordIndex(aIndex, in: drawingBounds, offset: newOffset) else {
            anchoredEdge = .none
            return
        }
        let itemMinY = rect.minY
        let itemMaxY = rect.maxY

        // 以“世界坐标”判断：是否越过顶部/底部的动态边界
        let stride = EventEntity.itemHeight + EventEntity.itemSpacing
        let viewportHWorld = viewportWorldSize().height

        // 顶部动态边界：contentOffset(newOffset) + (顶部栏目底部+间距) + 已堆叠高度
        let topEdge = topPinnedBaseYWorld(offset: newOffset) + CGFloat(pinnedTopRecordUUIDs.count) * stride
        // 底部动态边界：contentOffset(newOffset) + viewportHWorld - edgePadding - 已堆叠高度
        let bottomEdge = newOffset + viewportHWorld - edgePadding - CGFloat(pinnedBottomRecordUUIDs.count) * stride
        
        // 到达边缘则固定；在可见区域内部则不固定
        if itemMinY < topEdge { // 将要越过“动态上边缘”（若有堆叠则为堆叠底边）
            anchoredEdge = .top
        } else if itemMaxY > bottomEdge { // 将要越过“动态下边缘”
            anchoredEdge = .bottom
        } else {
            anchoredEdge = .none
        }

        // 触发重绘以反映固定状态变化
        setNeedsDisplay()
    }

    /// 计算锚定项被固定时的绘制 rect（顶/底）
    private func anchoredPinnedRect(in drawingBounds: CGRect, recordIndex: Int) -> CGRect {
        let viewportHWorld = viewportWorldSize().height
        let pinnedMinY: CGFloat
        switch anchoredEdge {
        case .top:
            // 若顶部已有堆叠悬浮，则将单锚（绿圈）放置在堆叠之后的第一个槽位，避免与堆叠重叠
            if !pinnedTopRecordUUIDs.isEmpty {
                pinnedMinY = topPinnedBaseYWorld(offset: contentOffset)
                    + CGFloat(pinnedTopRecordUUIDs.count) * (EventEntity.itemHeight + EventEntity.itemSpacing)
            } else {
                pinnedMinY = topPinnedBaseYWorld(offset: contentOffset)
            }
        case .bottom:
            // 若底部已有堆叠悬浮，则将单锚（绿圈）放置在堆叠之上的第一个槽位，避免与堆叠重叠
            if !pinnedBottomRecordUUIDs.isEmpty {
                pinnedMinY = contentOffset + viewportHWorld - edgePadding - EventEntity.itemHeight
                    - CGFloat(pinnedBottomRecordUUIDs.count) * (EventEntity.itemHeight + EventEntity.itemSpacing)
            } else {
                pinnedMinY = contentOffset + viewportHWorld - edgePadding - EventEntity.itemHeight
            }
        case .none:
            // 不应调用；提供一个合理默认值
            pinnedMinY = topPinnedBaseYWorld(offset: contentOffset)
        }
        let dx = indentWorld(for: recordIndex)
        return CGRect(
            x: drawingBounds.minX + 12 + dx,
            y: pinnedMinY,
            width: drawingBounds.width - 24,
            height: EventEntity.itemHeight
        )
    }
    /// 顶部堆叠位置的绘制 rect（按 stackOffset 0,1,2... 逐条向下堆叠）
    private func anchoredPinnedRect(in drawingBounds: CGRect, recordIndex: Int, stackOffset: Int) -> CGRect {
        let pinnedMinY = topPinnedBaseYWorld(offset: contentOffset)
            + CGFloat(stackOffset) * (EventEntity.itemHeight + EventEntity.itemSpacing)
        let dx = indentWorld(for: recordIndex)
        return CGRect(
            x: drawingBounds.minX + 12 + dx,
            y: pinnedMinY,
            width: drawingBounds.width - 24,
            height: EventEntity.itemHeight
        )
    }
    /// 底部堆叠位置的绘制 rect（按 stackOffset 0,1,2... 自底向上堆叠）
    private func anchoredPinnedRectBottom(in drawingBounds: CGRect, recordIndex: Int, stackOffset: Int) -> CGRect {
        let viewportHWorld = viewportWorldSize().height
        let pinnedMinY = contentOffset + viewportHWorld - edgePadding - EventEntity.itemHeight
            - CGFloat(stackOffset) * (EventEntity.itemHeight + EventEntity.itemSpacing)
        let dx = indentWorld(for: recordIndex)
        return CGRect(
            x: drawingBounds.minX + 12 + dx,
            y: pinnedMinY,
            width: drawingBounds.width - 24,
            height: EventEntity.itemHeight
        )
    }
    
    override var intrinsicContentSize: CGSize {
        // 优先使用自定义尺寸，否则使用计算值
        let width = customWidth ?? UIView.noIntrinsicMetric
        let height = customHeight ?? calculateTotalHeight()
        
        return CGSize(width: width, height: height)
    }
    
    /// 绘制所有 EventEntity（带虚拟化渲染优化）
    override func draw(_ rect: CGRect) {
        guard let context = UIGraphicsGetCurrentContext() else { return }
        
        // 分区：顶部栏目独占上方区域；列表绘制/命中视口从栏目外框底边开始
        let drawingWidth = customWidth ?? bounds.width
        let fullHeight = customHeight ?? bounds.height
        let listTopScreen = listViewportTopYScreen()
        let listHeight = max(0, fullHeight - listTopScreen)
        let listViewportRectScreen = CGRect(x: 0, y: listTopScreen, width: drawingWidth, height: listHeight)
        let drawingBounds = CGRect(x: 0, y: 0, width: drawingWidth, height: listHeight)

        // 世界窗口（用于虚拟化判断）
        let topWorld = contentOffset
        let bottomWorld = contentOffset + viewportWorldSize().height

        // 泳道诊断：当退出“缩小泳道模式”时重置缓存（保证下次进入能再次输出）
        do {
            let perLevelW = indentWorldPerLevel()
            let laneMode = (featureZoomScale < 0.999 && perLevelW > 0.0001)
            if !laneMode, laneDiagWasActive {
                laneDiagWasActive = false
                laneDiagLastBucket = nil
                laneDiagLastLaneCount = nil
                laneDiagLastFirstLaneUUID = nil
                laneDiagLastFirstLaneCount = nil
                Debugger.log("🛣️ LaneDiag(iOS) | exit lane mode | scale=\(String(format: "%.4f", zoomScale)) perLevelW=\(String(format: "%.4f", perLevelW))")
            }
        }

        // 进入世界坐标绘制：统一走 CanvasWorldTransform + 视口裁剪（确保列表不会绘制到栏目区域）
        let worldTransform = CanvasWorldTransform(
            camera: CanvasCamera2D(scale: zoomScale, offsetWorld: CGPoint(x: contentOffsetX, y: contentOffset)),
            viewport: CanvasViewport(screenRect: listViewportRectScreen)
        )
        canvasWithWorldContext(context, transform: worldTransform, clipRectScreen: listViewportRectScreen) { context in
        
        // Thread 连线（仅在缩小 < 100% 且开始缩进时显示）
        // 规则：
        // - 主 thread：record.threadRefs 中“最近更新”的那个（基于 lastActivityByThreadUUID）
        // - x：thread 泳道（baseLeft + level * indentPerLevel - inset）
        // - y：左侧圆点中心（本实现为泳道上的小圆点）
        // - 多 refs：只画主 thread（你选的是 B）
        let indentPerLevel = indentWorldPerLevel()
        if featureZoomScale < 0.999, indentPerLevel > 0.0001 {
            context.saveGState()
            
            let horizontalGapPx: CGFloat = 4
            let nodeRadiusPx: CGFloat = 2.5
            let lineWidthPx: CGFloat = 1.0
            
            let s = max(zoomScale, 0.0001)
            let horizontalGapW = horizontalGapPx / s
            let nodeRadiusW = nodeRadiusPx / s
            let lineWidthW = lineWidthPx / s // 保持屏幕像素语义（线宽不随缩放变得不可见）

            // 纯相机“泳道区域露出”：
            // - 泳道线被放置到 world 的负 X 区域（通过额外左移 lanePanelShiftW 实现）
            // - 相机在 laneMode 下允许 offsetX 为负，从而自然露出左侧区域
            let gapW = laneToCardGapWorld()
            let lanePanelShiftW = gapW
            // 方向2：lane0 不裁切由“缩放时相机强制左对齐（laneModeMinOffsetX）”保证，
            // 因此 laneX 不再做 clamp（避免 lane0/1 间距被压扁导致视觉重叠）。
            
            let lineColor = UIColor.systemGray3.withAlphaComponent(0.85).cgColor
            context.setStrokeColor(lineColor)
            context.setLineWidth(lineWidthW)
            context.setLineCap(.round)
            context.setLineJoin(.round)
            
            // 竖向泳道主干线：贯穿整个内容高度（在视口内呈现为“贯穿上下”）
            // - 以 thread 的 level 对应泳道为准
            // - 不再只连接相邻节点（避免出现“只画一段”的视觉）
            // 方案一：无Thread泳道放最左（level=0），真实 Thread 从 level=1 开始
            var lanePairs: [(key: String, value: Int)] = [(key: eventListUnthreadedLaneUUID, value: 0)]
            lanePairs.append(contentsOf: levelByThreadUUID.sorted { $0.value < $1.value }) // 按 level 从左到右
            for (uuid, _) in lanePairs {
                guard let lx = laneX(for: uuid) else { continue }
                context.beginPath()
                context.move(to: CGPoint(x: lx, y: 0))
                context.addLine(to: CGPoint(x: lx, y: cachedTotalHeight))
                context.strokePath()
            }
            
            struct ThreadNode {
                let recordIndex: Int
                let threadUUID: String
                let laneX: CGFloat
                let nodeCenter: CGPoint
                let rectMinX: CGFloat
            }
            
            /// 为记录选择其“主泳道”
            /// - 无 threadRefs / refs 全部失效：归入无Thread泳道
            /// - refs 含多个已知 Thread：选 lastActivity 最大者（与旧逻辑一致）
            func mainThreadUUID(for recordIndex: Int) -> String {
                guard recordIndex >= 0, recordIndex < records.count else { return eventListUnthreadedLaneUUID }
                let refs = records[recordIndex].threadRefs ?? []
                guard !refs.isEmpty else { return eventListUnthreadedLaneUUID }
                
                let knownRefs = refs.filter { levelByThreadUUID[$0] != nil }
                guard !knownRefs.isEmpty else { return eventListUnthreadedLaneUUID }
                
                var bestUUID: String = knownRefs[0]
                var bestTime: String = lastActivityByThreadUUID[bestUUID] ?? ""
                for uuid in knownRefs {
                    let t = lastActivityByThreadUUID[uuid] ?? ""
                    if t > bestTime || (t == bestTime && uuid < bestUUID) {
                        bestUUID = uuid
                        bestTime = t
                    }
                }
                return bestUUID
            }
            
            func laneX(for threadUUID: String) -> CGFloat? {
                let lvl: Int
                if threadUUID == eventListUnthreadedLaneUUID {
                    lvl = 0
                } else {
                    guard let l = levelByThreadUUID[threadUUID] else { return nil }
                    lvl = l
                }
                // 泳道线位于“负 X 的 lane panel”中：raw 额外减去 lanePanelShiftW
                let raw = drawingBounds.minX + 12 + CGFloat(lvl) * indentPerLevel - gapW - lanePanelShiftW
                return raw
            }
            
            var nodes: [ThreadNode] = []
            nodes.reserveCapacity(64)
            
            var includedRecordIndices = Set<Int>()
            var visibleScrollingRecordIndices: [Int] = []
            visibleScrollingRecordIndices.reserveCapacity(64)
            
            // 1) 先收集“随内容滚动”的可见 records（排除 pinned/anchored，避免重复）
            let visibleDisplayRange = EventListCanvasWorldList.visibleDisplayIndexRange(
                drawingBoundsWorld: drawingBounds,
                topWorld: topWorld,
                bottomWorld: bottomWorld,
                displayItems: displayItems,
                displayBaseMinY: displayBaseMinY,
                dateHeaderHeight: dateHeaderHeight
            )
            for displayIndex in visibleDisplayRange {
                guard case .record(let recordIndex) = displayItems[displayIndex] else { continue }
                if (anchoredEdge != .none && anchoredIndex == recordIndex)
                    || pinnedTopIndices.contains(recordIndex)
                    || pinnedBottomIndices.contains(recordIndex) {
                    continue
                }
                
                let itemMinY = drawingBounds.minY + displayBaseMinY[displayIndex]
                let itemRect = CGRect(
                    x: drawingBounds.minX + 12 + indentWorld(for: recordIndex),
                    y: itemMinY,
                    width: drawingBounds.width - 24,
                    height: EventEntity.itemHeight
                )

                // 记录可见集合：用于 lane0 “混分组”诊断（无 threadRefs / orphan refs 也要统计）
                visibleScrollingRecordIndices.append(recordIndex)
                
                let t = mainThreadUUID(for: recordIndex)
                guard let lx = laneX(for: t) else { continue }
                
                nodes.append(ThreadNode(
                    recordIndex: recordIndex,
                    threadUUID: t,
                    laneX: lx,
                    nodeCenter: CGPoint(x: lx, y: itemRect.midY),
                    rectMinX: itemRect.minX
                ))
                includedRecordIndices.insert(recordIndex)
            }
            
            // 2) 顶部 pinned
            if !pinnedTopIndices.isEmpty {
                for (stackIdx, recordIndex) in pinnedTopIndices.enumerated() {
                    guard recordIndex >= 0, recordIndex < records.count else { continue }
                    guard !includedRecordIndices.contains(recordIndex) else { continue }
                    let pinnedRect = anchoredPinnedRect(in: drawingBounds, recordIndex: recordIndex, stackOffset: stackIdx)
                    let t = mainThreadUUID(for: recordIndex)
                    guard let lx = laneX(for: t) else { continue }
                    nodes.append(ThreadNode(
                        recordIndex: recordIndex,
                        threadUUID: t,
                        laneX: lx,
                        nodeCenter: CGPoint(x: lx, y: pinnedRect.midY),
                        rectMinX: pinnedRect.minX
                    ))
                    includedRecordIndices.insert(recordIndex)
                }
            }
            
            // 3) 底部 pinned
            if !pinnedBottomIndices.isEmpty {
                for (stackIdx, recordIndex) in pinnedBottomIndices.enumerated() {
                    guard recordIndex >= 0, recordIndex < records.count else { continue }
                    guard !includedRecordIndices.contains(recordIndex) else { continue }
                    let pinnedRect = anchoredPinnedRectBottom(in: drawingBounds, recordIndex: recordIndex, stackOffset: stackIdx)
                    let t = mainThreadUUID(for: recordIndex)
                    guard let lx = laneX(for: t) else { continue }
                    nodes.append(ThreadNode(
                        recordIndex: recordIndex,
                        threadUUID: t,
                        laneX: lx,
                        nodeCenter: CGPoint(x: lx, y: pinnedRect.midY),
                        rectMinX: pinnedRect.minX
                    ))
                    includedRecordIndices.insert(recordIndex)
                }
            }
            
            // 4) 单锚 pinned（若存在且未被上面覆盖）
            if let aIndex = anchoredIndex,
               anchoredEdge != .none,
               aIndex >= 0, aIndex < records.count,
               !includedRecordIndices.contains(aIndex),
               !pinnedTopIndices.contains(aIndex),
               !pinnedBottomIndices.contains(aIndex) {
                let pinnedRect = anchoredPinnedRect(in: drawingBounds, recordIndex: aIndex)
                let t = mainThreadUUID(for: aIndex)
                if let lx = laneX(for: t) {
                    nodes.append(ThreadNode(
                        recordIndex: aIndex,
                        threadUUID: t,
                        laneX: lx,
                        nodeCenter: CGPoint(x: lx, y: pinnedRect.midY),
                        rectMinX: pinnedRect.minX
                    ))
                    includedRecordIndices.insert(aIndex)
                }
            }
            
            // 泳道诊断：第一条泳道（level 最小的 lane）分组与位置（仅在缩小泳道模式输出，且低频）
            do {
                let enteringLaneMode = !laneDiagWasActive
                laneDiagWasActive = true
                
                // 0.1% bucket（1000=100%）；用于降采样避免刷屏
                let bucket = Int((zoomScale * 1000).rounded())
                let laneCount = lanePairs.count
                let gapW = laneToCardGapWorld()
                let lanePanelShiftW = gapW
                let indentPxPerLevel = indentPerLevel * zoomScale
                
                // nodes: threadUUID -> count
                var countByUUID: [String: Int] = [:]
                countByUUID.reserveCapacity(min(32, laneCount))
                for n in nodes {
                    countByUUID[n.threadUUID, default: 0] += 1
                }
                
                let firstUUID = lanePairs.first?.0
                let firstLvl = lanePairs.first?.1
                let firstCount = firstUUID.map { countByUUID[$0] ?? 0 } ?? 0
                
                let shouldLog: Bool = {
                    if enteringLaneMode { return true }
                    if laneDiagLastBucket == nil { return true }
                    if let last = laneDiagLastBucket, abs(bucket - last) >= 10 { return true } // 约 1%
                    if laneDiagLastLaneCount != laneCount { return true }
                    if laneDiagLastFirstLaneUUID != firstUUID { return true }
                    if laneDiagLastFirstLaneCount != firstCount { return true }
                    return false
                }()
                
                if shouldLog {
                    laneDiagLastBucket = bucket
                    laneDiagLastLaneCount = laneCount
                    laneDiagLastFirstLaneUUID = firstUUID
                    laneDiagLastFirstLaneCount = firstCount
                    
                    func fmt(_ v: CGFloat) -> String { String(format: "%.3f", v) }
                    
                    let firstTitle: String = {
                        guard let u = firstUUID else { return "-" }
                        if u == eventListUnthreadedLaneUUID { return eventListUnthreadedLaneTitle }
                        return threads.first(where: { $0.uuid == u })?.title ?? "-"
                    }()
                    let firstAct = firstUUID.flatMap { u in lastActivityByThreadUUID[u] } ?? ""
                    let firstLvlVal = firstLvl ?? -1
                    
                    let camX = contentOffsetX
                    let minX = laneModeMinOffsetX()
                    let firstRaw: CGFloat = {
                        guard let lvl = firstLvl else { return 0 }
                        return drawingBounds.minX + 12 + CGFloat(lvl) * indentPerLevel - gapW - lanePanelShiftW
                    }()
                    let firstX: CGFloat = {
                        guard firstUUID != nil else { return 0 }
                        return firstRaw
                    }()
                    let firstScreenX: CGFloat = (firstX - camX) * zoomScale
                    
                    let sepToSecondPx: CGFloat = {
                        guard lanePairs.count >= 2 else { return 0 }
                        let second = lanePairs[1]
                        let raw2 = drawingBounds.minX + 12 + CGFloat(second.1) * indentPerLevel - gapW - lanePanelShiftW
                        return (raw2 - firstX) * zoomScale
                    }()
                    
                    Debugger.log(
                        "🛣️ LaneDiag(iOS) | scale=\(String(format: "%.4f", zoomScale)) bucket=\(bucket) | indentPxPerLevel=\(String(format: "%.2f", indentPxPerLevel)) indentW=\(fmt(indentPerLevel)) gapW=\(fmt(gapW)) panelShiftW=\(fmt(lanePanelShiftW)) | camX=\(fmt(camX)) minX=\(fmt(minX)) firstScreenX=\(String(format: "%.2f", firstScreenX)) | lanes=\(laneCount) nodes=\(nodes.count) | first(lvl=\(firstLvlVal))=\(firstTitle) \(String(firstUUID?.prefix(6) ?? "nil")) act=\(firstAct) count=\(firstCount) laneX=\(fmt(firstX)) raw=\(fmt(firstRaw)) sepTo2ndPx=\(String(format: "%.2f", sepToSecondPx))"
                    )
                    
                    let laneSample = lanePairs.prefix(3).map { (u, lvl) -> String in
                        let title: String = {
                            if u == eventListUnthreadedLaneUUID { return eventListUnthreadedLaneTitle }
                            return threads.first(where: { $0.uuid == u })?.title ?? "-"
                        }()
                        let raw = drawingBounds.minX + 12 + CGFloat(lvl) * indentPerLevel - gapW - lanePanelShiftW
                        return "lvl\(lvl) x\(fmt(raw)) \(String(title.prefix(10))) \(String(u.prefix(6)))"
                    }.joined(separator: " | ")
                    Debugger.log("🛣️ LaneDiag(iOS) | laneSample: \(laneSample)")

                    // lane0 混分组诊断：cardLvl=0 的可见记录中，区分
                    // - 无 threadRefs（真正“无 Thread”）
                    // - threadRefs 存在但 threads 中找不到（orphan refs）
                    // - 归属 lane0 Thread（firstUUID）
                    do {
                        var seen = Set<Int>()
                        seen.reserveCapacity(
                            visibleScrollingRecordIndices.count
                                + pinnedTopIndices.count
                                + pinnedBottomIndices.count
                                + 4
                        )

                        var lvl0Total = 0
                        var lvl0NoRefs = 0
                        var lvl0OrphanRefs = 0
                        var lvl0KnownRefs = 0

                        var sampleNoRefs: [String] = []
                        var sampleOrphan: [String] = []
                        var sampleKnownRefs: [String] = []

                        func pushSample(_ arr: inout [String], _ s: String) {
                            if arr.count < 3 { arr.append(s) }
                        }

                        func classify(_ recordIndex: Int) {
                            guard recordIndex >= 0, recordIndex < records.count else { return }
                            if seen.contains(recordIndex) { return }
                            seen.insert(recordIndex)

                            let r = records[recordIndex]
                            let cardLvl = levelByRecordIndex[recordIndex] ?? 0
                            guard cardLvl == 0 else { return }

                            lvl0Total += 1

                            let refs = r.threadRefs ?? []
                            if refs.isEmpty {
                                lvl0NoRefs += 1
                                pushSample(&sampleNoRefs, "rec#\(recordIndex) \(String(r.uuid.prefix(6))) type=\(r.type.rawValue) time=\(r.time)")
                                return
                            }

                            let knownLevels = refs.compactMap { levelByThreadUUID[$0] }
                            if knownLevels.isEmpty {
                                lvl0OrphanRefs += 1
                                let refSample = refs.prefix(3).map { String($0.prefix(6)) }.joined(separator: ",")
                                pushSample(&sampleOrphan, "rec#\(recordIndex) \(String(r.uuid.prefix(6))) type=\(r.type.rawValue) refs=[\(refSample)]")
                                return
                            }

                            // 正常情况下：已知 Thread 的记录应当被分到 level>=1，不应出现在 lvl0。
                            // 若这里计数>0，说明 level 计算或 threads/ref 数据存在异常。
                            lvl0KnownRefs += 1
                            let main = mainThreadUUID(for: recordIndex)
                            let refSample = refs.prefix(3).map { String($0.prefix(6)) }.joined(separator: ",")
                            pushSample(&sampleKnownRefs, "rec#\(recordIndex) \(String(r.uuid.prefix(6))) type=\(r.type.rawValue) main=\(String(main.prefix(6))) refs=[\(refSample)]")
                        }

                        for i in visibleScrollingRecordIndices { classify(i) }
                        for i in pinnedTopIndices { classify(i) }
                        for i in pinnedBottomIndices { classify(i) }
                        if let aIndex = anchoredIndex, anchoredEdge != .none { classify(aIndex) }

                        Debugger.log(
                            "🛣️ LaneMix(iOS) | lvl0 total=\(lvl0Total) noRefs=\(lvl0NoRefs) orphanRefs=\(lvl0OrphanRefs) knownRefs=\(lvl0KnownRefs)"
                        )
                        if !sampleNoRefs.isEmpty {
                            Debugger.log("🛣️ LaneMix(iOS) | sampleNoRefs: \(sampleNoRefs.joined(separator: " | "))")
                        }
                        if !sampleOrphan.isEmpty {
                            Debugger.log("🛣️ LaneMix(iOS) | sampleOrphan: \(sampleOrphan.joined(separator: " | "))")
                        }
                        if !sampleKnownRefs.isEmpty {
                            Debugger.log("🛣️ LaneMix(iOS) | sampleKnownRefs: \(sampleKnownRefs.joined(separator: " | "))")
                        }
                    }
                    
                    if let fu = firstUUID, firstCount > 0 {
                        let sampleNodes = nodes.filter { $0.threadUUID == fu }.prefix(5)
                        for n in sampleNodes {
                            let r = records[n.recordIndex]
                            let cardLvl = levelByRecordIndex[n.recordIndex] ?? -1
                            let refs = r.threadRefs ?? []
                            let times = refs.map { u in
                                let t = lastActivityByThreadUUID[u] ?? ""
                                return "\(u.prefix(6)):\(t)"
                            }.joined(separator: ",")
                            let spanPx = (n.rectMinX - n.laneX) * zoomScale
                            Debugger.log(
                                "🛣️ LaneFirst(iOS) | rec#\(n.recordIndex) uuid=\(String(r.uuid.prefix(6))) type=\(r.type.rawValue) cardLvl=\(cardLvl) refs=\(refs) times=[\(times)] laneX=\(fmt(n.laneX)) rectMinX=\(fmt(n.rectMinX)) spanPx=\(String(format: "%.1f", spanPx))"
                            )
                        }
                    }
                }
            }
            
            // 节点与横向短线：仅负责把该行卡片“挂”到泳道上
            nodes.sort { $0.nodeCenter.y < $1.nodeCenter.y }
            for n in nodes {
                // 横向短线：从泳道到卡片
                let endX = n.rectMinX - horizontalGapW
                context.beginPath()
                context.move(to: n.nodeCenter)
                context.addLine(to: CGPoint(x: endX, y: n.nodeCenter.y))
                context.strokePath()
            }
            
            // 节点圆点（泳道上的“左侧圆点”）
            context.setFillColor(UIColor.systemGray3.withAlphaComponent(0.95).cgColor)
            for n in nodes {
                let r = CGRect(
                    x: n.nodeCenter.x - nodeRadiusW,
                    y: n.nodeCenter.y - nodeRadiusW,
                    width: nodeRadiusW * 2,
                    height: nodeRadiusW * 2
                )
                context.fillEllipse(in: r)
            }
            
            context.restoreGState()
        }
        
        let decorV = eventListDecorVisibility(zoomScale: featureZoomScale)

        // 虚拟化渲染统计（抽离为 CanvasUI world 组件）
        let stat = EventListCanvasWorldList.drawVisibleItems(
            context: context,
            drawingBoundsWorld: drawingBounds,
            topWorld: topWorld,
            bottomWorld: bottomWorld,
            displayItems: displayItems,
            displayBaseMinY: displayBaseMinY,
            dateHeaderHeight: dateHeaderHeight,
            recordDecorStyle: .iOSFull,
            decorVisibility: decorV,
            highlightThreadUUID: highlightThreadUUID,
            dimAlpha: 0.28,
            records: records,
            indentWorldForRecordIndex: { indentWorld(for: $0) },
            contentRectForRecordIndex: { idx, b, off in contentRectForRecordIndex(idx, in: b, offset: off) },
            contentOffsetWorld: contentOffset,
            anchoredEdgeIsPinned: { idx in anchoredEdge != .none && anchoredIndex == idx },
            pinnedTopContains: { pinnedTopIndices.contains($0) },
            pinnedBottomContains: { pinnedBottomIndices.contains($0) }
        )
        var visibleCount = stat.visibleCount
        var skippedCount = stat.skippedCount

        // 顶部/底部堆叠 + 单锚悬浮绘制（抽离为 CanvasUI world 组件）
        EventListCanvasWorldList.drawPinnedOverlays(
            context: context,
            drawingBoundsWorld: drawingBounds,
            pinnedTopIndices: pinnedTopIndices,
            pinnedBottomIndices: pinnedBottomIndices,
            anchoredIndex: anchoredIndex,
            anchoredEdgeIsPinned: anchoredEdge != .none,
            records: records,
            pinnedDecorStyle: .iOSFull,
            anchoredDecorStyle: .iOSAnchored,
            decorVisibility: decorV,
            highlightThreadUUID: highlightThreadUUID,
            dimAlpha: 0.28,
            pinnedTopRect: { self.anchoredPinnedRect(in: drawingBounds, recordIndex: $0, stackOffset: $1) },
            pinnedBottomRect: { self.anchoredPinnedRectBottom(in: drawingBounds, recordIndex: $0, stackOffset: $1) },
            anchoredRect: { self.anchoredPinnedRect(in: drawingBounds, recordIndex: $0) }
        )

        // overlay rect 统一计算（避免在多个高亮块中重复 pinned/anchored 分支）
        let overlayPinnedTopRect: (Int, Int) -> CGRect = { self.anchoredPinnedRect(in: drawingBounds, recordIndex: $0, stackOffset: $1) }
        let overlayPinnedBottomRect: (Int, Int) -> CGRect = { self.anchoredPinnedRectBottom(in: drawingBounds, recordIndex: $0, stackOffset: $1) }
        let overlayAnchoredRect: (Int) -> CGRect = { self.anchoredPinnedRect(in: drawingBounds, recordIndex: $0) }
        let overlayScrollingRect: (Int) -> CGRect? = { self.contentRectForRecordIndex($0, in: drawingBounds, offset: self.contentOffset) }

        // 绘制圆圈连线，显示锁定触摸与圆圈的关联（仅绿色圆圈拖拽时）
        if decorV > eventListDecorVisibilityEpsilon && !circleLineStates.isEmpty {
            let dragStates: [(circleRecordUUID: String, touchPoint: CGPoint)] = circleLineStates.values.map { ($0.circleRecordUUID, $0.touchPoint) }
            let segments = EventListCanvasWorldList.circleDragSegments(
                states: dragStates,
                resolveIndex: { resolveIndex($0) },
                circleCenter: { circleCenter(for: $0, in: drawingBounds) }
            )
            EventListCanvasWorldList.strokeDashedSegments(
                context: context,
                segments: segments,
                strokeColor: UIColor.systemGreen.withAlphaComponent(0.7).cgColor,
                lineWidth: 2,
                dash: [4, 3]
            )
        }

        // 高亮A：绿色圆圈拖拽时，触点进入的行用浅红色覆盖
        if decorV > eventListDecorVisibilityEpsilon && !circleLineStates.isEmpty {
            let dragStates: [(circleRecordUUID: String, touchPoint: CGPoint)] = circleLineStates.values.map { ($0.circleRecordUUID, $0.touchPoint) }
            var highlightIndices = EventListCanvasWorldList.circleDragHighlightIndices(
                states: dragStates,
                resolveIndex: { resolveIndex($0) },
                indexAtWorldPoint: { indexAt(worldPoint: $0) }
            )
            // 与旧逻辑一致：只高亮有效范围内的 idx
            highlightIndices = Set(highlightIndices.filter { $0 >= 0 && $0 < records.count })
            if !highlightIndices.isEmpty {
                let overlayColor = UIColor.systemRed.withAlphaComponent(0.15).cgColor
                let rects = EventListCanvasWorldList.rectsForRecordIndices(
                    highlightIndices,
                    drawingBoundsWorld: drawingBounds,
                    pinnedTopIndices: pinnedTopIndices,
                    pinnedBottomIndices: pinnedBottomIndices,
                    anchoredIndex: anchoredIndex,
                    anchoredEdgeIsPinned: anchoredEdge != .none,
                    pinnedTopRect: overlayPinnedTopRect,
                    pinnedBottomRect: overlayPinnedBottomRect,
                    anchoredRect: overlayAnchoredRect,
                    scrollingRect: overlayScrollingRect
                )
                EventListCanvasWorldList.fillOverlayRects(context: context, rects: rects, color: overlayColor)
            }
        }

        // 蓝色高亮：红圈“被选中状态”的行（连线过程中也显示，多选）
        if !selectedIndices.isEmpty {
            let overlayColor = UIColor.systemBlue.withAlphaComponent(0.15).cgColor
            let safeSelected = selectedIndices.filter { $0 >= 0 && $0 < records.count }
            let rects = EventListCanvasWorldList.rectsForRecordIndices(
                safeSelected,
                drawingBoundsWorld: drawingBounds,
                pinnedTopIndices: pinnedTopIndices,
                pinnedBottomIndices: pinnedBottomIndices,
                anchoredIndex: anchoredIndex,
                anchoredEdgeIsPinned: anchoredEdge != .none,
                pinnedTopRect: overlayPinnedTopRect,
                pinnedBottomRect: overlayPinnedBottomRect,
                anchoredRect: overlayAnchoredRect,
                scrollingRect: overlayScrollingRect
            )
            EventListCanvasWorldList.fillOverlayRects(context: context, rects: rects, color: overlayColor)
        }
        
        // 黄色高亮：连线状态下，源行使用黄色覆盖以示区分（置于蓝色之上以强调连线）
        if let ls = linkingState, let idx = resolveIndex(ls.sourceUUID), idx >= 0, idx < records.count {
            let overlayColor = UIColor.systemYellow.withAlphaComponent(0.18).cgColor
            let rectToHighlight = EventListCanvasWorldList.rectForRecordIndex(
                idx,
                drawingBoundsWorld: drawingBounds,
                pinnedTopIndices: pinnedTopIndices,
                pinnedBottomIndices: pinnedBottomIndices,
                anchoredIndex: anchoredIndex,
                anchoredEdgeIsPinned: anchoredEdge != .none,
                pinnedTopRect: overlayPinnedTopRect,
                pinnedBottomRect: overlayPinnedBottomRect,
                anchoredRect: overlayAnchoredRect,
                scrollingRect: overlayScrollingRect
            )
            EventListCanvasWorldList.fillOverlayRects(context: context, rects: [rectToHighlight], color: overlayColor)
        }
        } // end canvasWithWorldContext(world-space)
        
        // HUD（屏幕坐标，不随缩放/滚动；包含 dropdown overlay，应绘制在列表之上）
        drawHUDScreenSpace(context: context)
        
        // 在裁剪区域外绘制边框（边框固定，不随内容滚动）
        if showBorder {
            let borderPath = UIBezierPath(rect: listViewportRectScreen)
            context.setStrokeColor(UIColor.systemBlue.cgColor)
            context.setLineWidth(2)
            borderPath.stroke()
        }
        
        // 输出虚拟化渲染统计
        // Debugger.log("📱 虚拟化渲染统计:")
        // Debugger.log("📱   - 总 EventEntity 数: \(records.count)")
        // Debugger.log("📱   - 实际绘制数: \(visibleCount)")
        // Debugger.log("📱   - 跳过绘制数: \(skippedCount)")
        // if records.count > 0 {
        //     let efficiency = Double(visibleCount) / Double(records.count) * 100
        //     Debugger.log("📱   - 渲染效率: \(String(format: "%.1f%%", efficiency)) (仅绘制可见部分)")
        // }
    }
}

#endif

// MARK: - macOS Implementation

#if os(macOS)

/// macOS平台：NSViewRepresentable包装器
/// 文件路径：Thread_Ver_0/EventList.swift
struct EventListViewMacOS: NSViewRepresentable {
    let records: [Record]
    let threads: [Thread]
    let width: CGFloat?
    let height: CGFloat?
    let showBorder: Bool
    let scrollMultiplier: CGFloat
    @Binding var camera: EventListCamera
    @Binding var selectedThreadUUID: String?
    @Binding var selectedRecordType: Record.RecordType?
    @Binding var highlightThreadUUID: String?
    let isLoading: Bool
    let onRefreshRequested: (() -> Void)?
    
    final class Coordinator {
        var camera: Binding<EventListCamera>
        var isApplyingFromSwiftUI: Bool = false
        
        var selectedThreadUUID: Binding<String?>
        var selectedRecordType: Binding<Record.RecordType?>
        var isApplyingFilterFromSwiftUI: Bool = false

        var highlightThreadUUID: Binding<String?>
        var isApplyingHighlightFromSwiftUI: Bool = false
        
        init(
            camera: Binding<EventListCamera>,
            selectedThreadUUID: Binding<String?>,
            selectedRecordType: Binding<Record.RecordType?>,
            highlightThreadUUID: Binding<String?>
        ) {
            self.camera = camera
            self.selectedThreadUUID = selectedThreadUUID
            self.selectedRecordType = selectedRecordType
            self.highlightThreadUUID = highlightThreadUUID
        }
    }
    
    func makeCoordinator() -> Coordinator {
        Coordinator(
            camera: $camera,
            selectedThreadUUID: $selectedThreadUUID,
            selectedRecordType: $selectedRecordType,
            highlightThreadUUID: $highlightThreadUUID
        )
    }
    
    func makeNSView(context: Context) -> EventListDetailSplitContainerViewMac {
        let container = EventListDetailSplitContainerViewMac()
        let view = container.listView
        view.records = records
        view.threads = threads
        view.selectedThreadUUID = selectedThreadUUID
        view.selectedRecordType = selectedRecordType
        view.highlightThreadUUID = highlightThreadUUID
        view.showBorder = showBorder
        view.scrollMultiplier = scrollMultiplier
        view.isLoading = isLoading
        view.onRefreshRequested = onRefreshRequested

        // 点击行矩形：展开 DetailView（分割线动画上移至中线）
        view.onRecordRectTap = { [weak container] _, _ in
            container?.showDetail(animated: true)
        }

        view.onCameraChanged = { newCamera in
            guard !context.coordinator.isApplyingFromSwiftUI else { return }
            DispatchQueue.main.async {
                context.coordinator.camera.wrappedValue = newCamera
            }
        }
        view.onFilterChanged = { newThreadUUID, newType in
            guard !context.coordinator.isApplyingFilterFromSwiftUI else { return }
            DispatchQueue.main.async {
                context.coordinator.selectedThreadUUID.wrappedValue = newThreadUUID
                context.coordinator.selectedRecordType.wrappedValue = newType
            }
        }

        view.onHighlightChanged = { newUUID in
            guard !context.coordinator.isApplyingHighlightFromSwiftUI else { return }
            DispatchQueue.main.async {
                context.coordinator.highlightThreadUUID.wrappedValue = newUUID
            }
        }
        
        // 不在这里设置第一响应者，而是在 viewDidMoveToWindow 中处理
        
        return container
    }
    
    func updateNSView(_ nsView: EventListDetailSplitContainerViewMac, context: Context) {
        let listView = nsView.listView
        listView.records = records
        listView.threads = threads
        listView.showBorder = showBorder
        listView.scrollMultiplier = scrollMultiplier
        listView.isLoading = isLoading
        listView.onRefreshRequested = onRefreshRequested

        // 点击行矩形：展开 DetailView（分割线动画上移至中线）
        listView.onRecordRectTap = { [weak nsView] _, _ in
            nsView?.showDetail(animated: true)
        }
        
        if !listView.isMagnifying && !listView.isPanning && listView.camera != camera {
            context.coordinator.isApplyingFromSwiftUI = true
            listView.setCameraFromExternal(camera, animated: false)
            context.coordinator.isApplyingFromSwiftUI = false
        }
        
        if !listView.isHudDropdownOpen && (listView.selectedThreadUUID != selectedThreadUUID || listView.selectedRecordType != selectedRecordType) {
            context.coordinator.isApplyingFilterFromSwiftUI = true
            listView.selectedThreadUUID = selectedThreadUUID
            listView.selectedRecordType = selectedRecordType
            context.coordinator.isApplyingFilterFromSwiftUI = false
        }

        if !listView.isHudDropdownOpen && listView.highlightThreadUUID != highlightThreadUUID {
            context.coordinator.isApplyingHighlightFromSwiftUI = true
            listView.highlightThreadUUID = highlightThreadUUID
            context.coordinator.isApplyingHighlightFromSwiftUI = false
        }
        listView.needsDisplay = true  // 触发重绘
    }
}

/// macOS平台：自定义绘制视图
/// 功能：在一个 NSView 中批量绘制所有 EventEntity，支持手动滚动
class EventListDrawViewMac: NSView {
    // MARK: - Zoom / World coordinates (macOS)
    fileprivate private(set) var zoomScale: CGFloat = 1.0
    /// 缩放语义锁定：锁定时 magnify 仍会改变 zoomScale（画面缩放），但“语义缩放”冻结在锁定瞬间
    fileprivate private(set) var isZoomLocked: Bool = false
    /// 锁定时冻结的“语义缩放比例”（FeatureScale）
    private var lockedFeatureZoomScale: CGFloat = 1.0
    /// 解锁过渡：临时覆盖的 FeatureScale（用于从 lockedFeatureZoomScale 平滑补齐到 zoomScale）
    private var featureZoomScaleOverride: CGFloat? = nil
    /// 语义缩放口径（FeatureScale）：优先使用 override；否则锁定时使用冻结值；未锁定时与 zoomScale 同步
    private var featureZoomScale: CGFloat { featureZoomScaleOverride ?? (isZoomLocked ? lockedFeatureZoomScale : zoomScale) }
    private let minZoomScale: CGFloat = 0.10
    private let maxZoomScale: CGFloat = 2.00
    fileprivate private(set) var isMagnifying: Bool = false
    fileprivate private(set) var isPanning: Bool = false
    private var contentOffsetX: CGFloat = 0
    var onCameraChanged: ((EventListCamera) -> Void)? = nil

    // MARK: - Unlock FeatureScale tween (macOS)
    private var unlockFeatureTimer: Timer? = nil
    private var unlockFeatureStartTime: TimeInterval = 0
    private let unlockFeatureDuration: TimeInterval = 0.20
    private var unlockFeatureFrom: CGFloat = 1.0
    private var unlockFeatureTo: CGFloat = 1.0
    private var isUnlockFeatureTweenActive: Bool { unlockFeatureTimer != nil }
    private var isListGesturesDisabledDuringUnlockTween: Bool {
        eventListDisableListGesturesDuringUnlockTween && isUnlockFeatureTweenActive
    }
    
    // MARK: - HUD (macOS, screen-space) - TopBar “栏目” (CanvasUI 方案A)
    private let canvasHudID: CanvasUIID = CanvasUIID(raw: "eventlist.hud")
    private var canvasHudRuntime: CanvasUIRuntime = CanvasUIRuntime()
    fileprivate var isHudDropdownOpen: Bool { canvasHudIsDropdownOpen() }
    
    /// 顶部栏目在屏幕坐标中的“基准尺寸”（用于分区：栏目独占区域 + 列表视口从栏目底边开始）
    private let hudBarSize: CGSize = CGSize(width: 680, height: 40)
    
    /// 分区：列表视口在屏幕坐标中的 top（等于顶部栏目外框底边）
    /// - macOS 本 view 为 flipped 坐标系，顶部从 y=0 开始向下增加，与 iOS 一致
    private func listViewportTopYScreen() -> CGFloat {
        8 + hudBarSize.height
    }

    private func canvasHudIsDropdownOpen() -> Bool {
        let st = canvasHudRuntime.getState(canvasHudID, EventListCanvasHud.State.self) { .init() }
        return st.dropdown != .none
    }

    private func canvasHudEnv() -> CanvasUIEnv {
        CanvasUIEnv(bounds: bounds, safeInsets: .zero, appearance: canvasUIAppearance())
    }

    private func canvasUIAppearance() -> CanvasUIAppearance {
        let best = effectiveAppearance.bestMatch(from: [.darkAqua, .aqua])
        if best == .darkAqua { return .dark }
        if best == .aqua { return .light }
        return .unspecified
    }

    private func makeCanvasHud(onAction: @escaping (EventListCanvasHud.Action) -> Void) -> EventListCanvasHud {
        EventListCanvasHud(
            id: canvasHudID,
            model: .init(
                barSize: hudBarSize,
                align: .center,
                useRoundedCorners: false,
                zoomScale: zoomScale,
                isZoomLocked: isZoomLocked,
                threads: threads,
                selectedThreadUUID: selectedThreadUUID,
                highlightThreadUUID: highlightThreadUUID,
                selectedRecordType: selectedRecordType,
                isLoading: isLoading
            ),
            onAction: onAction
        )
    }

    private func handleCanvasHudAction(_ action: EventListCanvasHud.Action) {
        switch action {
        case .none:
            break
        case .reset:
            setCameraFromExternal(.default, animated: false)
        case .refresh:
            if !isLoading { onRefreshRequested?() }
        case .toggleZoomLock:
            setZoomLocked(!isZoomLocked, source: "hud")
        case .toggleThreadDropdown, .toggleHighlightThreadDropdown, .toggleTypeDropdown, .closeDropdown, .threadPageUp, .threadPageDown:
            break
        case .selectThread(let uuid):
            selectedThreadUUID = uuid
            onFilterChanged?(selectedThreadUUID, selectedRecordType)
        case .selectHighlightThread(let uuid):
            highlightThreadUUID = uuid
            onHighlightChanged?(highlightThreadUUID)
        case .selectType(let t):
            selectedRecordType = t
            onFilterChanged?(selectedThreadUUID, selectedRecordType)
        }
        needsDisplay = true
    }

    private func setZoomLocked(_ locked: Bool, source: String) {
        guard locked != isZoomLocked else { return }
        if locked {
            // 锁定开启：冻结“当前语义缩放状态”（若处于解锁过渡中，则以 override 为准）
            let currentFeature = featureZoomScale
            stopUnlockFeatureTween()
            lockedFeatureZoomScale = max(minZoomScale, min(maxZoomScale, currentFeature))
            isZoomLocked = true
        } else {
            // 解锁：启动一次性补齐 tween，让语义从冻结值平滑过渡到当前 zoomScale
            let from = lockedFeatureZoomScale
            let to = zoomScale
            isZoomLocked = false
            startUnlockFeatureTween(from: from, to: to)
        }

        if !isZoomLocked {
            // 解锁：若当前已缩小进入 laneMode，则对齐到 laneModeMinOffsetX（方向2语义）
            let minX = laneModeMinOffsetX()
            if minX < -0.0001 { contentOffsetX = minX }
        }
        clampOffsetsToBounds()
        pinnedTopRecordUUIDs = computePinnedTopCandidates()
        pinnedBottomRecordUUIDs = computePinnedBottomCandidates()

        Debugger.log(
            "🔒 zoomLock(macOS) | \(source) | locked=\(isZoomLocked) | render=\(String(format: "%.4f", zoomScale)) feature=\(String(format: "%.4f", featureZoomScale)) offset=(\(String(format: "%.2f", contentOffsetX)), \(String(format: "%.2f", contentOffset)))"
        )
        onCameraChanged?(camera)
        needsDisplay = true
    }

    @discardableResult
    private func dispatchCanvasHudPointer(
        phase: CanvasPointerPhase,
        location: CGPoint,
        delta: CGPoint = .zero
    ) -> Bool {
        let env = canvasHudEnv()
        let element = makeCanvasHud(onAction: { [weak self] action in self?.handleCanvasHudAction(action) })
        let frame = element.layout(env: env, rt: canvasHudRuntime)
        return element.handle(CanvasPointerEvent(id: 0, phase: phase, location: location, delta: delta, flags: 0), frame: frame, env: env, rt: canvasHudRuntime)
    }
    
    var selectedThreadUUID: String? = nil { didSet { needsDisplay = true } }
    var selectedRecordType: Record.RecordType? = nil { didSet { needsDisplay = true } }
    /// Thread 高亮单一真源（来自 RecordList/@AppStorage），不影响筛选，仅用于渲染置灰
    var highlightThreadUUID: String? = nil { didSet { needsDisplay = true } }
    var onFilterChanged: ((String?, Record.RecordType?) -> Void)? = nil
    var onHighlightChanged: ((String?) -> Void)? = nil
    /// 行矩形点击回调（非圆圈）：用于展开 DetailView
    var onRecordRectTap: ((Int, Record) -> Void)? = nil
    
    // MARK: - Row tap semantics (macOS)
    /// 用 mouseUp 的小位移判定 click，避免拖拽滚动时误触发行点击
    private var rowTapCandidateIndex: Int? = nil
    private var rowTapCandidateUUID: String? = nil
    private var rowTapBeginPoint: CGPoint = .zero
    private var rowTapHasDragged: Bool = false
    private let rowTapMoveThreshold: CGFloat = 6
    
    /// 顶部栏“刷新”回调（由 SwiftUI 提供具体实现）
    var onRefreshRequested: (() -> Void)? = nil
    /// 刷新中：用于 HUD 按钮禁用态展示
    var isLoading: Bool = false { didSet { needsDisplay = true } }
    
    // MARK: - HUD press/scroll state
    // 已迁移到 CanvasUIRuntime 的 retained state（EventListCanvasHud.State）
    
    private func drawHUDScreenSpace(context: CGContext) {
        canvasHudRuntime.beginFrame()
        let env = canvasHudEnv()
        let element = makeCanvasHud(onAction: { [weak self] action in self?.handleCanvasHudAction(action) })
        let barFrame = element.layout(env: env, rt: canvasHudRuntime)
        element.draw(ctx: CanvasUIRenderContext(cg: context, env: env), frame: barFrame, rt: canvasHudRuntime)
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        needsDisplay = true
    }

    // MARK: - Horizontal bounce / pan (macOS)
    private var offsetXTimer: Timer? = nil
    private var offsetXAnimStartTime: TimeInterval = 0
    private let offsetXAnimDuration: TimeInterval = 0.28
    private var offsetXAnimFrom: CGFloat = 0
    private var offsetXAnimTo: CGFloat = 0
    private var scrollEndDebounceTimer: Timer? = nil
    private var panStartOffset: CGPoint = .zero

    private lazy var panGestureRecognizer: NSPanGestureRecognizer = {
        let r = NSPanGestureRecognizer(target: self, action: #selector(handlePan(_:)))
        return r
    }()

    /// 方案A：当 viewport 尺寸未就绪（例如 bounds/width=0）时，外部 camera 不立即 apply，
    /// 而是缓存，等待 layout 后再 apply 一次，避免 clampOffsetsToBounds() 把 offsetX 夹成 0 并回写持久化。
    private var pendingExternalCamera: EventListCamera? = nil
    private var isApplyingDeferredExternalCamera: Bool = false

    /// 相机（对外“单一真源”）
    var camera: EventListCamera {
        get { EventListCamera(scale: zoomScale, offset: CGPoint(x: contentOffsetX, y: contentOffset)) }
        set { applyCamera(newValue) }
    }

    private var zoomTimer: Timer? = nil
    private var zoomAnimStartTime: TimeInterval = 0
    private let zoomAnimDuration: TimeInterval = 0.28
    private var zoomAnimFromScale: CGFloat = 1.0
    private var zoomAnimToScale: CGFloat = 1.0
    private var zoomAnimAnchorScreen: CGPoint = .zero
    private var zoomAnimAnchorWorld: CGPoint = .zero

    private func viewportScreenSize() -> CGSize {
        let w = customWidth ?? bounds.width
        let fullH = customHeight ?? bounds.height
        let top = listViewportTopYScreen()
        return CGSize(width: w, height: max(0, fullH - top))
    }

    private func isViewportReady() -> Bool {
        let s = viewportScreenSize()
        return s.width > 1 && s.height > 1
    }

    override func layout() {
        super.layout()

        // magnify 交互中不回放外部 camera，避免抢写
        if isMagnifying { return }
        if isApplyingDeferredExternalCamera { return }

        guard isViewportReady(), let cam = pendingExternalCamera else { return }
        pendingExternalCamera = nil

        isApplyingDeferredExternalCamera = true
        Debugger.log(
            "📷 applyDeferredExternalCamera(macOS) | scale=\(String(format: "%.4f", cam.scale)) offset=(\(String(format: "%.2f", cam.offset.x)), \(String(format: "%.2f", cam.offset.y))) | customW=\(String(format: "%.1f", (customWidth ?? -1))) boundsW=\(String(format: "%.1f", bounds.width))"
        )
        setCameraFromExternal(cam, animated: false)
        isApplyingDeferredExternalCamera = false
    }

    private func viewportWorldSize() -> CGSize {
        let s = max(zoomScale, 0.0001)
        let screen = viewportScreenSize()
        return CGSize(width: screen.width / s, height: screen.height / s)
    }

    private func screenToWorld(_ p: CGPoint) -> CGPoint {
        worldTransformForCurrentViewport().screenToWorld(p)
    }

    /// laneMode 下相机 X 的最小值（方向2：缩放强制左对齐，macOS）
    /// - 目标：保证 lane0 节点圆点不被 viewport 左侧裁切
    private func laneModeMinOffsetX() -> CGFloat {
        let perLevelW = indentWorldPerLevel()
        let laneMode = (featureZoomScale < 0.999 && perLevelW > 0.0001)
        guard laneMode else { return 0 }

        let s = max(zoomScale, 0.0001)
        let nodeRadiusPx: CGFloat = 2.5
        let edgePaddingPx: CGFloat = 0.5
        let minCenterPx: CGFloat = nodeRadiusPx + edgePaddingPx
        let minCenterW: CGFloat = minCenterPx / s

        let gapW = laneToCardGapWorld()
        let lanePanelShiftW = gapW
        let baseLeftW: CGFloat = 12
        let lane0RawX: CGFloat = baseLeftW - gapW - lanePanelShiftW
        return lane0RawX - minCenterW
    }

    private func clampOffsetsToBounds() {
        let maxOffsetY = max(0, calculateTotalHeight() - viewportWorldSize().height)
        if contentOffset > maxOffsetY { contentOffset = maxOffsetY }
        if contentOffset < 0 { contentOffset = 0 }

        let viewportW = viewportScreenSize().width
        let viewportWorldW = viewportWorldSize().width
        let contentWorldW = contentWorldWidth()
        // 方案A：viewportW 未就绪时不要做 X clamp（否则会把 offsetX 夹成 0，污染持久化）
        if viewportW <= 1 {
            return
        }
        // 方向2：laneMode 下缩放强制左对齐（minX 由 lane0 可见性推导）
        let minX: CGFloat = laneModeMinOffsetX()
        let maxX: CGFloat = max(0, contentWorldW - viewportWorldW)
        contentOffsetX = max(minX, min(contentOffsetX, maxX))
    }

    private func rubberBandScale(_ raw: CGFloat) -> CGFloat {
        if raw < minZoomScale {
            let excess = minZoomScale - raw
            let rubber = excess / (1 + excess * 6.0)
            return minZoomScale - rubber
        }
        if raw > maxZoomScale {
            let excess = raw - maxZoomScale
            let rubber = excess / (1 + excess * 6.0)
            return maxZoomScale + rubber
        }
        return raw
    }

    private func stopZoomTimer() {
        zoomTimer?.invalidate()
        zoomTimer = nil
    }

    private func stopUnlockFeatureTween() {
        unlockFeatureTimer?.invalidate()
        unlockFeatureTimer = nil
        featureZoomScaleOverride = nil
    }

    private func startUnlockFeatureTween(from: CGFloat, to: CGFloat) {
        stopUnlockFeatureTween()
        let f = max(0.0001, from)
        let t = max(0.0001, to)
        guard abs(f - t) > 0.0005 else { return }

        unlockFeatureStartTime = Date.timeIntervalSinceReferenceDate
        unlockFeatureFrom = f
        unlockFeatureTo = t
        featureZoomScaleOverride = f
        unlockFeatureTimer = Timer.scheduledTimer(withTimeInterval: 1.0 / 60.0, repeats: true) { [weak self] _ in
            self?.stepUnlockFeatureTween()
        }
    }

    private func stepUnlockFeatureTween() {
        let elapsed = max(0, Date.timeIntervalSinceReferenceDate - unlockFeatureStartTime)
        let tt = max(0, min(1, elapsed / unlockFeatureDuration))
        let x = CGFloat(tt)
        let eased = x * x * (3 - 2 * x) // smoothstep
        featureZoomScaleOverride = unlockFeatureFrom + (unlockFeatureTo - unlockFeatureFrom) * eased
        needsDisplay = true

        if tt >= 1 {
            stopUnlockFeatureTween() // 清空 override，回到 featureZoomScale==zoomScale
            needsDisplay = true
        }
    }

    private func setZoomScaleKeepingAnchor(_ newScale: CGFloat, anchorScreen: CGPoint, anchorWorld: CGPoint) {
        zoomScale = max(0.0001, newScale)
        if isZoomLocked {
            // 锁定：像缩放图片一样，仅按 pinch 锚点缩放（不走 laneMode 的“方向2强制左对齐”语义）
            contentOffsetX = anchorWorld.x - anchorScreen.x / zoomScale
        } else {
            // 方向2：laneMode 下缩放强制 X 左对齐（牺牲 magnify/pinch 的 X 锚点稳定性）
            let minX = laneModeMinOffsetX()
            if minX < -0.0001 {
                contentOffsetX = minX
            } else {
                contentOffsetX = anchorWorld.x - anchorScreen.x / zoomScale
            }
        }
        contentOffset = anchorWorld.y - anchorScreen.y / zoomScale
        clampOffsetsToBounds()
        onCameraChanged?(camera)
        needsDisplay = true
    }

    /// 外部设置相机（例如 SwiftUI 复位/持久化恢复）
    func setCameraFromExternal(_ camera: EventListCamera, animated: Bool) {
        let targetScale = max(minZoomScale, min(maxZoomScale, camera.scale))
        let anchor = CGPoint(x: bounds.midX, y: bounds.midY)
        // 方案A：viewport 未就绪时不 apply，不 clamp，不回写；等待 layout() 回放
        if !isViewportReady() {
            pendingExternalCamera = camera
            Debugger.log(
                "📷 deferExternalCamera(macOS) | reason=viewportNotReady | input scale=\(String(format: "%.4f", camera.scale)) offset=(\(String(format: "%.2f", camera.offset.x)), \(String(format: "%.2f", camera.offset.y))) | targetScale=\(String(format: "%.4f", targetScale)) | customW=\(String(format: "%.1f", (customWidth ?? -1))) boundsW=\(String(format: "%.1f", bounds.width))"
            )
            return
        }
        stopZoomTimer()
        stopOffsetXTimer()
        scrollEndDebounceTimer?.invalidate()
        if animated {
            // 仅对 scale 做动画；offset 直接采用外部值（避免不同锚点重算 offset 造成抖动）
            let anchorWorld = CGPoint(x: camera.offset.x + anchor.x / max(targetScale, 0.0001),
                                      y: camera.offset.y + anchor.y / max(targetScale, 0.0001))
            zoomAnimStartTime = Date.timeIntervalSinceReferenceDate
            zoomAnimFromScale = zoomScale
            zoomAnimToScale = targetScale
            zoomAnimAnchorScreen = anchor
            zoomAnimAnchorWorld = anchorWorld
            zoomTimer = Timer.scheduledTimer(withTimeInterval: 1.0 / 60.0, repeats: true) { [weak self] _ in
                self?.stepZoomBounce()
            }
        } else {
            zoomScale = targetScale
            contentOffsetX = camera.offset.x
            contentOffset = camera.offset.y
            clampOffsetsToBounds()
            onCameraChanged?(self.camera)
            needsDisplay = true
        }
    }

    private func applyCamera(_ camera: EventListCamera) {
        // 方案A：viewport 未就绪时不 apply，不 clamp，不回写；等待 layout() 回放
        if !isViewportReady() {
            pendingExternalCamera = camera
            Debugger.log(
                "📷 deferApplyCamera(macOS) | reason=viewportNotReady | input scale=\(String(format: "%.4f", camera.scale)) offset=(\(String(format: "%.2f", camera.offset.x)), \(String(format: "%.2f", camera.offset.y))) | customW=\(String(format: "%.1f", (customWidth ?? -1))) boundsW=\(String(format: "%.1f", bounds.width))"
            )
            return
        }

        stopOffsetXTimer()
        scrollEndDebounceTimer?.invalidate()

        let clampedScale = max(minZoomScale, min(maxZoomScale, camera.scale))
        zoomScale = max(0.0001, clampedScale)
        contentOffsetX = camera.offset.x
        contentOffset = camera.offset.y
        clampOffsetsToBounds()
        onCameraChanged?(self.camera)
        needsDisplay = true
    }

    private func startZoomBounceIfNeeded(anchorScreen: CGPoint) {
        let target = max(minZoomScale, min(maxZoomScale, zoomScale))
        guard abs(target - zoomScale) > 0.0005 else { return }

        stopZoomTimer()
        zoomAnimStartTime = Date.timeIntervalSinceReferenceDate
        zoomAnimFromScale = zoomScale
        zoomAnimToScale = target
        zoomAnimAnchorScreen = anchorScreen
        zoomAnimAnchorWorld = screenToWorld(anchorScreen)

        zoomTimer = Timer.scheduledTimer(withTimeInterval: 1.0 / 60.0, repeats: true) { [weak self] _ in
            self?.stepZoomBounce()
        }
    }

    private func stepZoomBounce() {
        let now = Date.timeIntervalSinceReferenceDate
        let elapsed = max(0, now - zoomAnimStartTime)
        let t = max(0, min(1, elapsed / zoomAnimDuration))

        let zeta: CGFloat = 0.82
        let omega0: CGFloat = 14.0
        let wd = omega0 * sqrt(max(0.0001, 1 - zeta * zeta))
        let tt = CGFloat(elapsed)
        let expTerm = exp(-zeta * omega0 * tt)
        let c = cos(wd * tt)
        let s = sin(wd * tt)
        let inv = zeta / sqrt(max(0.0001, 1 - zeta * zeta))
        let step = 1 - expTerm * (c + inv * s)

        let scaleNow = zoomAnimFromScale + (zoomAnimToScale - zoomAnimFromScale) * step
        setZoomScaleKeepingAnchor(scaleNow, anchorScreen: zoomAnimAnchorScreen, anchorWorld: zoomAnimAnchorWorld)

        if t >= 1 {
            stopZoomTimer()
            setZoomScaleKeepingAnchor(zoomAnimToScale, anchorScreen: zoomAnimAnchorScreen, anchorWorld: zoomAnimAnchorWorld)
        }
    }

    // MARK: - Thread hierarchy / indentation (macOS)
    /// Thread 列表（用于按“最近更新的靠左”进行缩进；若为空则所有记录视为 level=0）
    var threads: [Thread] = [] {
        didSet {
            rebuildThreadLevelsCache()
            rebuildRecordLevelsCache()
            needsDisplay = true
        }
    }

    /// 缩进参数：在最小缩放时，每级缩进的屏幕像素（px）
    private let maxIndentPxPerLevelAtMinScale: CGFloat = 50
    private var lastActivityByThreadUUID: [String: String] = [:]
    private var levelByThreadUUID: [String: Int] = [:]
    private var levelByRecordIndex: [Int: Int] = [:]
    /// 避免刷屏：仅当缩进诊断信息变化时输出
    private var lastIndentDiagnostics: (threads: Int, anyParent: Bool, records: Int, recordsWithRefs: Int, maxLevel: Int)? = nil

    // MARK: - Lane diagnostics (macOS)
    /// 泳道诊断：仅在缩小进入泳道模式时输出（避免刷屏）
    private var laneDiagWasActive: Bool = false
    private var laneDiagLastBucket: Int? = nil              // scale*1000 bucket
    private var laneDiagLastLaneCount: Int? = nil
    private var laneDiagLastFirstLaneUUID: String? = nil
    private var laneDiagLastFirstLaneCount: Int? = nil

    var records: [Record] = [] {
        didSet {
            // records 更新（筛选/刷新/插删）后：重建 uuid->index 映射，并收敛交互状态（根治 index 过期）
            var tmpIndexByUUID: [String: Int] = [:]
            tmpIndexByUUID.reserveCapacity(records.count)
            for (i, r) in records.enumerated() {
                if tmpIndexByUUID[r.uuid] == nil {
                    tmpIndexByUUID[r.uuid] = i
                } else {
                    Debugger.error("🧨 duplicateRecordUUID(macOS) | uuid=\(r.uuid) firstIndex=\(tmpIndexByUUID[r.uuid] ?? -1) dupIndex=\(i)")
                }
            }
            recordIndexByUUID = tmpIndexByUUID
            let currentUUIDs = Set(recordIndexByUUID.keys)

            // 收敛：selected/pinned/anchored/anchorStack 只保留仍存在于当前 records 的 uuid
            selectedRecordUUIDs = selectedRecordUUIDs.intersection(currentUUIDs)
            pinnedTopRecordUUIDs = pinnedTopRecordUUIDs.filter { currentUUIDs.contains($0) }
            pinnedBottomRecordUUIDs = pinnedBottomRecordUUIDs.filter { currentUUIDs.contains($0) }
            anchorStack = anchorStack.filter { currentUUIDs.contains($0.uuid) }

            if let a = anchoredRecordUUID, !currentUUIDs.contains(a) {
                anchoredRecordUUID = nil
                anchoredEdge = .none
            }
            if let ls = linkingState, !currentUUIDs.contains(ls.sourceUUID) {
                linkingState = nil
            }
            if !circleLineStates.isEmpty {
                circleLineStates = circleLineStates.filter { currentUUIDs.contains($0.value.circleRecordUUID) }
            }

            rebuildDisplayModel()
            // displayModel rebuild 后再刷新 pinned 集合（依赖 recordIndexToDisplayIndex/contentRect）
            pinnedTopRecordUUIDs = computePinnedTopCandidates()
            pinnedBottomRecordUUIDs = computePinnedBottomCandidates()
            rebuildThreadLevelsCache()
            rebuildRecordLevelsCache()
            updateContentSize()
            needsDisplay = true
        }
    }

    // MARK: - Date header rows (display model)
    private typealias DisplayItem = EventListDisplayItem
    
    private let dateHeaderHeight: CGFloat = 24
    private var displayItems: [DisplayItem] = []
    private var displayBaseMinY: [CGFloat] = []
    private var recordIndexToDisplayIndex: [Int: Int] = [:]
    private var cachedTotalHeight: CGFloat = 0
    
    private func displayItemHeight(_ item: DisplayItem) -> CGFloat {
        switch item {
        case .dateHeader: return dateHeaderHeight
        case .record: return EventEntity.itemHeight
        }
    }
    
    private func rebuildDisplayModel() {
        displayItems.removeAll(keepingCapacity: true)
        displayBaseMinY.removeAll(keepingCapacity: true)
        recordIndexToDisplayIndex.removeAll(keepingCapacity: true)
        cachedTotalHeight = 0
        
        guard !records.isEmpty else { return }
        
        var currentDayKey: String? = nil
        for i in stride(from: records.count - 1, through: 0, by: -1) {
            let key = dayKey(from: records[i])
            if key != currentDayKey {
                displayItems.append(.dateHeader(formatDayKey(key)))
                currentDayKey = key
            }
            displayItems.append(.record(i))
        }
        
        let edgePadding: CGFloat = 12
        var y: CGFloat = edgePadding
        for (displayIndex, item) in displayItems.enumerated() {
            displayBaseMinY.append(y)
            if case .record(let recordIndex) = item {
                recordIndexToDisplayIndex[recordIndex] = displayIndex
            }
            y += displayItemHeight(item) + EventEntity.itemSpacing
        }
        if !displayItems.isEmpty { y -= EventEntity.itemSpacing }
        cachedTotalHeight = y + edgePadding
    }

    private func rebuildThreadLevelsCache() {
        lastActivityByThreadUUID.removeAll(keepingCapacity: true)
        levelByThreadUUID.removeAll(keepingCapacity: true)

        for t in threads {
            lastActivityByThreadUUID[t.uuid] = t.createdAt
        }
        for r in records {
            guard let refs = r.threadRefs, !refs.isEmpty else { continue }
            for uuid in refs {
                let current = lastActivityByThreadUUID[uuid]
                if current == nil || r.time > (current ?? "") {
                    lastActivityByThreadUUID[uuid] = r.time
                }
            }
        }
        let sorted = threads.sorted { a, b in
            let ta = lastActivityByThreadUUID[a.uuid] ?? a.createdAt
            let tb = lastActivityByThreadUUID[b.uuid] ?? b.createdAt
            if ta != tb { return ta > tb }
            if a.createdAt != b.createdAt { return a.createdAt > b.createdAt }
            return a.title < b.title
        }
        for (idx, t) in sorted.enumerated() {
            // 方案一（无Thread泳道放最左）：为无Thread预留 level=0，真实 Thread 从 level=1 开始
            levelByThreadUUID[t.uuid] = idx + 1
        }
    }

    private func rebuildRecordLevelsCache() {
        rebuildThreadLevelsCache()

        levelByRecordIndex.removeAll(keepingCapacity: true)
        guard !records.isEmpty else { return }
        var recordsWithRefs = 0
        for (i, r) in records.enumerated() {
            let level: Int = {
                guard let refs = r.threadRefs, !refs.isEmpty else { return 0 }
                recordsWithRefs += 1
                let knownLevels = refs.compactMap { levelByThreadUUID[$0] }
                // refs 全部失效（threads 中找不到）：归入“无Thread泳道”（level=0）
                guard !knownLevels.isEmpty else { return 0 }
                return knownLevels.max() ?? 0
            }()
            levelByRecordIndex[i] = level
        }

        let anyParent = threads.contains(where: { $0.parentUUID != nil })
        let maxLevel = levelByRecordIndex.values.max() ?? 0
        let diag = (threads: threads.count, anyParent: anyParent, records: records.count, recordsWithRefs: recordsWithRefs, maxLevel: maxLevel)
        if lastIndentDiagnostics == nil
            || lastIndentDiagnostics?.threads != diag.threads
            || lastIndentDiagnostics?.anyParent != diag.anyParent
            || lastIndentDiagnostics?.records != diag.records
            || lastIndentDiagnostics?.recordsWithRefs != diag.recordsWithRefs
            || lastIndentDiagnostics?.maxLevel != diag.maxLevel
        {
            lastIndentDiagnostics = diag
            Debugger.log("🧵 IndentDiag(macOS) | threads=\(diag.threads) anyParent=\(diag.anyParent) | records=\(diag.records) recordsWithThreadRefs=\(diag.recordsWithRefs) | maxLevel=\(diag.maxLevel)")
            for i in 0..<min(5, records.count) {
                let refs = records[i].threadRefs ?? []
                let lvl = levelByRecordIndex[i] ?? 0
                Debugger.log("🧵 IndentSample(macOS) | record[\(i)] refs=\(refs) -> level=\(lvl)")
            }
        }
    }

    private func indentWorldPerLevel() -> CGFloat {
        let s = max(featureZoomScale, 0.0001)
        if s >= 0.999 { return 0 }
        let denom = max(0.0001, 1 - minZoomScale)
        let t = max(0, min(1, (1 - s) / denom))
        let indentPx = maxIndentPxPerLevelAtMinScale * t
        return indentPx / s
    }

    private func indentWorld(for recordIndex: Int) -> CGFloat {
        let perLevel = indentWorldPerLevel()
        if perLevel <= 0.0001 { return 0 }
        let level = levelByRecordIndex[recordIndex] ?? 0
        // card 只做 level 缩进；lane→card gap 通过泳道线左移实现（见 draw(_:) 的 laneX）
        return CGFloat(level) * perLevel
    }

    private func contentWorldWidth() -> CGFloat {
        let viewportW = viewportScreenSize().width
        guard viewportW > 0 else { return viewportW }
        let maxLevel = levelByRecordIndex.values.max() ?? 0
        let perLevel = indentWorldPerLevel()
        if perLevel <= 0.0001 { return viewportW }
        return viewportW + CGFloat(maxLevel) * perLevel
    }

    /// 泳道“左侧露出区域”的基准宽度（屏幕像素语义，macOS）
    /// - scale>=100%：返回 0（不允许向左露出）
    /// - scale<100% 且开始缩进：返回固定 10px 对应的 world 宽度
    /// - Note: 该值目前同时用于
    ///   1) 相机 X 方向允许的负 offset 范围（纯相机露出 lane panel）
    ///   2) 泳道线额外左移到 world 负 X（lanePanelShiftW）
    private func laneToCardGapWorld() -> CGFloat {
        let s = max(featureZoomScale, 0.0001)
        if s >= 0.999 { return 0 }
        let gapPx: CGFloat = 10
        return gapPx / s
    }
    
    private func dayKey(from record: Record) -> String {
        let t = record.time
        guard t.count >= 8 else { return "" }
        return String(t.prefix(8))
    }
    
    private func formatDayKey(_ key: String) -> String {
        guard key.count == 8 else { return key }
        let y = key.prefix(4)
        let m = key.dropFirst(4).prefix(2)
        let d = key.suffix(2)
        return "\(y)-\(m)-\(d)"
    }
    
    private func contentRectForRecordIndex(_ recordIndex: Int, in drawingBounds: CGRect, offset: CGFloat) -> CGRect? {
        guard let displayIndex = recordIndexToDisplayIndex[recordIndex],
              displayIndex >= 0,
              displayIndex < displayItems.count,
              displayIndex < displayBaseMinY.count else { return nil }
        guard case .record = displayItems[displayIndex] else { return nil }
        // 世界坐标：自然 y 不随滚动偏移变化（滚动通过 contentOffset + CTM 平移实现）
        let itemMinY = drawingBounds.minY + displayBaseMinY[displayIndex]
        let dx = indentWorld(for: recordIndex)
        return CGRect(x: drawingBounds.minX + 12 + dx, y: itemMinY, width: drawingBounds.width - 24, height: EventEntity.itemHeight)
    }
    
    private func displayIndexAtContentY(_ contentY: CGFloat) -> Int? {
        guard !displayBaseMinY.isEmpty else { return nil }
        var lo = 0
        var hi = displayBaseMinY.count - 1
        var best: Int? = nil
        while lo <= hi {
            let mid = (lo + hi) / 2
            if displayBaseMinY[mid] <= contentY {
                best = mid
                lo = mid + 1
            } else {
                hi = mid - 1
            }
        }
        guard let idx = best, idx >= 0, idx < displayItems.count else { return nil }
        let maxY = displayBaseMinY[idx] + displayItemHeight(displayItems[idx])
        return (contentY <= maxY) ? idx : nil
    }

    // MARK: - Anchor Stack Helpers (macOS)
    private func pushSelected(_ uuid: String) {
        anchorStack.append(AnchorLayer(type: .selected, uuid: uuid))
        updateAnchoringFromStack(reason: "选中入栈(多选)")
    }
    private func popSelected(_ uuid: String) {
        let before = anchorStack
        anchorStack.removeAll { $0.type == .selected && $0.uuid == uuid }
        if before.count != anchorStack.count {
            logAnchorStack(tag: "选中出栈(多选)")
            updateAnchoringFromStack(reason: "选中出栈(多选)")
        }
    }
    private func pushLinking(_ uuid: String) {
        anchorStack.append(AnchorLayer(type: .linking, uuid: uuid))
        updateAnchoringFromStack(reason: "连线入栈")
    }
    private func popLinking(_ uuid: String) {
        let before = anchorStack
        if let lastIdx = anchorStack.lastIndex(where: { $0.type == .linking && $0.uuid == uuid }) {
            anchorStack.remove(at: lastIdx)
        }
        if before.count != anchorStack.count {
            logAnchorStack(tag: "连线出栈")
            updateAnchoringFromStack(reason: "连线出栈")
        }
    }
    private func logAnchorStack(tag: String) {
        if anchorStack.isEmpty {
            Debugger.log("🧱 [锚定栈](macOS) \(tag): <empty>")
            return
        }
        let items = anchorStack.enumerated().map { (i, layer) -> String in
            let t = (layer.type == .linking) ? "linking" : "selected"
            return "#\(i): (\(t), uuid=\(String(layer.uuid.prefix(8)))…)"
        }.joined(separator: " | ")
        Debugger.log("🧱 [锚定栈](macOS) \(tag): \(items)")
    }

    private func updateAnchoringFromStack(reason: String) {
        let prevUUID = anchoredRecordUUID
        let prevEdge = anchoredEdge

        // 根据栈从底到顶去重提取索引，最后一个为最高优先级
        var orderedByPriority: [String] = []
        for layer in anchorStack {
            if !orderedByPriority.contains(layer.uuid) {
                orderedByPriority.append(layer.uuid)
            }
        }
        if let topUUID = orderedByPriority.last {
            anchoredRecordUUID = topUUID
            if prevUUID == topUUID {
                anchoredEdge = prevEdge
                Debugger.log("📌 锚定保持(macOS) uuid=\(String(topUUID.prefix(8)))… edge=\(anchoredEdge == .none ? "none" : (anchoredEdge == .top ? "top" : "bottom")) 原因: \(reason)")
            } else {
                anchoredEdge = .none
                Debugger.log("📌 锚定切换(macOS) uuid=\(String(topUUID.prefix(8)))… edge=none 原因: \(reason)")
            }
        } else {
            anchoredRecordUUID = nil
            anchoredEdge = .none
            Debugger.log("📌 锚定清除(macOS) (栈空) 原因: \(reason)")
        }

        pinnedTopRecordUUIDs = computePinnedTopCandidates()
        pinnedBottomRecordUUIDs = computePinnedBottomCandidates()
        needsDisplay = true
    }

    /// 方案A：列表视口的屏幕 y=0 已对应“顶部栏目外框底边”，因此这里不再叠加栏目高度/间距
    private func topPinnedBaseYWorld(offset: CGFloat) -> CGFloat { offset }

    /// 计算应当堆叠在顶部的 uuid（多选，按到达顺序 + 动态边界）
    private func computePinnedTopCandidates() -> [String] {
        guard !selectedRecordUUIDs.isEmpty else { return [] }
        let drawingBounds = CGRect(x: 0, y: 0, width: customWidth ?? bounds.width, height: viewportScreenSize().height)
        let topY = topPinnedBaseYWorld(offset: contentOffset)
        let stride = EventEntity.itemHeight + EventEntity.itemSpacing

        let candidates: [(uuid: String, idx: Int, minY: CGFloat)] = selectedRecordUUIDs.compactMap { uuid in
            guard let idx = resolveIndex(uuid) else { return nil }
            guard let rect = contentRectForRecordIndex(idx, in: drawingBounds, offset: contentOffset) else { return nil }
            return (uuid: uuid, idx: idx, minY: rect.minY)
        }.sorted { lhs, rhs in
            if lhs.minY == rhs.minY { return lhs.idx < rhs.idx }
            return lhs.minY < rhs.minY
        }
        if candidates.isEmpty { return [] }

        var result: [String] = []
        for c in candidates {
            let dynamicThreshold = topY + CGFloat(result.count) * stride
            if c.minY <= dynamicThreshold { result.append(c.uuid) }
        }
        return result
    }

    /// 计算应当堆叠在底部的 uuid（多选，按到达顺序 + 动态边界）
    private func computePinnedBottomCandidates() -> [String] {
        guard !selectedRecordUUIDs.isEmpty else { return [] }
        let drawingBounds = CGRect(x: 0, y: 0, width: customWidth ?? bounds.width, height: viewportScreenSize().height)
        let bottomY = contentOffset + viewportWorldSize().height - edgePadding
        let stride = EventEntity.itemHeight + EventEntity.itemSpacing

        let candidates: [(uuid: String, idx: Int, maxY: CGFloat)] = selectedRecordUUIDs.compactMap { uuid in
            guard let idx = resolveIndex(uuid) else { return nil }
            guard let rect = contentRectForRecordIndex(idx, in: drawingBounds, offset: contentOffset) else { return nil }
            return (uuid: uuid, idx: idx, maxY: rect.maxY)
        }.sorted { lhs, rhs in
            if lhs.maxY == rhs.maxY { return lhs.idx > rhs.idx }
            return lhs.maxY > rhs.maxY
        }
        if candidates.isEmpty { return [] }

        var result: [String] = []
        for c in candidates {
            let dynamicThreshold = bottomY - CGFloat(result.count) * stride
            if c.maxY >= dynamicThreshold { result.append(c.uuid) }
        }
        return result
    }

    // MARK: - Anchored pinned rects (macOS)
    private func anchoredPinnedRect(in drawingBounds: CGRect, recordIndex: Int) -> CGRect {
        let viewportHWorld = viewportWorldSize().height
        let pinnedMinY: CGFloat
        switch anchoredEdge {
        case .top:
            if !pinnedTopRecordUUIDs.isEmpty {
                pinnedMinY = topPinnedBaseYWorld(offset: contentOffset)
                    + CGFloat(pinnedTopRecordUUIDs.count) * (EventEntity.itemHeight + EventEntity.itemSpacing)
            } else {
                pinnedMinY = topPinnedBaseYWorld(offset: contentOffset)
            }
        case .bottom:
            pinnedMinY = contentOffset + viewportHWorld - edgePadding - EventEntity.itemHeight
                - CGFloat(pinnedBottomRecordUUIDs.count) * (EventEntity.itemHeight + EventEntity.itemSpacing)
        case .none:
            pinnedMinY = topPinnedBaseYWorld(offset: contentOffset)
        }
        let dx = indentWorld(for: recordIndex)
        return CGRect(x: drawingBounds.minX + 12 + dx, y: pinnedMinY, width: drawingBounds.width - 24, height: EventEntity.itemHeight)
    }

    private func anchoredPinnedRect(in drawingBounds: CGRect, recordIndex: Int, stackOffset: Int) -> CGRect {
        let pinnedMinY = topPinnedBaseYWorld(offset: contentOffset)
            + CGFloat(stackOffset) * (EventEntity.itemHeight + EventEntity.itemSpacing)
        let dx = indentWorld(for: recordIndex)
        return CGRect(x: drawingBounds.minX + 12 + dx, y: pinnedMinY, width: drawingBounds.width - 24, height: EventEntity.itemHeight)
    }

    private func anchoredPinnedRectBottom(in drawingBounds: CGRect, recordIndex: Int, stackOffset: Int) -> CGRect {
        let viewportHWorld = viewportWorldSize().height
        let pinnedMinY = contentOffset + viewportHWorld - edgePadding - EventEntity.itemHeight
            - CGFloat(stackOffset) * (EventEntity.itemHeight + EventEntity.itemSpacing)
        let dx = indentWorld(for: recordIndex)
        return CGRect(x: drawingBounds.minX + 12 + dx, y: pinnedMinY, width: drawingBounds.width - 24, height: EventEntity.itemHeight)
    }

    // MARK: - Circle line state (macOS)
    private func createLineState(pointerId: Int, circleRecordUUID: String, pointScreen: CGPoint) {
        circleLineStates[pointerId] = CircleLineState(circleRecordUUID: circleRecordUUID, touchPoint: screenToWorld(pointScreen), lastHapticTargetUUID: nil)
        needsDisplay = true
    }

    private func updateLineState(pointerId: Int, pointScreen: CGPoint) {
        guard var state = circleLineStates[pointerId] else { return }
        state.touchPoint = screenToWorld(pointScreen)

        // 检测是否进入了某一行的绿色圆圈区域（不包含源行）
        if let enteredIndex = circleIndexAt(worldPoint: state.touchPoint),
           let enteredUUID = uuidForIndex(enteredIndex),
           enteredUUID != state.circleRecordUUID {
            if state.lastHapticTargetUUID != enteredUUID {
                NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                state.lastHapticTargetUUID = enteredUUID
                Debugger.log("📳 触感反馈(macOS)：进入圆圈 uuid=\(String(enteredUUID.prefix(8)))…")
            }
        } else {
            state.lastHapticTargetUUID = nil
        }

        circleLineStates[pointerId] = state
        needsDisplay = true
    }

    private func removeLineState(pointerId: Int) {
        guard circleLineStates.removeValue(forKey: pointerId) != nil else { return }
        needsDisplay = true
    }

    // MARK: - Hit tests (macOS) - Parity with iOS
    private func indexAt(worldPoint: CGPoint) -> Int? {
        let drawingWidth = customWidth ?? bounds.width
        let drawingBounds = CGRect(x: 0, y: 0, width: drawingWidth, height: viewportScreenSize().height)

        // 顶部堆叠命中优先
        if !pinnedTopRecordUUIDs.isEmpty {
            for (stackIdx, uuid) in pinnedTopRecordUUIDs.enumerated() {
                guard let idx = resolveIndex(uuid) else { continue }
                let itemRect = anchoredPinnedRect(in: drawingBounds, recordIndex: idx, stackOffset: stackIdx)
                if itemRect.contains(worldPoint) { return idx }
            }
        }
        // 底部堆叠命中
        if !pinnedBottomRecordUUIDs.isEmpty {
            for (stackIdx, uuid) in pinnedBottomRecordUUIDs.enumerated() {
                guard let idx = resolveIndex(uuid) else { continue }
                let itemRect = anchoredPinnedRectBottom(in: drawingBounds, recordIndex: idx, stackOffset: stackIdx)
                if itemRect.contains(worldPoint) { return idx }
            }
        }

        let contentY = worldPoint.y - drawingBounds.minY
        guard let displayIndex = displayIndexAtContentY(contentY),
              displayIndex < displayItems.count else { return nil }
        if case .record(let recordIndex) = displayItems[displayIndex] {
            return recordIndex
        }
        return nil
    }

    private func circleCenter(for index: Int, in drawingBounds: CGRect) -> CGPoint? {
        if eventListDecorVisibility(zoomScale: featureZoomScale) <= eventListDecorVisibilityEpsilon { return nil }
        guard index >= 0 && index < records.count else { return nil }
        guard let u = uuidForIndex(index) else { return nil }
        let circleRadius: CGFloat = 12
        if let stackPos = pinnedTopRecordUUIDs.firstIndex(of: u) {
            let pinnedRect = anchoredPinnedRect(in: drawingBounds, recordIndex: index, stackOffset: stackPos)
            return CGPoint(x: pinnedRect.maxX - circleRadius - 8, y: pinnedRect.midY)
        }
        if let stackPosB = pinnedBottomRecordUUIDs.firstIndex(of: u) {
            let pinnedRect = anchoredPinnedRectBottom(in: drawingBounds, recordIndex: index, stackOffset: stackPosB)
            return CGPoint(x: pinnedRect.maxX - circleRadius - 8, y: pinnedRect.midY)
        }
        if anchoredRecordUUID == u, anchoredEdge != .none {
            let pinnedRect = anchoredPinnedRect(in: drawingBounds, recordIndex: index)
            return CGPoint(x: pinnedRect.maxX - circleRadius - 8, y: pinnedRect.midY)
        }
        guard let rect = contentRectForRecordIndex(index, in: drawingBounds, offset: contentOffset) else { return nil }
        return CGPoint(x: rect.maxX - circleRadius - 8, y: rect.midY)
    }

    private func circleIndexAt(worldPoint: CGPoint) -> Int? {
        let drawingWidth = customWidth ?? bounds.width
        let drawingBounds = CGRect(x: 0, y: 0, width: drawingWidth, height: viewportScreenSize().height)
        let circleRadius: CGFloat = 12
        let contentY = worldPoint.y - drawingBounds.minY

        // 1) 顶部堆叠
        if !pinnedTopRecordUUIDs.isEmpty {
            for (stackIdx, uuid) in pinnedTopRecordUUIDs.enumerated() {
                guard let aIndex = resolveIndex(uuid) else { continue }
                let pinnedRect = anchoredPinnedRect(in: drawingBounds, recordIndex: aIndex, stackOffset: stackIdx)
                let circleCenterX = pinnedRect.maxX - circleRadius - 8
                let circleCenterY = pinnedRect.midY
                let dx = worldPoint.x - circleCenterX
                let dy = worldPoint.y - circleCenterY
                if (dx*dx + dy*dy) <= circleRadius*circleRadius { return aIndex }
            }
        }
        // 2) 底部堆叠
        if !pinnedBottomRecordUUIDs.isEmpty {
            for (stackIdx, uuid) in pinnedBottomRecordUUIDs.enumerated() {
                guard let aIndex = resolveIndex(uuid) else { continue }
                let pinnedRect = anchoredPinnedRectBottom(in: drawingBounds, recordIndex: aIndex, stackOffset: stackIdx)
                let circleCenterX = pinnedRect.maxX - circleRadius - 8
                let circleCenterY = pinnedRect.midY
                let dx = worldPoint.x - circleCenterX
                let dy = worldPoint.y - circleCenterY
                if (dx*dx + dy*dy) <= circleRadius*circleRadius { return aIndex }
            }
        }
        // 3) 单锚贴边
        if let uuid = anchoredRecordUUID, anchoredEdge != .none, let aIndex = resolveIndex(uuid) {
            let pinnedRect = anchoredPinnedRect(in: drawingBounds, recordIndex: aIndex)
            let circleCenterX = pinnedRect.maxX - circleRadius - 8
            let circleCenterY = pinnedRect.midY
            let dx = worldPoint.x - circleCenterX
            let dy = worldPoint.y - circleCenterY
            if (dx*dx + dy*dy) <= circleRadius*circleRadius { return aIndex }
        }

        // 4) 常规（非固定）位置
        guard let displayIndex = displayIndexAtContentY(contentY),
              displayIndex < displayItems.count,
              displayIndex < displayBaseMinY.count else { return nil }
        guard case .record(let recordIndex) = displayItems[displayIndex] else { return nil }

        guard let recordUUID = uuidForIndex(recordIndex) else { return nil }
        if pinnedTopRecordUUIDs.contains(recordUUID)
            || pinnedBottomRecordUUIDs.contains(recordUUID)
            || (anchoredRecordUUID == recordUUID && anchoredEdge != .none) {
            return nil
        }

        guard let itemRect = contentRectForRecordIndex(recordIndex, in: drawingBounds, offset: contentOffset) else { return nil }
        let circleCenterX = itemRect.maxX - circleRadius - 8
        let circleCenterY = itemRect.midY
        let dx = worldPoint.x - circleCenterX
        let dy = worldPoint.y - circleCenterY
        return (dx*dx + dy*dy) <= circleRadius*circleRadius ? recordIndex : nil
    }

    /// 检测点击位置是否在某个绿色圆圈上
    private func checkCircleTap(at point: CGPoint) -> Int? {
        if eventListDecorVisibility(zoomScale: featureZoomScale) <= eventListDecorVisibilityEpsilon { return nil }
        if point.y < listViewportTopYScreen() { return nil }
        let drawingWidth = customWidth ?? bounds.width
        let listH = viewportScreenSize().height
        let drawingBounds = CGRect(x: 0, y: 0, width: drawingWidth, height: listH)
        let worldPoint = screenToWorld(point)

        // 优先检测 pinned/anchored
        do {
            let circleRadius: CGFloat = 12
            if !pinnedTopRecordUUIDs.isEmpty {
                for (stackIdx, uuid) in pinnedTopRecordUUIDs.enumerated() {
                    guard let aIndex = resolveIndex(uuid) else { continue }
                    let pinnedRect = anchoredPinnedRect(in: drawingBounds, recordIndex: aIndex, stackOffset: stackIdx)
                    let circleCenterX = pinnedRect.maxX - circleRadius - 8
                    let circleCenterY = pinnedRect.midY
                    let dx = worldPoint.x - circleCenterX
                    let dy = worldPoint.y - circleCenterY
                    if (dx*dx + dy*dy) <= circleRadius*circleRadius { return aIndex }
                }
            }
            if !pinnedBottomRecordUUIDs.isEmpty {
                for (stackIdx, uuid) in pinnedBottomRecordUUIDs.enumerated() {
                    guard let aIndex = resolveIndex(uuid) else { continue }
                    let pinnedRect = anchoredPinnedRectBottom(in: drawingBounds, recordIndex: aIndex, stackOffset: stackIdx)
                    let circleCenterX = pinnedRect.maxX - circleRadius - 8
                    let circleCenterY = pinnedRect.midY
                    let dx = worldPoint.x - circleCenterX
                    let dy = worldPoint.y - circleCenterY
                    if (dx*dx + dy*dy) <= circleRadius*circleRadius { return aIndex }
                }
            }
            if let uuid = anchoredRecordUUID, anchoredEdge != .none, let aIndex = resolveIndex(uuid) {
                let pinnedRect = anchoredPinnedRect(in: drawingBounds, recordIndex: aIndex)
                let circleCenterX = pinnedRect.maxX - circleRadius - 8
                let circleCenterY = pinnedRect.midY
                let dx = worldPoint.x - circleCenterX
                let dy = worldPoint.y - circleCenterY
                if (dx*dx + dy*dy) <= circleRadius*circleRadius { return aIndex }
            }
        }

        let circleRadius: CGFloat = 12
        let contentY = worldPoint.y - drawingBounds.minY
        guard let displayIndex = displayIndexAtContentY(contentY),
              displayIndex < displayItems.count,
              displayIndex < displayBaseMinY.count else { return nil }
        guard case .record(let recordIndex) = displayItems[displayIndex] else { return nil }

        guard let recordUUID = uuidForIndex(recordIndex) else { return nil }
        if pinnedTopRecordUUIDs.contains(recordUUID)
            || pinnedBottomRecordUUIDs.contains(recordUUID)
            || (anchoredRecordUUID == recordUUID && anchoredEdge != .none) {
            return nil
        }

        guard let itemRect = contentRectForRecordIndex(recordIndex, in: drawingBounds, offset: contentOffset) else { return nil }
        let circleCenterX = itemRect.maxX - circleRadius - 8
        let circleCenterY = itemRect.midY
        let dx = worldPoint.x - circleCenterX
        let dy = worldPoint.y - circleCenterY
        return (dx*dx + dy*dy) <= circleRadius*circleRadius ? recordIndex : nil
    }

    /// 检测点击位置是否在某个红色圆圈上
    private func checkRedCircleTap(at point: CGPoint) -> Int? {
        if eventListDecorVisibility(zoomScale: featureZoomScale) <= eventListDecorVisibilityEpsilon { return nil }
        if point.y < listViewportTopYScreen() { return nil }
        let drawingWidth = customWidth ?? bounds.width
        let listH = viewportScreenSize().height
        let drawingBounds = CGRect(x: 0, y: 0, width: drawingWidth, height: listH)
        let worldPoint = screenToWorld(point)

        do {
            let circleRadius: CGFloat = 12
            let spacing: CGFloat = 8
            if !pinnedTopRecordUUIDs.isEmpty {
                for (stackIdx, uuid) in pinnedTopRecordUUIDs.enumerated() {
                    guard let aIndex = resolveIndex(uuid) else { continue }
                    let pinnedRect = anchoredPinnedRect(in: drawingBounds, recordIndex: aIndex, stackOffset: stackIdx)
                    let greenCenterX = pinnedRect.maxX - circleRadius - 8
                    let greenCenterY = pinnedRect.midY
                    let redCenterX = greenCenterX - (2 * circleRadius + spacing)
                    let dx = worldPoint.x - redCenterX
                    let dy = worldPoint.y - greenCenterY
                    if (dx*dx + dy*dy) <= circleRadius*circleRadius { return aIndex }
                }
            }
            if !pinnedBottomRecordUUIDs.isEmpty {
                for (stackIdx, uuid) in pinnedBottomRecordUUIDs.enumerated() {
                    guard let aIndex = resolveIndex(uuid) else { continue }
                    let pinnedRect = anchoredPinnedRectBottom(in: drawingBounds, recordIndex: aIndex, stackOffset: stackIdx)
                    let greenCenterX = pinnedRect.maxX - circleRadius - 8
                    let greenCenterY = pinnedRect.midY
                    let redCenterX = greenCenterX - (2 * circleRadius + spacing)
                    let dx = worldPoint.x - redCenterX
                    let dy = worldPoint.y - greenCenterY
                    if (dx*dx + dy*dy) <= circleRadius*circleRadius { return aIndex }
                }
            }
            if let uuid = anchoredRecordUUID, anchoredEdge != .none, let aIndex = resolveIndex(uuid) {
                let pinnedRect = anchoredPinnedRect(in: drawingBounds, recordIndex: aIndex)
                let greenCenterX = pinnedRect.maxX - circleRadius - 8
                let greenCenterY = pinnedRect.midY
                let redCenterX = greenCenterX - (2 * circleRadius + spacing)
                let dx = worldPoint.x - redCenterX
                let dy = worldPoint.y - greenCenterY
                if (dx*dx + dy*dy) <= circleRadius*circleRadius { return aIndex }
            }
        }

        let circleRadius: CGFloat = 12
        let spacing: CGFloat = 8
        let contentY = worldPoint.y - drawingBounds.minY
        guard let displayIndex = displayIndexAtContentY(contentY),
              displayIndex < displayItems.count,
              displayIndex < displayBaseMinY.count else { return nil }
        guard case .record(let recordIndex) = displayItems[displayIndex] else { return nil }

        guard let recordUUID = uuidForIndex(recordIndex) else { return nil }
        if pinnedTopRecordUUIDs.contains(recordUUID)
            || pinnedBottomRecordUUIDs.contains(recordUUID)
            || (anchoredRecordUUID == recordUUID && anchoredEdge != .none) {
            return nil
        }

        guard let itemRect = contentRectForRecordIndex(recordIndex, in: drawingBounds, offset: contentOffset) else { return nil }
        let greenCenterX = itemRect.maxX - circleRadius - 8
        let greenCenterY = itemRect.midY
        let redCenterX = greenCenterX - (2 * circleRadius + spacing)
        let dx = worldPoint.x - redCenterX
        let dy = worldPoint.y - greenCenterY
        return (dx*dx + dy*dy) <= circleRadius*circleRadius ? recordIndex : nil
    }

    /// 检测点击位置是否在某个橙色圆圈上（编辑）
    private func checkEditCircleTap(at point: CGPoint) -> Int? {
        if eventListDecorVisibility(zoomScale: featureZoomScale) <= eventListDecorVisibilityEpsilon { return nil }
        if point.y < listViewportTopYScreen() { return nil }
        let drawingWidth = customWidth ?? bounds.width
        let listH = viewportScreenSize().height
        let drawingBounds = CGRect(x: 0, y: 0, width: drawingWidth, height: listH)
        let worldPoint = screenToWorld(point)

        do {
            let circleRadius: CGFloat = 12
            let spacing: CGFloat = 8
            if !pinnedTopRecordUUIDs.isEmpty {
                for (stackIdx, uuid) in pinnedTopRecordUUIDs.enumerated() {
                    guard let aIndex = resolveIndex(uuid) else { continue }
                    let pinnedRect = anchoredPinnedRect(in: drawingBounds, recordIndex: aIndex, stackOffset: stackIdx)
                    let greenCenterX = pinnedRect.maxX - circleRadius - 8
                    let greenCenterY = pinnedRect.midY
                    let redCenterX = greenCenterX - (2 * circleRadius + spacing)
                    let orangeCenterX = redCenterX - (2 * circleRadius + spacing)
                    let dx = worldPoint.x - orangeCenterX
                    let dy = worldPoint.y - greenCenterY
                    if (dx*dx + dy*dy) <= circleRadius*circleRadius { return aIndex }
                }
            }
            if !pinnedBottomRecordUUIDs.isEmpty {
                for (stackIdx, uuid) in pinnedBottomRecordUUIDs.enumerated() {
                    guard let aIndex = resolveIndex(uuid) else { continue }
                    let pinnedRect = anchoredPinnedRectBottom(in: drawingBounds, recordIndex: aIndex, stackOffset: stackIdx)
                    let greenCenterX = pinnedRect.maxX - circleRadius - 8
                    let greenCenterY = pinnedRect.midY
                    let redCenterX = greenCenterX - (2 * circleRadius + spacing)
                    let orangeCenterX = redCenterX - (2 * circleRadius + spacing)
                    let dx = worldPoint.x - orangeCenterX
                    let dy = worldPoint.y - greenCenterY
                    if (dx*dx + dy*dy) <= circleRadius*circleRadius { return aIndex }
                }
            }
            if let uuid = anchoredRecordUUID, anchoredEdge != .none, let aIndex = resolveIndex(uuid) {
                let pinnedRect = anchoredPinnedRect(in: drawingBounds, recordIndex: aIndex)
                let greenCenterX = pinnedRect.maxX - circleRadius - 8
                let greenCenterY = pinnedRect.midY
                let redCenterX = greenCenterX - (2 * circleRadius + spacing)
                let orangeCenterX = redCenterX - (2 * circleRadius + spacing)
                let dx = worldPoint.x - orangeCenterX
                let dy = worldPoint.y - greenCenterY
                if (dx*dx + dy*dy) <= circleRadius*circleRadius { return aIndex }
            }
        }

        let circleRadius: CGFloat = 12
        let spacing: CGFloat = 8
        let contentY = worldPoint.y - drawingBounds.minY
        guard let displayIndex = displayIndexAtContentY(contentY),
              displayIndex < displayItems.count,
              displayIndex < displayBaseMinY.count else { return nil }
        guard case .record(let recordIndex) = displayItems[displayIndex] else { return nil }

        guard let recordUUID = uuidForIndex(recordIndex) else { return nil }
        if pinnedTopRecordUUIDs.contains(recordUUID)
            || pinnedBottomRecordUUIDs.contains(recordUUID)
            || (anchoredRecordUUID == recordUUID && anchoredEdge != .none) {
            return nil
        }

        guard let itemRect = contentRectForRecordIndex(recordIndex, in: drawingBounds, offset: contentOffset) else { return nil }
        let greenCenterX = itemRect.maxX - circleRadius - 8
        let greenCenterY = itemRect.midY
        let redCenterX = greenCenterX - (2 * circleRadius + spacing)
        let orangeCenterX = redCenterX - (2 * circleRadius + spacing)
        let dx = worldPoint.x - orangeCenterX
        let dy = worldPoint.y - greenCenterY
        return (dx*dx + dy*dy) <= circleRadius*circleRadius ? recordIndex : nil
    }

    /// 检测点击位置是否在某个蓝色圆圈上（用于图片预览）
    private func checkBlueCircleTap(at point: CGPoint) -> Int? {
        if eventListDecorVisibility(zoomScale: featureZoomScale) <= eventListDecorVisibilityEpsilon { return nil }
        if point.y < listViewportTopYScreen() { return nil }
        let drawingWidth = customWidth ?? bounds.width
        let listH = viewportScreenSize().height
        let drawingBounds = CGRect(x: 0, y: 0, width: drawingWidth, height: listH)
        let worldPoint = screenToWorld(point)

        do {
            let circleRadius: CGFloat = 12
            let spacing: CGFloat = 8
            if !pinnedTopRecordUUIDs.isEmpty {
                for (stackIdx, uuid) in pinnedTopRecordUUIDs.enumerated() {
                    guard let aIndex = resolveIndex(uuid) else { continue }
                    let record = records[aIndex]
                    let attachments = record.imageAttachmentIDs
                    guard !attachments.isEmpty else { continue }
                    _ = attachments
                    let pinnedRect = anchoredPinnedRect(in: drawingBounds, recordIndex: aIndex, stackOffset: stackIdx)
                    let greenCenterX = pinnedRect.maxX - circleRadius - 8
                    let greenCenterY = pinnedRect.midY
                    let redCenterX = greenCenterX - (2 * circleRadius + spacing)
                    let orangeCenterX = redCenterX - (2 * circleRadius + spacing)
                    let blueCenterX = orangeCenterX - (2 * circleRadius + spacing)
                    let dx = worldPoint.x - blueCenterX
                    let dy = worldPoint.y - greenCenterY
                    if (dx*dx + dy*dy) <= circleRadius*circleRadius { return aIndex }
                }
            }
            if !pinnedBottomRecordUUIDs.isEmpty {
                for (stackIdx, uuid) in pinnedBottomRecordUUIDs.enumerated() {
                    guard let aIndex = resolveIndex(uuid) else { continue }
                    let record = records[aIndex]
                    let attachments = record.imageAttachmentIDs
                    guard !attachments.isEmpty else { continue }
                    _ = attachments
                    let pinnedRect = anchoredPinnedRectBottom(in: drawingBounds, recordIndex: aIndex, stackOffset: stackIdx)
                    let greenCenterX = pinnedRect.maxX - circleRadius - 8
                    let greenCenterY = pinnedRect.midY
                    let redCenterX = greenCenterX - (2 * circleRadius + spacing)
                    let orangeCenterX = redCenterX - (2 * circleRadius + spacing)
                    let blueCenterX = orangeCenterX - (2 * circleRadius + spacing)
                    let dx = worldPoint.x - blueCenterX
                    let dy = worldPoint.y - greenCenterY
                    if (dx*dx + dy*dy) <= circleRadius*circleRadius { return aIndex }
                }
            }
            if let uuid = anchoredRecordUUID, anchoredEdge != .none, let aIndex = resolveIndex(uuid) {
                let record = records[aIndex]
                let attachments = record.imageAttachmentIDs
                guard !attachments.isEmpty else { return nil }
                _ = attachments
                let pinnedRect = anchoredPinnedRect(in: drawingBounds, recordIndex: aIndex)
                let greenCenterX = pinnedRect.maxX - circleRadius - 8
                let greenCenterY = pinnedRect.midY
                let redCenterX = greenCenterX - (2 * circleRadius + spacing)
                let orangeCenterX = redCenterX - (2 * circleRadius + spacing)
                let blueCenterX = orangeCenterX - (2 * circleRadius + spacing)
                let dx = worldPoint.x - blueCenterX
                let dy = worldPoint.y - greenCenterY
                if (dx*dx + dy*dy) <= circleRadius*circleRadius { return aIndex }
            }
        }

        let circleRadius: CGFloat = 12
        let spacing: CGFloat = 8
        let contentY = worldPoint.y - drawingBounds.minY
        guard let displayIndex = displayIndexAtContentY(contentY),
              displayIndex < displayItems.count,
              displayIndex < displayBaseMinY.count else { return nil }
        guard case .record(let recordIndex) = displayItems[displayIndex] else { return nil }

        guard let recordUUID = uuidForIndex(recordIndex) else { return nil }
        if pinnedTopRecordUUIDs.contains(recordUUID)
            || pinnedBottomRecordUUIDs.contains(recordUUID)
            || (anchoredRecordUUID == recordUUID && anchoredEdge != .none) {
            return nil
        }

        let record = records[recordIndex]
        let attachments = record.imageAttachmentIDs
        guard !attachments.isEmpty else { return nil }
        _ = attachments
        guard let itemRect = contentRectForRecordIndex(recordIndex, in: drawingBounds, offset: contentOffset) else { return nil }
        let greenCenterX = itemRect.maxX - circleRadius - 8
        let greenCenterY = itemRect.midY
        let redCenterX = greenCenterX - (2 * circleRadius + spacing)
        let orangeCenterX = redCenterX - (2 * circleRadius + spacing)
        let blueCenterX = orangeCenterX - (2 * circleRadius + spacing)
        let dx = worldPoint.x - blueCenterX
        let dy = worldPoint.y - greenCenterY
        return (dx*dx + dy*dy) <= circleRadius*circleRadius ? recordIndex : nil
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
    
    var scrollMultiplier: CGFloat = 1.0  // 滚动倍数（输入到列表移动的比例）
    
    // MARK: - Anchoring / linking state (macOS) - Shared models (see EventListInteractionModels.swift)
    /// 锚定行：使用 Record.uuid 作为稳定身份（避免筛选/重排导致 index 过期）
    private var anchoredRecordUUID: String? = nil
    private var anchoredEdge: AnchorEdge = .none
    /// 红圈“被选中状态”的多选集合（蓝色高亮）
    private var selectedRecordUUIDs: Set<String> = []
    /// 顶部/底部堆叠（同侧悬浮）支持
    private var pinnedTopRecordUUIDs: [String] = []
    private var pinnedBottomRecordUUIDs: [String] = []
    private let edgePadding: CGFloat = 12

    /// 锚定需求栈：选中先入栈，连线后入栈；结束连线或取消选中时出栈
    private var anchorStack: [AnchorLayer] = []

    /// 统一的连线状态（仅用于绿圈“连线状态”会话）
    private var linkingState: LinkingState? = nil

    /// 当前 records 的 uuid -> index 映射（records 更新时重建）
    private var recordIndexByUUID: [String: Int] = [:]
    private func resolveIndex(_ uuid: String) -> Int? { recordIndexByUUID[uuid] }
    private func uuidForIndex(_ idx: Int) -> String? {
        guard idx >= 0 && idx < records.count else { return nil }
        return records[idx].uuid
    }

    // 说明：为减少大范围重写，部分绘制/命中逻辑仍以 recordIndex(Int) 作为入参。
    // 这些计算属性把“稳定 UUID 状态”映射为“当前 records 的 index 视图”，避免筛选后 index 过期导致越界。
    private var anchoredIndex: Int? {
        guard let uuid = anchoredRecordUUID else { return nil }
        return resolveIndex(uuid)
    }
    private var pinnedTopIndices: [Int] { pinnedTopRecordUUIDs.compactMap { resolveIndex($0) } }
    private var pinnedBottomIndices: [Int] { pinnedBottomRecordUUIDs.compactMap { resolveIndex($0) } }
    private var selectedIndices: Set<Int> { Set(selectedRecordUUIDs.compactMap { resolveIndex($0) }) }

    /// 圆圈拖拽的连线状态（macOS：单 pointer，使用 key=0）
    private var circleLineStates: [Int: CircleLineState] = [:]

    /// 状态：是否正在操作圆圈（拖拽连线会话中）
    private var isCircleTouching: Bool = false
    
    // 滚动偏移量（向上滚动时增加）
    var contentOffset: CGFloat = 0 {
        didSet {
            // 限制滚动范围：不能滚动到负值，也不能超出内容
            let maxOffset = max(0, calculateTotalHeight() - viewportWorldSize().height)
            contentOffset = max(0, min(contentOffset, maxOffset))

            // 滚动期间动态更新顶部/底部堆叠集合
            pinnedTopRecordUUIDs = computePinnedTopCandidates()
            pinnedBottomRecordUUIDs = computePinnedBottomCandidates()
            
            // 触发重绘
            needsDisplay = true
            
            Debugger.log("💻 滚动偏移: \(contentOffset), 最大偏移: \(maxOffset)")
        }
    }
    
    override var isFlipped: Bool { true }  // 坐标系原点在左上角
    
    // 允许视图成为第一响应者，接收键盘和滚动事件
    override var acceptsFirstResponder: Bool { true }
    
    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        setupTracking()
    }
    
    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setupTracking()
    }
    
    private func setupTracking() {
        // 启用鼠标事件追踪和滚动事件
        wantsLayer = true  // 启用 layer-backing，提升性能和事件响应
        addGestureRecognizer(panGestureRecognizer)
        Debugger.log("💻 事件追踪已启用: acceptsFirstResponder=\(acceptsFirstResponder), wantsLayer=\(wantsLayer)")
    }
    
    // 当视图被添加到 window 时调用
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        
        if window != nil {
            Debugger.log("💻 视图已添加到 window")
            // 现在可以安全地尝试成为第一响应者
            DispatchQueue.main.async { [weak self] in
                guard let self = self else { return }
                if self.window?.firstResponder != self {
                    self.window?.makeFirstResponder(self)
                    Debugger.log("💻 视图已设置为第一响应者")
                }
            }
        } else {
            Debugger.log("💻 视图已从 window 移除")
        }
    }

    @objc private func handlePan(_ r: NSPanGestureRecognizer) {
        // 缩放进行中：不允许同时平移
        if isMagnifying { return }
        // 解锁过渡期：禁用列表内容区交互（HUD 不受影响）
        if isListGesturesDisabledDuringUnlockTween { return }

        switch r.state {
        case .began:
            stopZoomTimer()
            stopOffsetXTimer()
            scrollEndDebounceTimer?.invalidate()
            isPanning = true
            panStartOffset = CGPoint(x: contentOffsetX, y: contentOffset)

        case .changed:
            let translation = r.translation(in: self)
            let s = max(zoomScale, 0.0001)
            let rawX = panStartOffset.x - translation.x / s
            let rawY = panStartOffset.y - translation.y / s

            let b = offsetXBounds()
            contentOffsetX = rubberBandOffset(rawX, min: b.minX, max: b.maxX)
            contentOffset = rawY
            needsDisplay = true

        case .ended, .cancelled, .failed:
            isPanning = false
            startOffsetXBounceIfNeeded()
            onCameraChanged?(camera)
            needsDisplay = true

        default:
            break
        }
    }
    
    // 处理滚轮事件（同时支持触摸板和鼠标滚轮）
    override func scrollWheel(with event: NSEvent) {
        // 如果是静止状态（deltaX/deltaY 都为 0），不输出任何日志
        if event.deltaX == 0 && event.deltaY == 0 {
            super.scrollWheel(with: event)
            return
        }
        
        // 缩放/拖拽进行中：不允许同时滚动
        if isMagnifying || isPanning { return }
        
        // 连线/圆圈拖拽进行中：不允许同时滚动（与 iOS 语义对齐）
        if isCircleTouching || linkingState != nil { return }

        // HUD（CanvasUI）：若滚轮发生在栏目区域内，则优先用于栏目横向滚动（避免影响列表滚动）
        do {
            let loc = convert(event.locationInWindow, from: nil)
            // 优先支持横向滚轮；若用户在 macOS 使用 shift+滚轮（常见：deltaX=0, deltaY!=0），也可用 dy 当作 dx
            let dx = event.deltaX != 0 ? event.deltaX : -event.deltaY
            if dispatchCanvasHudPointer(phase: .scrollWheel, location: loc, delta: CGPoint(x: dx, y: event.deltaY)) {
                needsDisplay = true
                return
            }
        }

        // 解锁过渡期：禁用列表内容区滚动（HUD 已在上面优先处理）
        if isListGesturesDisabledDuringUnlockTween {
            let loc = convert(event.locationInWindow, from: nil)
            if loc.y >= listViewportTopYScreen() { return }
        }
        
        // 检查窗口是否有焦点，避免窗口切换时触发 NSXPCDecoder 错误
        let hasFocus = window?.isKeyWindow ?? false
        
        // event.hasPreciseScrollingDeltas:
        // - true: 触摸板滚动（平滑、连续的小值）
        // - false: 鼠标滚轮（离散的大值）
        
        // ⚠️ hasPreciseScrollingDeltas 可能也会触发 NSXPCDecoder 错误，但这个属性是必须的
        // 如果仍有问题，可以注释掉设备类型判断，改为固定字符串
        let deviceType = event.hasPreciseScrollingDeltas ? "触摸板" : "鼠标滚轮"
        // let deviceType = "输入设备"  // ← 备用方案：不判断设备类型
        
        // 只在窗口有焦点时输出详细日志
        if hasFocus {
            // ⚠️ 以下代码可能触发 NSXPCDecoder 错误（访问 NSEvent 深层属性导致序列化问题）
            // 暂时注释掉，如需深度调试再启用
            
            // // 输出原始输入数据（详细版）
            // Debugger.log("💻 [\(deviceType)] ====== 原始输入数据 ======")
            // Debugger.log("💻   hasPreciseScrollingDeltas: \(event.hasPreciseScrollingDeltas)")
            // Debugger.log("💻   deltaX: \(event.deltaX)")
            // Debugger.log("💻   deltaY: \(event.deltaY)")
            // Debugger.log("💻   deltaZ: \(event.deltaZ)")
            // Debugger.log("💻   scrollingDeltaX: \(event.scrollingDeltaX)")  // ← 可能触发序列化
            // Debugger.log("💻   scrollingDeltaY: \(event.scrollingDeltaY)")  // ← 可能触发序列化
            // Debugger.log("💻   phase: \(event.phase.rawValue)")  // ← 可能触发序列化
            // Debugger.log("💻   momentumPhase: \(event.momentumPhase.rawValue)")  // ← 可能触发序列化
            // Debugger.log("💻   isDirectionInvertedFromDevice: \(event.isDirectionInvertedFromDevice)")  // ← 可能触发序列化
            
            // 记录原始输入（简化版，只使用基本属性）
            let inputDirection = event.deltaY > 0 ? "向上↑" : (event.deltaY < 0 ? "向下↓" : "静止")
            Debugger.log("💻 [\(deviceType)] 输入: \(inputDirection), deltaY=\(event.deltaY)")
            // Debugger.log("💻 [\(deviceType)] 输入: \(inputDirection), deltaY=\(event.deltaY), phase=\(event.phase.rawValue)")  // ← phase 可能触发序列化
        }
        
        // “屏幕像素滚动”语义：屏幕输入 delta(px) -> 世界位移 deltaWorld = delta / scale
        let s = max(zoomScale, 0.0001)

        // Y：沿用既有语义（向上推时 deltaY 为正，contentOffset 应减少）
        let oldOffsetY = contentOffset
        contentOffset -= (event.deltaY * scrollMultiplier) / s
        let newOffsetY = contentOffset

        // X：水平画板（左对齐 + 回弹）
        let oldOffsetX = contentOffsetX
        let rawX = contentOffsetX - (event.deltaX * scrollMultiplier) / s
        let b = offsetXBounds()
        contentOffsetX = rubberBandOffset(rawX, min: b.minX, max: b.maxX)
        needsDisplay = true
        scheduleOffsetXBounceDebounced()
        
        // 输出倍数效果
        // if scrollMultiplier != 1.0 {
        //     Debugger.log("💻   → 倍数效果: 输入\(String(format: "%.1f", event.deltaY))px × \(scrollMultiplier) = 滚动\(String(format: "%.1f", event.deltaY * scrollMultiplier))px")
        // }
        
        // 分析列表移动方向（只在窗口有焦点时输出日志）
        if newOffsetY != oldOffsetY || contentOffsetX != oldOffsetX {
            if hasFocus {
                let offsetChange = newOffsetY - oldOffsetY
                let listMoveDirection = offsetChange > 0 ? "列表向上移动↑" : "列表向下移动↓"
                let visibleContent = offsetChange > 0 ? "下方内容变可见" : "上方内容变可见"
                
                Debugger.log("💻   → offsetY: \(String(format: "%.1f", oldOffsetY)) → \(String(format: "%.1f", newOffsetY)) (变化: \(String(format: "%+.1f", offsetChange))) | offsetX: \(String(format: "%.1f", oldOffsetX)) → \(String(format: "%.1f", contentOffsetX))")
                Debugger.log("💻   → \(listMoveDirection), \(visibleContent)")
                
                // 计算并输出可见条目
                let visible = calculateVisibleIndices()
                if let first = visible.first, let last = visible.last {
                    let visibleCount = visible.indices.count
                    if visibleCount <= 5 {
                        // 如果可见条目少，显示所有序号
                        let indexList = visible.indices.map { "#\($0)" }.joined(separator: ", ")
                        Debugger.log("💻   → 可见条目: [\(indexList)] (共\(visibleCount)个)")
                    } else {
                        // 如果可见条目多，只显示范围
                        Debugger.log("💻   → 可见条目: #\(first) ~ #\(last) (共\(visibleCount)个)")
                    }
                } else {
                    Debugger.log("💻   → 可见条目: 无")
                }
            }
        } else {
            if hasFocus {
                // 已经到达滚动边界
                let boundary = oldOffsetY == 0 ? "顶部边界" : "底部边界"
                Debugger.log("💻   → 已到达\(boundary)，offsetY保持不变: \(String(format: "%.1f", oldOffsetY))")
                
                // 即使到达边界，也输出当前可见条目
                let visible = calculateVisibleIndices()
                if let first = visible.first, let last = visible.last {
                    let visibleCount = visible.indices.count
                    if visibleCount <= 5 {
                        let indexList = visible.indices.map { "#\($0)" }.joined(separator: ", ")
                        Debugger.log("💻   → 可见条目: [\(indexList)] (共\(visibleCount)个)")
                    } else {
                        Debugger.log("💻   → 可见条目: #\(first) ~ #\(last) (共\(visibleCount)个)")
                    }
                }
            }
            
            super.scrollWheel(with: event)
        }
    }

    // 处理缩放手势（触控板捏合）
    override func magnify(with event: NSEvent) {
        let anchor = convert(event.locationInWindow, from: nil)
        let anchorWorld = screenToWorld(anchor)

        // 解锁过渡期：禁用列表内容区缩放（HUD 不受影响；缩放本质影响列表画面）
        if isListGesturesDisabledDuringUnlockTween { return }
        
        // 连线/圆圈拖拽进行中：禁止进入缩放（与 iOS 语义对齐）
        if isCircleTouching || linkingState != nil { return }
        
        // phase 在触控板手势中可用；鼠标设备通常不会触发 magnify
        switch event.phase {
        case .began:
            isMagnifying = true
            stopZoomTimer()
        case .ended, .cancelled:
            isMagnifying = false
        default:
            break
        }
        
        // NSEvent.magnification 是增量（例如 0.05 表示放大 5%）
        let raw = zoomScale * (1 + event.magnification)
        let rubber = rubberBandScale(raw)
        setZoomScaleKeepingAnchor(rubber, anchorScreen: anchor, anchorWorld: anchorWorld)
        
        if event.phase == .ended || event.phase == .cancelled {
            startZoomBounceIfNeeded(anchorScreen: anchor)
        }
    }
    
    // 处理鼠标点击，确保视图成为第一响应者
    override func mouseDown(with event: NSEvent) {
        let clickLocation = convert(event.locationInWindow, from: nil)
        
        // 重置“行点击候选”
        rowTapCandidateIndex = nil
        rowTapCandidateUUID = nil
        rowTapHasDragged = false

        // HUD（CanvasUI）命中优先（按下高亮；抬手触发；滑出取消；dropdown overlay 同规则）
        do {
            if dispatchCanvasHudPointer(phase: .began, location: clickLocation) {
                needsDisplay = true
                return
            }
        }
        
        // 分区：栏目区域不参与列表交互
        if clickLocation.y < listViewportTopYScreen() { return }

        // 解锁过渡期：禁用列表内容区点击（HUD 不受影响）
        if isListGesturesDisabledDuringUnlockTween { return }

        // 最优先检测蓝色圆圈（图片附件）
        if let blueIndex = checkBlueCircleTap(at: clickLocation) {
            Debugger.log("🔵 [蓝圈点击](macOS) 行: #\(blueIndex)")
            // macOS 端暂不弹出 SwiftUI 预览（如需对齐，可在后续把回调一路抬到 EventList）
            return
        }
        
        // 橙色圆圈（编辑）
        if let editIndex = checkEditCircleTap(at: clickLocation) {
            Debugger.log("🟠 [橙圈点击](macOS) 行: #\(editIndex)")
            return
        }

        // 红色圆圈（被选中状态：蓝色高亮）
        if let redIndex = checkRedCircleTap(at: clickLocation) {
            Debugger.log("🔴 [红圈点击](macOS) 行: #\(redIndex)")
            if let ls = linkingState, ls.mode == .green {
                Debugger.log("🔴 [红圈点击](macOS) 忽略（连线活动中），tap=#\(redIndex)")
                return
            }
            guard let redUUID = uuidForIndex(redIndex) else {
                Debugger.error("🧨 [红圈点击](macOS) index 越界：#\(redIndex) records.count=\(records.count)")
                return
            }
            if selectedRecordUUIDs.contains(redUUID) {
                selectedRecordUUIDs.remove(redUUID)
                popSelected(redUUID)
                Debugger.log("🔴 [红圈点击](macOS) 离开被选中: #\(redIndex)")
            } else {
                selectedRecordUUIDs.insert(redUUID)
                pushSelected(redUUID)
                Debugger.success("🔴 [红圈点击](macOS) 进入被选中: #\(redIndex)")
            }
            return
        }
        
        // 检查是否点击到圆圈
        if let tappedIndex = checkCircleTap(at: clickLocation) {
            // 点击到圆圈，设置状态
            isCircleTouching = true
            let record = records[tappedIndex]
            let tappedUUID = record.uuid
            createLineState(pointerId: 0, circleRecordUUID: tappedUUID, pointScreen: clickLocation)

            if linkingState == nil {
                linkingState = LinkingState(mode: .green, sourceUUID: tappedUUID, greenTouchCount: 1)
                pushLinking(tappedUUID)
            } else if var ls = linkingState {
                ls.greenTouchCount += 1
                linkingState = ls
            }
            Debugger.success("🎯 [圆圈触摸开始] 索引: #\(tappedIndex)")
            Debugger.log("🎯    → 记录类型: \(record.type.rawValue)")
            Debugger.log("🎯    → 记录内容: \(record.detail.prefix(30))...")
            Debugger.log("🎯    → 点击位置: (\(String(format: "%.1f", clickLocation.x)), \(String(format: "%.1f", clickLocation.y)))")
            Debugger.log("💻 [圆圈触摸开始] 状态: 正在操作圆圈，列表滚动已禁用")
            // 不继续传递事件
            return
        }

        // 行矩形点击候选：在 mouseUp 再判定 click（小位移），避免拖拽滚动时误触发
        if let hitIndex = indexAt(worldPoint: screenToWorld(clickLocation)),
           hitIndex >= 0, hitIndex < records.count
        {
            rowTapCandidateIndex = hitIndex
            rowTapCandidateUUID = records[hitIndex].uuid
            rowTapBeginPoint = clickLocation
            rowTapHasDragged = false
        }
        
        // 没有点击圆圈，重置状态
        isCircleTouching = false
        
        // 接受第一响应者状态，以便接收后续的滚动和键盘事件
        if let window = window, window.firstResponder != self {
            window.makeFirstResponder(self)
            Debugger.log("💻 mouseDown: 视图成为第一响应者")
        }
        super.mouseDown(with: event)
    }
    
    override func mouseUp(with event: NSEvent) {
        // HUD（CanvasUI）：抬手触发
        if canvasHudRuntime.downId(pointerId: 0) == canvasHudID {
            let loc = convert(event.locationInWindow, from: nil)
            _ = dispatchCanvasHudPointer(phase: .ended, location: loc)
            needsDisplay = true
            rowTapCandidateIndex = nil
            rowTapCandidateUUID = nil
            rowTapHasDragged = false
            super.mouseUp(with: event)
            return
        }
        
        // 鼠标释放时，重置状态
        if isCircleTouching {
            // 释放前检查连线末端是否命中“另一行”的绿色圆圈
            if let state = circleLineStates[0] {
                let endPoint = state.touchPoint
                if let hitIndex = circleIndexAt(worldPoint: endPoint),
                   let hitUUID = uuidForIndex(hitIndex),
                   hitUUID != state.circleRecordUUID
                {
                    Debugger.log("🟡 [连线结束命中](macOS) 行: #\(hitIndex)")
                    if let srcIndex = resolveIndex(state.circleRecordUUID),
                       srcIndex >= 0, srcIndex < records.count,
                       hitIndex >= 0, hitIndex < records.count
                    {
                        let edge = Edge(source: records[srcIndex], target: records[hitIndex])
                        if let json = edge.toJSONString() {
                            Debugger.log("🟩 Edge(macOS): \(json)")
                        }
                        let result = EdgeFileWriter.appendEdgeToFolderStore(edge)
                        switch result {
                        case .success:
                            Debugger.success("🟩💾 Edge 已写入 edgeStore1.txt(macOS): #\(srcIndex) → #\(hitIndex)")
                        case .failure(let err):
                            Debugger.error("🟩💾 Edge 写入失败(macOS): \(err.localizedDescription)")
                        }
                    } else {
                        Debugger.error("🟩 Edge 写入失败(macOS)：索引越界 srcUUID=\(String(state.circleRecordUUID.prefix(8)))… dst=#\(hitIndex)")
                    }
                } else {
                    Debugger.log("🟡 [连线结束](macOS)")
                }
            } else {
                Debugger.log("🟡 [连线结束](macOS)")
            }

            removeLineState(pointerId: 0)

            if var ls = linkingState, ls.mode == .green {
                ls.greenTouchCount = max(0, ls.greenTouchCount - 1)
                if ls.greenTouchCount == 0 {
                    Debugger.log("🟡 [连线结束](macOS) 源: uuid=\(String(ls.sourceUUID.prefix(8)))…")
                    popLinking(ls.sourceUUID)
                    linkingState = nil
                } else {
                    linkingState = ls
                }
            }

            isCircleTouching = false
            Debugger.log("💻 [圆圈触摸结束] 状态已重置，列表滚动已启用")
        }

        // 行点击：仅在未拖拽的情况下触发（mouseUp 判定）
        if let idx = rowTapCandidateIndex,
           !rowTapHasDragged,
           idx >= 0, idx < records.count,
           rowTapCandidateUUID == records[idx].uuid
        {
            let loc = convert(event.locationInWindow, from: nil)
            let dx = loc.x - rowTapBeginPoint.x
            let dy = loc.y - rowTapBeginPoint.y
            if abs(dx) <= rowTapMoveThreshold && abs(dy) <= rowTapMoveThreshold {
                if let window = window, window.firstResponder != self {
                    window.makeFirstResponder(self)
                }
                onRecordRectTap?(idx, records[idx])
            }
        }
        rowTapCandidateIndex = nil
        rowTapCandidateUUID = nil
        rowTapHasDragged = false

        super.mouseUp(with: event)
    }
    
    // 处理鼠标拖动（可选，支持拖动滚动）
    override func mouseDragged(with event: NSEvent) {
        // HUD（CanvasUI）：拖动（按压态/滑出取消/横向滚动）
        if canvasHudRuntime.downId(pointerId: 0) == canvasHudID {
            let loc = convert(event.locationInWindow, from: nil)
            _ = dispatchCanvasHudPointer(phase: .moved, location: loc)
            needsDisplay = true
            return
        }
        
        // 如果正在操作圆圈，阻止滚动
        if isCircleTouching {
            let loc = convert(event.locationInWindow, from: nil)
            updateLineState(pointerId: 0, pointScreen: loc)
            return
        }

        // mouseDown 起手在行矩形：若拖动超过阈值，则取消 click 语义
        if rowTapCandidateIndex != nil, !rowTapHasDragged {
            let loc = convert(event.locationInWindow, from: nil)
            let dx = loc.x - rowTapBeginPoint.x
            let dy = loc.y - rowTapBeginPoint.y
            if abs(dx) > rowTapMoveThreshold || abs(dy) > rowTapMoveThreshold {
                rowTapHasDragged = true
            }
        }
        
        // 缩放进行中：不允许同时滚动
        if isMagnifying { return }
        
        // 如果是静止状态（deltaY=0），不输出任何日志
        if event.deltaY == 0 {
            return
        }
        
        // 检查窗口是否有焦点
        let hasFocus = window?.isKeyWindow ?? false
        
        // 记录原始输入（只在窗口有焦点时输出）
        if hasFocus {
            let inputDirection = event.deltaY < 0 ? "向上↑" : (event.deltaY > 0 ? "向下↓" : "静止")
            Debugger.log("💻 [鼠标拖动] 输入: \(inputDirection), deltaY=\(event.deltaY)")
        }
        
        // 更新 contentOffset（向上拖动时 deltaY 为负，contentOffset 应增加）
        // 应用滚动倍数
        let oldOffset = contentOffset
        contentOffset -= (event.deltaY * scrollMultiplier) / max(zoomScale, 0.0001)
        let newOffset = contentOffset
        
        // 输出倍数效果
        // if scrollMultiplier != 1.0 {
        //     Debugger.log("💻   → 倍数效果: 输入\(String(format: "%.1f", event.deltaY))px × \(scrollMultiplier) = 滚动\(String(format: "%.1f", event.deltaY * scrollMultiplier))px")
        // }
        
        // 分析列表移动方向（只在窗口有焦点时输出日志）
        if newOffset != oldOffset {
            if hasFocus {
                let offsetChange = newOffset - oldOffset
                let listMoveDirection = offsetChange > 0 ? "列表向上移动↑" : "列表向下移动↓"
                let visibleContent = offsetChange > 0 ? "下方内容变可见" : "上方内容变可见"
                
                Debugger.log("💻   → contentOffset: \(String(format: "%.1f", oldOffset)) → \(String(format: "%.1f", newOffset)) (变化: \(String(format: "%+.1f", offsetChange)))")
                Debugger.log("💻   → \(listMoveDirection), \(visibleContent)")
                
                // 计算并输出可见条目
                let visible = calculateVisibleIndices()
                if let first = visible.first, let last = visible.last {
                    let visibleCount = visible.indices.count
                    if visibleCount <= 5 {
                        // 如果可见条目少，显示所有序号
                        let indexList = visible.indices.map { "#\($0)" }.joined(separator: ", ")
                        Debugger.log("💻   → 可见条目: [\(indexList)] (共\(visibleCount)个)")
                    } else {
                        // 如果可见条目多，只显示范围
                        Debugger.log("💻   → 可见条目: #\(first) ~ #\(last) (共\(visibleCount)个)")
                    }
                } else {
                    Debugger.log("💻   → 可见条目: 无")
                }
            }
        } else {
            if hasFocus {
                // 已经到达滚动边界
                let boundary = oldOffset == 0 ? "顶部边界" : "底部边界"
                Debugger.log("💻   → 已到达\(boundary)，contentOffset保持不变: \(String(format: "%.1f", oldOffset))")
                
                // 即使到达边界，也输出当前可见条目
                let visible = calculateVisibleIndices()
                if let first = visible.first, let last = visible.last {
                    let visibleCount = visible.indices.count
                    if visibleCount <= 5 {
                        let indexList = visible.indices.map { "#\($0)" }.joined(separator: ", ")
                        Debugger.log("💻   → 可见条目: [\(indexList)] (共\(visibleCount)个)")
                    } else {
                        Debugger.log("💻   → 可见条目: #\(first) ~ #\(last) (共\(visibleCount)个)")
                    }
                }
            }
        }
    }
    
    /// 更新视图的内容大小
    private func updateContentSize() {
        invalidateIntrinsicContentSize()
    }
    
    /// 计算所有 EventEntity 的总高度
    private func calculateTotalHeight() -> CGFloat {
        cachedTotalHeight
    }
    
    /// 计算当前可见的条目索引范围
    /// 返回值：(firstVisibleIndex, lastVisibleIndex, visibleIndices)
    fileprivate func calculateVisibleIndices() -> (first: Int?, last: Int?, indices: [Int]) {
        guard !displayItems.isEmpty else { return (nil, nil, []) }
        
        let drawingBounds = CGRect(x: 0, y: 0, width: customWidth ?? bounds.width, height: viewportScreenSize().height)
        let topWorld = contentOffset
        let bottomWorld = contentOffset + viewportWorldSize().height
        
        var visibleIndices: [Int] = []

        let visibleRange = EventListCanvasWorldList.visibleDisplayIndexRange(
            drawingBoundsWorld: drawingBounds,
            topWorld: topWorld,
            bottomWorld: bottomWorld,
            displayItems: displayItems,
            displayBaseMinY: displayBaseMinY,
            dateHeaderHeight: dateHeaderHeight
        )
        visibleIndices.reserveCapacity(min(64, visibleRange.count))
        for displayIndex in visibleRange {
            if case .record(let recordIndex) = displayItems[displayIndex] {
                visibleIndices.append(recordIndex)
            }
        }
        
        return (visibleIndices.first, visibleIndices.last, visibleIndices)
    }
    
    override var intrinsicContentSize: NSSize {
        // 优先使用自定义尺寸，否则使用计算值
        let width = customWidth ?? NSView.noIntrinsicMetric
        let height = customHeight ?? calculateTotalHeight()
        
        return NSSize(width: width, height: height)
    }
    
    /// 绘制所有 EventEntity（带虚拟化渲染优化）
    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        
        guard let context = NSGraphicsContext.current?.cgContext else { return }
        
        // 分区：顶部栏目独占上方区域；列表绘制/命中视口从栏目外框底边开始
        let drawingWidth = customWidth ?? bounds.width
        let fullHeight = customHeight ?? bounds.height
        let listTopScreen = listViewportTopYScreen()
        let listHeight = max(0, fullHeight - listTopScreen)
        let listViewportRectScreen = CGRect(x: 0, y: listTopScreen, width: drawingWidth, height: listHeight)
        let drawingBounds = CGRect(x: 0, y: 0, width: drawingWidth, height: listHeight)

        let topWorld = contentOffset
        let bottomWorld = contentOffset + viewportWorldSize().height

        // 泳道诊断：当退出“缩小泳道模式”时重置缓存（保证下次进入能再次输出）
        do {
            let perLevelW = indentWorldPerLevel()
            let laneMode = (featureZoomScale < 0.999 && perLevelW > 0.0001)
            if !laneMode, laneDiagWasActive {
                laneDiagWasActive = false
                laneDiagLastBucket = nil
                laneDiagLastLaneCount = nil
                laneDiagLastFirstLaneUUID = nil
                laneDiagLastFirstLaneCount = nil
                Debugger.log("🛣️ LaneDiag(macOS) | exit lane mode | scale=\(String(format: "%.4f", zoomScale)) perLevelW=\(String(format: "%.4f", perLevelW))")
            }
        }

        // 进入世界坐标绘制：统一走 CanvasWorldTransform + 视口裁剪（确保列表不会绘制到栏目区域）
        let worldTransform = CanvasWorldTransform(
            camera: CanvasCamera2D(scale: zoomScale, offsetWorld: CGPoint(x: contentOffsetX, y: contentOffset)),
            viewport: CanvasViewport(screenRect: listViewportRectScreen)
        )
        canvasWithWorldContext(context, transform: worldTransform, clipRectScreen: listViewportRectScreen) { context in
        
        // Thread 连线（macOS，缩小 < 100% 且开始缩进时显示）
        let indentPerLevel = indentWorldPerLevel()
        if featureZoomScale < 0.999, indentPerLevel > 0.0001 {
            context.saveGState()
            
            let horizontalGapPx: CGFloat = 4
            let nodeRadiusPx: CGFloat = 2.5
            let lineWidthPx: CGFloat = 1.0
            
            let s = max(zoomScale, 0.0001)
            let horizontalGapW = horizontalGapPx / s
            let nodeRadiusW = nodeRadiusPx / s
            let lineWidthW = lineWidthPx / s

            // 纯相机“泳道区域露出”（macOS）：把泳道线放到 world 的负 X 区域
            let gapW = laneToCardGapWorld()
            let lanePanelShiftW = gapW
            // 方向2：lane0 不裁切由“缩放时相机强制左对齐（laneModeMinOffsetX）”保证，
            // 因此 laneX 不再做 clamp（避免 lane0/1 间距被压扁导致视觉重叠）。
            
            context.setStrokeColor(NSColor.systemGray.withAlphaComponent(0.55).cgColor)
            context.setLineWidth(lineWidthW)
            context.setLineCap(.round)
            context.setLineJoin(.round)
            
            // 竖向泳道主干线：贯穿整个内容高度（在视口内呈现为“贯穿上下”）
            // 方案一：无Thread泳道放最左（level=0），真实 Thread 从 level=1 开始
            var lanePairs: [(key: String, value: Int)] = [(key: eventListUnthreadedLaneUUID, value: 0)]
            lanePairs.append(contentsOf: levelByThreadUUID.sorted { $0.value < $1.value })
            for (uuid, _) in lanePairs {
                guard let lx = laneX(for: uuid) else { continue }
                context.beginPath()
                context.move(to: CGPoint(x: lx, y: 0))
                context.addLine(to: CGPoint(x: lx, y: cachedTotalHeight))
                context.strokePath()
            }
            
            struct ThreadNode {
                let recordIndex: Int
                let threadUUID: String
                let laneX: CGFloat
                let nodeCenter: CGPoint
                let rectMinX: CGFloat
            }
            
            /// 为记录选择其“主泳道”
            /// - 无 threadRefs / refs 全部失效：归入无Thread泳道
            /// - refs 含多个已知 Thread：选 lastActivity 最大者（与旧逻辑一致）
            func mainThreadUUID(for recordIndex: Int) -> String {
                guard recordIndex >= 0, recordIndex < records.count else { return eventListUnthreadedLaneUUID }
                let refs = records[recordIndex].threadRefs ?? []
                guard !refs.isEmpty else { return eventListUnthreadedLaneUUID }

                let knownRefs = refs.filter { levelByThreadUUID[$0] != nil }
                guard !knownRefs.isEmpty else { return eventListUnthreadedLaneUUID }

                var bestUUID: String = knownRefs[0]
                var bestTime: String = lastActivityByThreadUUID[bestUUID] ?? ""
                for uuid in knownRefs {
                    let t = lastActivityByThreadUUID[uuid] ?? ""
                    if t > bestTime || (t == bestTime && uuid < bestUUID) {
                        bestUUID = uuid
                        bestTime = t
                    }
                }
                return bestUUID
            }
            
            func laneX(for threadUUID: String) -> CGFloat? {
                let lvl: Int
                if threadUUID == eventListUnthreadedLaneUUID {
                    lvl = 0
                } else {
                    guard let l = levelByThreadUUID[threadUUID] else { return nil }
                    lvl = l
                }
                let raw = drawingBounds.minX + 12 + CGFloat(lvl) * indentPerLevel - gapW - lanePanelShiftW
                return raw
            }
            
            var nodes: [ThreadNode] = []
            nodes.reserveCapacity(64)
            var includedRecordIndices = Set<Int>()
            var visibleScrollingRecordIndices: [Int] = []
            visibleScrollingRecordIndices.reserveCapacity(64)
            
            // 1) 先收集“随内容滚动”的可见 records（排除 pinned/anchored，避免重复）
            let visibleDisplayRange = EventListCanvasWorldList.visibleDisplayIndexRange(
                drawingBoundsWorld: drawingBounds,
                topWorld: topWorld,
                bottomWorld: bottomWorld,
                displayItems: displayItems,
                displayBaseMinY: displayBaseMinY,
                dateHeaderHeight: dateHeaderHeight
            )
            for displayIndex in visibleDisplayRange {
                guard case .record(let recordIndex) = displayItems[displayIndex] else { continue }
                if (anchoredEdge != .none && anchoredIndex == recordIndex)
                    || pinnedTopIndices.contains(recordIndex)
                    || pinnedBottomIndices.contains(recordIndex) {
                    continue
                }
                
                let itemMinY = drawingBounds.minY + displayBaseMinY[displayIndex]
                let itemRect = CGRect(
                    x: drawingBounds.minX + 12 + indentWorld(for: recordIndex),
                    y: itemMinY,
                    width: drawingBounds.width - 24,
                    height: EventEntity.itemHeight
                )

                // 记录可见集合：用于 lane0 “混分组”诊断（无 threadRefs / orphan refs 也要统计）
                visibleScrollingRecordIndices.append(recordIndex)
                
                let t = mainThreadUUID(for: recordIndex)
                guard let lx = laneX(for: t) else { continue }
                
                nodes.append(ThreadNode(
                    recordIndex: recordIndex,
                    threadUUID: t,
                    laneX: lx,
                    nodeCenter: CGPoint(x: lx, y: itemRect.midY),
                    rectMinX: itemRect.minX
                ))
                includedRecordIndices.insert(recordIndex)
            }

            // 2) 顶部 pinned
            if !pinnedTopIndices.isEmpty {
                for (stackIdx, recordIndex) in pinnedTopIndices.enumerated() {
                    guard recordIndex >= 0, recordIndex < records.count else { continue }
                    guard !includedRecordIndices.contains(recordIndex) else { continue }
                    let pinnedRect = anchoredPinnedRect(in: drawingBounds, recordIndex: recordIndex, stackOffset: stackIdx)
                    let t = mainThreadUUID(for: recordIndex)
                    guard let lx = laneX(for: t) else { continue }
                    nodes.append(ThreadNode(
                        recordIndex: recordIndex,
                        threadUUID: t,
                        laneX: lx,
                        nodeCenter: CGPoint(x: lx, y: pinnedRect.midY),
                        rectMinX: pinnedRect.minX
                    ))
                    includedRecordIndices.insert(recordIndex)
                }
            }

            // 3) 底部 pinned
            if !pinnedBottomIndices.isEmpty {
                for (stackIdx, recordIndex) in pinnedBottomIndices.enumerated() {
                    guard recordIndex >= 0, recordIndex < records.count else { continue }
                    guard !includedRecordIndices.contains(recordIndex) else { continue }
                    let pinnedRect = anchoredPinnedRectBottom(in: drawingBounds, recordIndex: recordIndex, stackOffset: stackIdx)
                    let t = mainThreadUUID(for: recordIndex)
                    guard let lx = laneX(for: t) else { continue }
                    nodes.append(ThreadNode(
                        recordIndex: recordIndex,
                        threadUUID: t,
                        laneX: lx,
                        nodeCenter: CGPoint(x: lx, y: pinnedRect.midY),
                        rectMinX: pinnedRect.minX
                    ))
                    includedRecordIndices.insert(recordIndex)
                }
            }

            // 4) 单锚 pinned（若存在且未被上面覆盖）
            if let aIndex = anchoredIndex,
               anchoredEdge != .none,
               aIndex >= 0, aIndex < records.count,
               !includedRecordIndices.contains(aIndex),
               !pinnedTopIndices.contains(aIndex),
               !pinnedBottomIndices.contains(aIndex) {
                let pinnedRect = anchoredPinnedRect(in: drawingBounds, recordIndex: aIndex)
                let t = mainThreadUUID(for: aIndex)
                if let lx = laneX(for: t) {
                    nodes.append(ThreadNode(
                        recordIndex: aIndex,
                        threadUUID: t,
                        laneX: lx,
                        nodeCenter: CGPoint(x: lx, y: pinnedRect.midY),
                        rectMinX: pinnedRect.minX
                    ))
                    includedRecordIndices.insert(aIndex)
                }
            }
            
            // 泳道诊断：第一条泳道（level 最小的 lane）分组与位置（仅在缩小泳道模式输出，且低频）
            do {
                let enteringLaneMode = !laneDiagWasActive
                laneDiagWasActive = true
                
                // 0.1% bucket（1000=100%）；用于降采样避免刷屏
                let bucket = Int((zoomScale * 1000).rounded())
                let laneCount = lanePairs.count
                let gapW = laneToCardGapWorld()
                let lanePanelShiftW = gapW
                let indentPxPerLevel = indentPerLevel * zoomScale
                
                // nodes: threadUUID -> count
                var countByUUID: [String: Int] = [:]
                countByUUID.reserveCapacity(min(32, laneCount))
                for n in nodes {
                    countByUUID[n.threadUUID, default: 0] += 1
                }
                
                let firstUUID = lanePairs.first?.0
                let firstLvl = lanePairs.first?.1
                let firstCount = firstUUID.map { countByUUID[$0] ?? 0 } ?? 0
                
                let shouldLog: Bool = {
                    if enteringLaneMode { return true }
                    if laneDiagLastBucket == nil { return true }
                    if let last = laneDiagLastBucket, abs(bucket - last) >= 10 { return true } // 约 1%
                    if laneDiagLastLaneCount != laneCount { return true }
                    if laneDiagLastFirstLaneUUID != firstUUID { return true }
                    if laneDiagLastFirstLaneCount != firstCount { return true }
                    return false
                }()
                
                if shouldLog {
                    laneDiagLastBucket = bucket
                    laneDiagLastLaneCount = laneCount
                    laneDiagLastFirstLaneUUID = firstUUID
                    laneDiagLastFirstLaneCount = firstCount
                    
                    func fmt(_ v: CGFloat) -> String { String(format: "%.3f", v) }
                    
                    let firstTitle: String = {
                        guard let u = firstUUID else { return "-" }
                        if u == eventListUnthreadedLaneUUID { return eventListUnthreadedLaneTitle }
                        return threads.first(where: { $0.uuid == u })?.title ?? "-"
                    }()
                    let firstAct = firstUUID.flatMap { u in lastActivityByThreadUUID[u] } ?? ""
                    let firstLvlVal = firstLvl ?? -1
                    
                    let camX = contentOffsetX
                    let minX = laneModeMinOffsetX()
                    let firstRaw: CGFloat = {
                        guard let lvl = firstLvl else { return 0 }
                        return drawingBounds.minX + 12 + CGFloat(lvl) * indentPerLevel - gapW - lanePanelShiftW
                    }()
                    let firstX: CGFloat = {
                        guard firstUUID != nil else { return 0 }
                        return firstRaw
                    }()
                    let firstScreenX: CGFloat = (firstX - camX) * zoomScale
                    
                    let sepToSecondPx: CGFloat = {
                        guard lanePairs.count >= 2 else { return 0 }
                        let second = lanePairs[1]
                        let raw2 = drawingBounds.minX + 12 + CGFloat(second.1) * indentPerLevel - gapW - lanePanelShiftW
                        return (raw2 - firstX) * zoomScale
                    }()
                    
                    Debugger.log(
                        "🛣️ LaneDiag(macOS) | scale=\(String(format: "%.4f", zoomScale)) bucket=\(bucket) | indentPxPerLevel=\(String(format: "%.2f", indentPxPerLevel)) indentW=\(fmt(indentPerLevel)) gapW=\(fmt(gapW)) panelShiftW=\(fmt(lanePanelShiftW)) | camX=\(fmt(camX)) minX=\(fmt(minX)) firstScreenX=\(String(format: "%.2f", firstScreenX)) | lanes=\(laneCount) nodes=\(nodes.count) | first(lvl=\(firstLvlVal))=\(firstTitle) \(String(firstUUID?.prefix(6) ?? "nil")) act=\(firstAct) count=\(firstCount) laneX=\(fmt(firstX)) raw=\(fmt(firstRaw)) sepTo2ndPx=\(String(format: "%.2f", sepToSecondPx))"
                    )
                    
                    let laneSample = lanePairs.prefix(3).map { (u, lvl) -> String in
                        let title: String = {
                            if u == eventListUnthreadedLaneUUID { return eventListUnthreadedLaneTitle }
                            return threads.first(where: { $0.uuid == u })?.title ?? "-"
                        }()
                        let raw = drawingBounds.minX + 12 + CGFloat(lvl) * indentPerLevel - gapW - lanePanelShiftW
                        return "lvl\(lvl) x\(fmt(raw)) \(String(title.prefix(10))) \(String(u.prefix(6)))"
                    }.joined(separator: " | ")
                    Debugger.log("🛣️ LaneDiag(macOS) | laneSample: \(laneSample)")

                    // lane0 混分组诊断：cardLvl=0 的可见记录中，区分
                    // - 无 threadRefs（真正“无 Thread”）
                    // - threadRefs 存在但 threads 中找不到（orphan refs）
                    // - 归属 lane0 Thread（firstUUID）
                    do {
                        var seen = Set<Int>()
                        seen.reserveCapacity(
                            visibleScrollingRecordIndices.count
                                + pinnedTopIndices.count
                                + pinnedBottomIndices.count
                                + 4
                        )

                        var lvl0Total = 0
                        var lvl0NoRefs = 0
                        var lvl0OrphanRefs = 0
                        var lvl0KnownRefs = 0

                        var sampleNoRefs: [String] = []
                        var sampleOrphan: [String] = []
                        var sampleKnownRefs: [String] = []

                        func pushSample(_ arr: inout [String], _ s: String) {
                            if arr.count < 3 { arr.append(s) }
                        }

                        func classify(_ recordIndex: Int) {
                            guard recordIndex >= 0, recordIndex < records.count else { return }
                            if seen.contains(recordIndex) { return }
                            seen.insert(recordIndex)

                            let r = records[recordIndex]
                            let cardLvl = levelByRecordIndex[recordIndex] ?? 0
                            guard cardLvl == 0 else { return }

                            lvl0Total += 1

                            let refs = r.threadRefs ?? []
                            if refs.isEmpty {
                                lvl0NoRefs += 1
                                pushSample(&sampleNoRefs, "rec#\(recordIndex) \(String(r.uuid.prefix(6))) type=\(r.type.rawValue) time=\(r.time)")
                                return
                            }

                            let knownLevels = refs.compactMap { levelByThreadUUID[$0] }
                            if knownLevels.isEmpty {
                                lvl0OrphanRefs += 1
                                let refSample = refs.prefix(3).map { String($0.prefix(6)) }.joined(separator: ",")
                                pushSample(&sampleOrphan, "rec#\(recordIndex) \(String(r.uuid.prefix(6))) type=\(r.type.rawValue) refs=[\(refSample)]")
                                return
                            }

                            // 正常情况下：已知 Thread 的记录应当被分到 level>=1，不应出现在 lvl0。
                            // 若这里计数>0，说明 level 计算或 threads/ref 数据存在异常。
                            lvl0KnownRefs += 1
                            let main = mainThreadUUID(for: recordIndex)
                            let refSample = refs.prefix(3).map { String($0.prefix(6)) }.joined(separator: ",")
                            pushSample(&sampleKnownRefs, "rec#\(recordIndex) \(String(r.uuid.prefix(6))) type=\(r.type.rawValue) main=\(String(main.prefix(6))) refs=[\(refSample)]")
                        }

                        for i in visibleScrollingRecordIndices { classify(i) }
                        for i in pinnedTopIndices { classify(i) }
                        for i in pinnedBottomIndices { classify(i) }
                        if let aIndex = anchoredIndex, anchoredEdge != .none { classify(aIndex) }

                        Debugger.log(
                            "🛣️ LaneMix(macOS) | lvl0 total=\(lvl0Total) noRefs=\(lvl0NoRefs) orphanRefs=\(lvl0OrphanRefs) knownRefs=\(lvl0KnownRefs)"
                        )
                        if !sampleNoRefs.isEmpty {
                            Debugger.log("🛣️ LaneMix(macOS) | sampleNoRefs: \(sampleNoRefs.joined(separator: " | "))")
                        }
                        if !sampleOrphan.isEmpty {
                            Debugger.log("🛣️ LaneMix(macOS) | sampleOrphan: \(sampleOrphan.joined(separator: " | "))")
                        }
                        if !sampleKnownRefs.isEmpty {
                            Debugger.log("🛣️ LaneMix(macOS) | sampleKnownRefs: \(sampleKnownRefs.joined(separator: " | "))")
                        }
                    }
                    
                    if let fu = firstUUID, firstCount > 0 {
                        let sampleNodes = nodes.filter { $0.threadUUID == fu }.prefix(5)
                        for n in sampleNodes {
                            let r = records[n.recordIndex]
                            let cardLvl = levelByRecordIndex[n.recordIndex] ?? -1
                            let refs = r.threadRefs ?? []
                            let times = refs.map { u in
                                let t = lastActivityByThreadUUID[u] ?? ""
                                return "\(u.prefix(6)):\(t)"
                            }.joined(separator: ",")
                            let spanPx = (n.rectMinX - n.laneX) * zoomScale
                            Debugger.log(
                                "🛣️ LaneFirst(macOS) | rec#\(n.recordIndex) uuid=\(String(r.uuid.prefix(6))) type=\(r.type.rawValue) cardLvl=\(cardLvl) refs=\(refs) times=[\(times)] laneX=\(fmt(n.laneX)) rectMinX=\(fmt(n.rectMinX)) spanPx=\(String(format: "%.1f", spanPx))"
                            )
                        }
                    }
                }
            }
            
            nodes.sort { $0.nodeCenter.y < $1.nodeCenter.y }
            for n in nodes {
                let endX = n.rectMinX - horizontalGapW
                context.beginPath()
                context.move(to: n.nodeCenter)
                context.addLine(to: CGPoint(x: endX, y: n.nodeCenter.y))
                context.strokePath()
            }
            
            context.setFillColor(NSColor.systemGray.withAlphaComponent(0.7).cgColor)
            for n in nodes {
                let r = CGRect(
                    x: n.nodeCenter.x - nodeRadiusW,
                    y: n.nodeCenter.y - nodeRadiusW,
                    width: nodeRadiusW * 2,
                    height: nodeRadiusW * 2
                )
                context.fillEllipse(in: r)
            }
            
            context.restoreGState()
        }
        
        let decorV = eventListDecorVisibility(zoomScale: featureZoomScale)

        // 虚拟化渲染统计（抽离为 CanvasUI world 组件）
        let stat = EventListCanvasWorldList.drawVisibleItems(
            context: context,
            drawingBoundsWorld: drawingBounds,
            topWorld: topWorld,
            bottomWorld: bottomWorld,
            displayItems: displayItems,
            displayBaseMinY: displayBaseMinY,
            dateHeaderHeight: dateHeaderHeight,
            recordDecorStyle: .iOSFull,
            decorVisibility: decorV,
            highlightThreadUUID: highlightThreadUUID,
            dimAlpha: 0.28,
            records: records,
            indentWorldForRecordIndex: { indentWorld(for: $0) },
            contentRectForRecordIndex: { idx, b, off in contentRectForRecordIndex(idx, in: b, offset: off) },
            contentOffsetWorld: contentOffset,
            anchoredEdgeIsPinned: { idx in anchoredEdge != .none && anchoredIndex == idx },
            pinnedTopContains: { pinnedTopIndices.contains($0) },
            pinnedBottomContains: { pinnedBottomIndices.contains($0) }
        )
        var visibleCount = stat.visibleCount
        var skippedCount = stat.skippedCount

        // 顶部/底部堆叠 + 单锚悬浮绘制（CanvasUI world 组件）
        EventListCanvasWorldList.drawPinnedOverlays(
            context: context,
            drawingBoundsWorld: drawingBounds,
            pinnedTopIndices: pinnedTopIndices,
            pinnedBottomIndices: pinnedBottomIndices,
            anchoredIndex: anchoredIndex,
            anchoredEdgeIsPinned: anchoredEdge != .none,
            records: records,
            pinnedDecorStyle: .iOSFull,
            anchoredDecorStyle: .iOSAnchored,
            decorVisibility: decorV,
            highlightThreadUUID: highlightThreadUUID,
            dimAlpha: 0.28,
            pinnedTopRect: { anchoredPinnedRect(in: drawingBounds, recordIndex: $0, stackOffset: $1) },
            pinnedBottomRect: { anchoredPinnedRectBottom(in: drawingBounds, recordIndex: $0, stackOffset: $1) },
            anchoredRect: { anchoredPinnedRect(in: drawingBounds, recordIndex: $0) }
        )

        // overlay rect 统一计算
        let overlayPinnedTopRect: (Int, Int) -> CGRect = { anchoredPinnedRect(in: drawingBounds, recordIndex: $0, stackOffset: $1) }
        let overlayPinnedBottomRect: (Int, Int) -> CGRect = { anchoredPinnedRectBottom(in: drawingBounds, recordIndex: $0, stackOffset: $1) }
        let overlayAnchoredRect: (Int) -> CGRect = { anchoredPinnedRect(in: drawingBounds, recordIndex: $0) }
        let overlayScrollingRect: (Int) -> CGRect? = { contentRectForRecordIndex($0, in: drawingBounds, offset: contentOffset) }

        // 绘制圆圈连线（绿圈拖拽）
        if decorV > eventListDecorVisibilityEpsilon && !circleLineStates.isEmpty {
            let dragStates: [(circleRecordUUID: String, touchPoint: CGPoint)] = circleLineStates.values.map { ($0.circleRecordUUID, $0.touchPoint) }
            let segments = EventListCanvasWorldList.circleDragSegments(
                states: dragStates,
                resolveIndex: { resolveIndex($0) },
                circleCenter: { circleCenter(for: $0, in: drawingBounds) }
            )
            EventListCanvasWorldList.strokeDashedSegments(
                context: context,
                segments: segments,
                strokeColor: NSColor.systemGreen.withAlphaComponent(0.7).cgColor,
                lineWidth: 2,
                dash: [4, 3]
            )
        }

        // 高亮A：绿圈拖拽触点进入的行（红色）
        if decorV > eventListDecorVisibilityEpsilon && !circleLineStates.isEmpty {
            let dragStates: [(circleRecordUUID: String, touchPoint: CGPoint)] = circleLineStates.values.map { ($0.circleRecordUUID, $0.touchPoint) }
            var highlightIndices = EventListCanvasWorldList.circleDragHighlightIndices(
                states: dragStates,
                resolveIndex: { resolveIndex($0) },
                indexAtWorldPoint: { indexAt(worldPoint: $0) }
            )
            highlightIndices = Set(highlightIndices.filter { $0 >= 0 && $0 < records.count })
            if !highlightIndices.isEmpty {
                let overlayColor = NSColor.systemRed.withAlphaComponent(0.15).cgColor
                let rects = EventListCanvasWorldList.rectsForRecordIndices(
                    highlightIndices,
                    drawingBoundsWorld: drawingBounds,
                    pinnedTopIndices: pinnedTopIndices,
                    pinnedBottomIndices: pinnedBottomIndices,
                    anchoredIndex: anchoredIndex,
                    anchoredEdgeIsPinned: anchoredEdge != .none,
                    pinnedTopRect: overlayPinnedTopRect,
                    pinnedBottomRect: overlayPinnedBottomRect,
                    anchoredRect: overlayAnchoredRect,
                    scrollingRect: overlayScrollingRect
                )
                EventListCanvasWorldList.fillOverlayRects(context: context, rects: rects, color: overlayColor)
            }
        }

        // 蓝色高亮：红圈“被选中状态”的行（多选）
        if !selectedIndices.isEmpty {
            let overlayColor = NSColor.systemBlue.withAlphaComponent(0.15).cgColor
            let safeSelected = selectedIndices.filter { $0 >= 0 && $0 < records.count }
            let rects = EventListCanvasWorldList.rectsForRecordIndices(
                safeSelected,
                drawingBoundsWorld: drawingBounds,
                pinnedTopIndices: pinnedTopIndices,
                pinnedBottomIndices: pinnedBottomIndices,
                anchoredIndex: anchoredIndex,
                anchoredEdgeIsPinned: anchoredEdge != .none,
                pinnedTopRect: overlayPinnedTopRect,
                pinnedBottomRect: overlayPinnedBottomRect,
                anchoredRect: overlayAnchoredRect,
                scrollingRect: overlayScrollingRect
            )
            EventListCanvasWorldList.fillOverlayRects(context: context, rects: rects, color: overlayColor)
        }

        // 黄色高亮：连线源行（置于蓝色之上）
        if let ls = linkingState, let idx = resolveIndex(ls.sourceUUID), idx >= 0, idx < records.count {
            let overlayColor = NSColor.systemYellow.withAlphaComponent(0.18).cgColor
            let rectToHighlight = EventListCanvasWorldList.rectForRecordIndex(
                idx,
                drawingBoundsWorld: drawingBounds,
                pinnedTopIndices: pinnedTopIndices,
                pinnedBottomIndices: pinnedBottomIndices,
                anchoredIndex: anchoredIndex,
                anchoredEdgeIsPinned: anchoredEdge != .none,
                pinnedTopRect: overlayPinnedTopRect,
                pinnedBottomRect: overlayPinnedBottomRect,
                anchoredRect: overlayAnchoredRect,
                scrollingRect: overlayScrollingRect
            )
            EventListCanvasWorldList.fillOverlayRects(context: context, rects: [rectToHighlight], color: overlayColor)
        }
        } // end canvasWithWorldContext(world-space)
        
        // HUD（屏幕坐标，不随缩放/滚动；包含 dropdown overlay，应绘制在列表之上）
        drawHUDScreenSpace(context: context)
        
        // 在裁剪区域外绘制边框（边框固定，不随内容滚动）
        if showBorder {
            let borderPath = NSBezierPath(rect: listViewportRectScreen)
            NSColor.systemBlue.setStroke()
            borderPath.lineWidth = 2
            borderPath.stroke()
        }
        
        // 输出虚拟化渲染统计
        // Debugger.log("💻 虚拟化渲染统计:")
        // Debugger.log("💻   - 总 EventEntity 数: \(records.count)")
        // Debugger.log("💻   - 实际绘制数: \(visibleCount)")
        // Debugger.log("💻   - 跳过绘制数: \(skippedCount)")
        // if records.count > 0 {
        //     let efficiency = Double(visibleCount) / Double(records.count) * 100
        //     Debugger.log("💻   - 渲染效率: \(String(format: "%.1f%%", efficiency)) (仅绘制可见部分)")
        // }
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
