//
//  EventListDetailSplitContainer.swift
//  Thread_Ver_0
//
//  EventMap: EventList + DetailView split container (native, draggable divider)
//

import Foundation
import CoreGraphics
import QuartzCore

#if os(iOS)
import UIKit

/// EventListDetailSplitContainerView (iOS)
/// - Purpose:
///   - 方案二：在原生 UIView 内部实现“上 EventList / 下 DetailView”的分屏容器
///   - 支持：点击行后分割线从底部动画上移到中线(50/50)，以及拖动分割线实时调整比例
final class EventListDetailSplitContainerView: UIView {
    // MARK: - Subviews
    let listView: EventListDrawView = {
        let v = EventListDrawView()
        v.backgroundColor = .clear
        v.isMultipleTouchEnabled = true
        return v
    }()

    let detailView: DetailView = {
        let v = DetailView()
        v.alpha = 0
        return v
    }()

    private let dividerHandleView: UIView = {
        let v = UIView()
        v.backgroundColor = .clear
        // 初始不可见/不可交互（避免挡住列表底部交互）
        v.alpha = 0
        v.isUserInteractionEnabled = false
        return v
    }()

    private let dividerLineLayer: CALayer = {
        let l = CALayer()
        l.backgroundColor = UIColor.separator.cgColor
        // 初始不可见（不使用 isHidden 参与动画/过渡）
        l.opacity = 0
        return l
    }()

    // MARK: - Layout / State
    /// 上方 list 占比（0..1）。1=仅 list；0.5=上下各半
    private(set) var splitRatio: CGFloat = 1.0

    /// 最小 pane 高度（pt），防止拖到 0 导致命中/视口计算异常
    var minPaneHeight: CGFloat = 120

    /// 分割线可拖动区域高度（pt）
    var dividerHandleHeight: CGFloat = 24

    /// show 时的目标比例（中线=0.5）
    var showTargetRatio: CGFloat = 0.5

    private var panBeganRatio: CGFloat = 1.0
    
    // MARK: - Explicit ratio animation (iOS)
    private var ratioDisplayLink: CADisplayLink? = nil
    private var ratioAnimStartTime: CFTimeInterval = 0
    private let ratioAnimDuration: CFTimeInterval = 0.28
    private var ratioAnimFrom: CGFloat = 1.0
    private var ratioAnimTo: CGFloat = 1.0

    // MARK: - Init
    override init(frame: CGRect) {
        super.init(frame: frame)
        commonInit()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        commonInit()
    }

    private func commonInit() {
        clipsToBounds = true
        addSubview(listView)
        addSubview(detailView)
        addSubview(dividerHandleView)
        layer.addSublayer(dividerLineLayer)
        
        // 初始为“仅列表”：分割线/手柄保持透明（避免挡住列表底部交互）
        dividerHandleView.alpha = 0
        dividerHandleView.isUserInteractionEnabled = false
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        dividerLineLayer.opacity = 0
        CATransaction.commit()

        let pan = UIPanGestureRecognizer(target: self, action: #selector(handleDividerPan(_:)))
        pan.cancelsTouchesInView = true
        dividerHandleView.addGestureRecognizer(pan)
    }
    
    deinit {
        stopRatioAnimation()
    }

    // MARK: - Public
    func showDetail(animated: Bool = true) {
        // 若已展开并且用户已拖动调整比例，则不强制回到 0.5，避免打断用户布局
        if splitRatio < 0.999 { return }
        setSplitRatio(showTargetRatio, animated: animated)
    }

    func hideDetail(animated: Bool = true) {
        setSplitRatio(1.0, animated: animated)
    }

    func setSplitRatio(_ ratio: CGFloat, animated: Bool) {
        let target: CGFloat
        if ratio >= 0.999 {
            target = 1.0
        } else {
            target = clampRatio(ratio, containerH: bounds.height)
        }
        if animated {
            // 显式动画：displayLink 每帧推进 splitRatio（不使用 isHidden 做“显示/过渡”）
            startRatioAnimation(to: target)
        } else {
            stopRatioAnimation()
            splitRatio = target
            layoutChildren()
            finishVisibilityAfterLayout()
        }
    }

    // MARK: - Layout
    override func layoutSubviews() {
        super.layoutSubviews()
        layoutChildren()
        finishVisibilityAfterLayout()
    }

    private func layoutChildren() {
        let w = bounds.width
        let h = bounds.height
        guard w > 1, h > 1 else { return }

        let ratio = (splitRatio >= 0.999) ? 1.0 : clampRatio(splitRatio, containerH: h)
        let dividerY = h * ratio
        let chromeVisible = ratio < 0.999

        // panes
        let listFrame = CGRect(x: 0, y: 0, width: w, height: dividerY)
        let detailFrame = CGRect(x: 0, y: dividerY, width: w, height: max(0, h - dividerY))
        listView.frame = listFrame
        detailView.frame = detailFrame

        // divider line (1px)
        let scale = max(1, window?.screen.scale ?? UIScreen.main.scale)
        let lineH = 1 / scale
        // 禁用 CALayer 的隐式 actions（显式动画只由 splitRatio 插值驱动）
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        dividerLineLayer.frame = CGRect(x: 0, y: dividerY - lineH / 2, width: w, height: lineH)
        dividerLineLayer.opacity = chromeVisible ? 1 : 0
        CATransaction.commit()

        // draggable handle
        let handleH = max(8, dividerHandleHeight)
        let handleY = max(0, min(h - handleH, dividerY - handleH / 2))
        dividerHandleView.frame = CGRect(x: 0, y: handleY, width: w, height: handleH)

        // keep list calculations consistent with pane size (avoid redundant didSet)
        if (listView.customHeight ?? -1) != listFrame.height { listView.customHeight = listFrame.height }
        if (listView.customWidth ?? -1) != w { listView.customWidth = w }
    }

    private func finishVisibilityAfterLayout() {
        let effective = (splitRatio >= 0.999) ? 1.0 : clampRatio(splitRatio, containerH: bounds.height)
        let isVisible = effective < 0.999
        let a: CGFloat = isVisible ? 1 : 0

        if detailView.alpha != a { detailView.alpha = a }
        if dividerHandleView.alpha != a { dividerHandleView.alpha = a }
        dividerHandleView.isUserInteractionEnabled = isVisible
    }

    private func clampRatio(_ ratio: CGFloat, containerH: CGFloat) -> CGFloat {
        guard containerH > 1 else { return max(0, min(1, ratio)) }
        let minR = minPaneHeight / containerH
        let maxR = 1 - (minPaneHeight / containerH)
        if minR >= maxR { return 1.0 } // container too small: fallback to list-only
        return max(minR, min(maxR, ratio))
    }

    // MARK: - Gesture
    @objc private func handleDividerPan(_ gr: UIPanGestureRecognizer) {
        let h = bounds.height
        guard h > 1 else { return }

        switch gr.state {
        case .began:
            stopRatioAnimation()
            panBeganRatio = splitRatio
        case .changed:
            let dy = gr.translation(in: self).y
            let next = panBeganRatio + (dy / h)
            splitRatio = clampRatio(next, containerH: h)
            layoutChildren()
            finishVisibilityAfterLayout()
            listView.setNeedsDisplay()
        case .ended, .cancelled, .failed:
            // no snap; keep user-defined ratio
            break
        default:
            break
        }
    }
    
    // MARK: - Explicit animation helpers (iOS)
    private func startRatioAnimation(to target: CGFloat) {
        stopRatioAnimation()
        ratioAnimFrom = splitRatio
        ratioAnimTo = target
        ratioAnimStartTime = CACurrentMediaTime()
        
        let dl = CADisplayLink(target: self, selector: #selector(handleRatioDisplayLink(_:)))
        dl.add(to: .main, forMode: .common)
        ratioDisplayLink = dl
    }
    
    private func stopRatioAnimation() {
        ratioDisplayLink?.invalidate()
        ratioDisplayLink = nil
    }
    
    private func easeInOut(_ t: CGFloat) -> CGFloat {
        // smoothstep: 3t^2 - 2t^3
        return t * t * (3 - 2 * t)
    }
    
    @objc private func handleRatioDisplayLink(_ dl: CADisplayLink) {
        let elapsed = CACurrentMediaTime() - ratioAnimStartTime
        let raw = max(0, min(1, elapsed / ratioAnimDuration))
        let t = easeInOut(CGFloat(raw))
        splitRatio = ratioAnimFrom + (ratioAnimTo - ratioAnimFrom) * t
        layoutChildren()
        finishVisibilityAfterLayout()
        
        if raw >= 1 {
            stopRatioAnimation()
            splitRatio = ratioAnimTo
            layoutChildren()
            finishVisibilityAfterLayout()
        }
    }
}

#elseif os(macOS)

import AppKit

private final class DividerHandleMacView: NSView {
    var isHitTestEnabled: Bool = true

    override func hitTest(_ point: NSPoint) -> NSView? {
        guard isHitTestEnabled else { return nil }
        return super.hitTest(point)
    }
}

/// EventListDetailSplitContainerViewMac (macOS)
/// - Purpose:
///   - 方案二：在原生 NSView 内部实现“上 EventList / 下 DetailView”的分屏容器
///   - 支持：show 动画到中线(50/50) + 拖动分割线实时调整比例
final class EventListDetailSplitContainerViewMac: NSView {
    // MARK: - Subviews
    let listView: EventListDrawViewMac = {
        let v = EventListDrawViewMac()
        v.wantsLayer = true
        return v
    }()

    let detailView: DetailView = {
        let v = DetailView()
        v.alphaValue = 0
        return v
    }()

    private let dividerHandleView: DividerHandleMacView = {
        let v = DividerHandleMacView()
        v.wantsLayer = true
        v.layer?.backgroundColor = nil
        // 初始不可见/不可交互（避免挡住列表底部交互）
        v.alphaValue = 0
        v.isHitTestEnabled = false
        return v
    }()

    private let dividerLineLayer: CALayer = {
        let l = CALayer()
        l.backgroundColor = NSColor.separatorColor.cgColor
        // 初始不可见（不使用 isHidden 参与动画/过渡）
        l.opacity = 0
        return l
    }()

    // MARK: - Layout / State
    override var isFlipped: Bool { true }

    private(set) var splitRatio: CGFloat = 1.0
    var minPaneHeight: CGFloat = 120
    var dividerHandleHeight: CGFloat = 24
    var showTargetRatio: CGFloat = 0.5

    private var panBeganRatio: CGFloat = 1.0
    
    // MARK: - Explicit ratio animation (macOS)
    private var ratioTimer: Timer? = nil
    private var ratioAnimStartTime: TimeInterval = 0
    private let ratioAnimDuration: TimeInterval = 0.28
    private var ratioAnimFrom: CGFloat = 1.0
    private var ratioAnimTo: CGFloat = 1.0

    // MARK: - Init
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
        layer?.addSublayer(dividerLineLayer)

        addSubview(listView)
        addSubview(detailView)
        addSubview(dividerHandleView)

        // 初始为“仅列表”：分割线/手柄保持透明（避免挡住列表底部交互）
        dividerHandleView.alphaValue = 0
        dividerHandleView.isHitTestEnabled = false
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        dividerLineLayer.opacity = 0
        CATransaction.commit()

        let pan = NSPanGestureRecognizer(target: self, action: #selector(handleDividerPan(_:)))
        dividerHandleView.addGestureRecognizer(pan)
    }
    
    deinit {
        stopRatioAnimation()
    }

    // MARK: - Public
    func showDetail(animated: Bool = true) {
        if splitRatio < 0.999 { return }
        setSplitRatio(showTargetRatio, animated: animated)
    }

    func hideDetail(animated: Bool = true) {
        setSplitRatio(1.0, animated: animated)
    }

    func setSplitRatio(_ ratio: CGFloat, animated: Bool) {
        let target: CGFloat
        if ratio >= 0.999 {
            target = 1.0
        } else {
            target = clampRatio(ratio, containerH: bounds.height)
        }

        if animated {
            // 显式动画：timer 每帧推进 splitRatio（不使用 isHidden 做“显示/过渡”）
            startRatioAnimation(to: target)
        } else {
            stopRatioAnimation()
            splitRatio = target
            layoutChildren()
            finishVisibilityAfterLayout()
        }
    }

    // MARK: - Layout
    override func layout() {
        super.layout()
        layoutChildren()
        finishVisibilityAfterLayout()
    }

    private func layoutChildren() {
        let w = bounds.width
        let h = bounds.height
        guard w > 1, h > 1 else { return }

        let ratio = (splitRatio >= 0.999) ? 1.0 : clampRatio(splitRatio, containerH: h)
        let dividerY = h * ratio
        let chromeVisible = ratio < 0.999

        let listFrame = CGRect(x: 0, y: 0, width: w, height: dividerY)
        let detailFrame = CGRect(x: 0, y: dividerY, width: w, height: max(0, h - dividerY))

        listView.frame = listFrame
        detailView.frame = detailFrame

        // divider line (1px)
        let scale = window?.backingScaleFactor ?? NSScreen.main?.backingScaleFactor ?? 2.0
        let lineH = 1 / max(scale, 1)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        dividerLineLayer.frame = CGRect(x: 0, y: dividerY - lineH / 2, width: w, height: lineH)
        dividerLineLayer.opacity = chromeVisible ? 1 : 0
        CATransaction.commit()

        // handle
        let handleH = max(8, dividerHandleHeight)
        let handleY = max(0, min(h - handleH, dividerY - handleH / 2))
        let handleFrame = CGRect(x: 0, y: handleY, width: w, height: handleH)
        dividerHandleView.frame = handleFrame

        // keep list calculations consistent with pane size (avoid redundant didSet)
        if (listView.customHeight ?? -1) != listFrame.height { listView.customHeight = listFrame.height }
        if (listView.customWidth ?? -1) != w { listView.customWidth = w }
        listView.needsDisplay = true
    }

    private func finishVisibilityAfterLayout() {
        let effective = (splitRatio >= 0.999) ? 1.0 : clampRatio(splitRatio, containerH: bounds.height)
        let isVisible = effective < 0.999
        let a: CGFloat = isVisible ? 1 : 0

        if detailView.alphaValue != a { detailView.alphaValue = a }
        if dividerHandleView.alphaValue != a { dividerHandleView.alphaValue = a }
        dividerHandleView.isHitTestEnabled = isVisible
    }

    private func clampRatio(_ ratio: CGFloat, containerH: CGFloat) -> CGFloat {
        guard containerH > 1 else { return max(0, min(1, ratio)) }
        let minR = minPaneHeight / containerH
        let maxR = 1 - (minPaneHeight / containerH)
        if minR >= maxR { return 1.0 }
        return max(minR, min(maxR, ratio))
    }

    // MARK: - Gesture
    @objc private func handleDividerPan(_ gr: NSPanGestureRecognizer) {
        let h = bounds.height
        guard h > 1 else { return }

        switch gr.state {
        case .began:
            stopRatioAnimation()
            panBeganRatio = splitRatio
        case .changed:
            let dy = gr.translation(in: self).y
            let next = panBeganRatio + (dy / h)
            splitRatio = clampRatio(next, containerH: h)
            layoutChildren()
            finishVisibilityAfterLayout()
        case .ended, .cancelled, .failed:
            break
        default:
            break
        }
    }
    
    // MARK: - Explicit animation helpers (macOS)
    private func startRatioAnimation(to target: CGFloat) {
        stopRatioAnimation()
        ratioAnimFrom = splitRatio
        ratioAnimTo = target
        ratioAnimStartTime = CACurrentMediaTime()
        
        let step: TimeInterval = 1.0 / 60.0
        ratioTimer = Timer.scheduledTimer(withTimeInterval: step, repeats: true) { [weak self] _ in
            self?.tickRatioAnimation()
        }
        RunLoop.main.add(ratioTimer!, forMode: .common)
    }
    
    private func stopRatioAnimation() {
        ratioTimer?.invalidate()
        ratioTimer = nil
    }
    
    private func easeInOut(_ t: CGFloat) -> CGFloat {
        return t * t * (3 - 2 * t)
    }
    
    private func tickRatioAnimation() {
        let elapsed = CACurrentMediaTime() - ratioAnimStartTime
        let raw = max(0, min(1, elapsed / ratioAnimDuration))
        let t = easeInOut(CGFloat(raw))
        splitRatio = ratioAnimFrom + (ratioAnimTo - ratioAnimFrom) * t
        layoutChildren()
        finishVisibilityAfterLayout()
        
        if raw >= 1 {
            stopRatioAnimation()
            splitRatio = ratioAnimTo
            layoutChildren()
            finishVisibilityAfterLayout()
        }
    }
}

#endif

