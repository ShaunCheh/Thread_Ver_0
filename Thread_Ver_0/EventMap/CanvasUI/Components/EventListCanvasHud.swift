//
//  EventListCanvasHud.swift
//  Thread_Ver_0
//
//  EventList HUD implemented with CanvasUI (方案A / immediate-mode)
//

import CoreGraphics
import Foundation

#if os(iOS)
import UIKit
#elseif os(macOS)
import AppKit
#endif

struct EventListCanvasHud: CanvasUIElement {
    // MARK: - Public Model

    struct Model {
        var barSize: CGSize = CGSize(width: 520, height: 40)
        var align: Align = .center
        var useRoundedCorners: Bool = false

        var zoomScale: CGFloat
        /// 缩放语义锁定：锁定时 pinch 仍会改变 zoomScale（画面缩放），但宿主会将“语义缩放”冻结为 100%
        var isZoomLocked: Bool
        var threads: [Thread]
        var selectedThreadUUID: String?
        /// Thread 高亮（不影响筛选，仅用于渲染置灰）。nil 表示不启用高亮
        var highlightThreadUUID: String?
        var selectedRecordType: Record.RecordType?

        var isLoading: Bool

        enum Align { case left, center, right }
    }

    enum Dropdown: Equatable { case none, thread, highlightThread, type }

    enum Hit: Equatable {
        case none
        case refresh
        case reset
        case zoomLockToggle
        case threadToggle
        case highlightThreadToggle
        case typeToggle
        case closeDropdownOutside
        case threadPageUp
        case threadPageDown
        case threadSelect(String?)            // nil = 全部
        case highlightThreadSelect(String?)   // nil = 全部（不启用高亮）
        case typeSelect(Record.RecordType?)   // nil = 全部
        case barBlank
    }

    enum Action: Equatable {
        case none
        case refresh
        case reset
        case toggleZoomLock
        case toggleThreadDropdown
        case toggleHighlightThreadDropdown
        case toggleTypeDropdown
        case closeDropdown
        case threadPageUp
        case threadPageDown
        case selectThread(String?)
        case selectHighlightThread(String?)
        case selectType(Record.RecordType?)
    }

    struct State: Equatable {
        var dropdown: Dropdown = .none
        var threadPageStart: Int = 0

        // horizontal scroll
        var contentScrollX: CGFloat = 0
        var isScrollingX: Bool = false
        var scrollBeginPoint: CGPoint = .zero
        var scrollBeginContentX: CGFloat = 0

        // pressed semantics
        var pressedBeginHit: Hit? = nil
        var pressedHit: Hit? = nil
    }

    struct Layout {
        var barRectScreen: CGRect = .zero
        var contentBaseRect: CGRect = .zero
        var contentOriginScreen: CGPoint = .zero
        var maxScrollX: CGFloat = 0

        // controls (local coords, used for draw after translate)
        var threadRectLocal: CGRect = .zero
        var highlightThreadRectLocal: CGRect = .zero
        var typeRectLocal: CGRect = .zero
        var refreshRectLocal: CGRect = .zero
        var resetRectLocal: CGRect = .zero
        var zoomLockRectLocal: CGRect = .zero
        var percentRectLocal: CGRect = .zero

        // controls (screen coords, used for hitTest + dropdown anchor)
        var threadRect: CGRect = .zero
        var highlightThreadRect: CGRect = .zero
        var typeRect: CGRect = .zero
        var refreshRect: CGRect = .zero
        var resetRect: CGRect = .zero
        var zoomLockRect: CGRect = .zero
        var percentRect: CGRect = .zero

        // dropdown overlay (screen coords)
        var dropdownRect: CGRect = .zero
        var dropdownRowRects: [CGRect] = []
        var dropdownRowHits: [Hit] = []
        var dropdownPageUpRect: CGRect = .zero
        var dropdownPageDownRect: CGRect = .zero
    }

    // MARK: - CanvasUIElement

    let id: CanvasUIID
    let model: Model
    let onAction: (Action) -> Void

    func layout(env: CanvasUIEnv, rt: CanvasUIRuntime) -> CGRect {
        let top = env.safeInsets.top + 8
        let barRect = CGRect(x: 0, y: top, width: env.bounds.width, height: model.barSize.height)
        rt.setFrame(id, barRect)
        return barRect
    }

    func draw(ctx: CanvasUIRenderContext, frame: CGRect, rt: CanvasUIRuntime) {
        var st = rt.getState(id, State.self) { State() }
        let layout = computeLayout(env: ctx.env, barFrame: frame, state: st)
        rt.setState(layoutId, layout) // cache for hit/handle

        let ap = ctx.env.appearance

        // bar background
        let barRadius: CGFloat = model.useRoundedCorners ? 12 : 0
        canvasDrawRoundedRect(
            context: ctx.cg,
            rect: frame,
            radius: barRadius,
            fill: CanvasUIColor.barFill(ap),
            stroke: CanvasUIColor.barStroke(ap),
            lineWidth: 1
        )

        // clip to bar for content
        ctx.cg.saveGState()
        ctx.cg.clip(to: frame)

        // translate content origin and scroll
        let scrollX = max(0, min(st.contentScrollX, layout.maxScrollX))
        ctx.cg.translateBy(x: layout.contentOriginScreen.x - scrollX, y: layout.contentOriginScreen.y)

        // draw controls (in local coords, since we translated to local origin)
        drawControls(ctx: ctx, layout: layout, state: st)

        ctx.cg.restoreGState()

        // dropdown overlay (not clipped by bar)
        if st.dropdown != .none {
            drawDropdownOverlay(ctx: ctx, layout: layout, state: st)
        }
    }

    func hitTest(_ p: CGPoint, frame: CGRect, env: CanvasUIEnv, rt: CanvasUIRuntime) -> CanvasUIID? {
        // 命中仅用于 “是否消耗事件”；具体 Hit 由 handle 内部计算
        let layout = rt.getState(layoutId, Layout.self) { Layout() }
        if layout.dropdownRect != .zero, layout.dropdownRect.contains(p) { return id }
        return frame.contains(p) ? id : nil
    }

    func handle(_ e: CanvasPointerEvent, frame: CGRect, env: CanvasUIEnv, rt: CanvasUIRuntime) -> Bool {
        var st = rt.getState(id, State.self) { State() }
        let layout = rt.getState(layoutId, Layout.self) { computeLayout(env: env, barFrame: frame, state: st) }

        func computeHit(_ p: CGPoint) -> Hit {
            // dropdown overlay first
            if st.dropdown != .none {
                if layout.dropdownRect != .zero {
                    if layout.dropdownRect.contains(p) {
                        for (i, r) in layout.dropdownRowRects.enumerated() {
                            if r.contains(p) { return layout.dropdownRowHits[safe: i] ?? .none }
                        }
                        if layout.dropdownPageUpRect.contains(p) { return .threadPageUp }
                        if layout.dropdownPageDownRect.contains(p) { return .threadPageDown }
                        return .none
                    } else {
                        // click outside dropdown while open
                        return .closeDropdownOutside
                    }
                }
            }

            // inside bar: controls hit
            if layout.barRectScreen.contains(p) {
                if layout.refreshRect.contains(p) { return model.isLoading ? .none : .refresh }
                if layout.resetRect.contains(p) { return .reset }
                if layout.zoomLockRect.contains(p) { return .zoomLockToggle }
                if layout.threadRect.contains(p) { return .threadToggle }
                if layout.highlightThreadRect.contains(p) { return .highlightThreadToggle }
                if layout.typeRect.contains(p) { return .typeToggle }
                return .barBlank
            }
            return .none
        }

        func toAction(_ hit: Hit) -> Action {
            switch hit {
            case .refresh: return model.isLoading ? .none : .refresh
            case .reset: return .reset
            case .zoomLockToggle: return .toggleZoomLock
            case .threadToggle: return .toggleThreadDropdown
            case .highlightThreadToggle: return .toggleHighlightThreadDropdown
            case .typeToggle: return .toggleTypeDropdown
            case .closeDropdownOutside: return .closeDropdown
            case .threadPageUp: return .threadPageUp
            case .threadPageDown: return .threadPageDown
            case .threadSelect(let u): return .selectThread(u)
            case .highlightThreadSelect(let u): return .selectHighlightThread(u)
            case .typeSelect(let t): return .selectType(t)
            case .none, .barBlank: return .none
            }
        }

        switch e.phase {
        case .began:
            let hit = computeHit(e.location)
            let inside = (hit != .none) || layout.barRectScreen.contains(e.location) || layout.dropdownRect.contains(e.location)
            if !inside { return false }

            rt.setDown(pointerId: e.id, id: id)
            st.isScrollingX = false
            st.scrollBeginPoint = e.location
            st.scrollBeginContentX = st.contentScrollX

            // beginHit 规则：命中控件(含 dropdown)优先；栏内空白=barBlank
            if hit != .none, hit != .closeDropdownOutside {
                st.pressedBeginHit = hit
                st.pressedHit = hit
            } else if hit == .barBlank {
                st.pressedBeginHit = .barBlank
                st.pressedHit = nil
            } else if hit == .closeDropdownOutside {
                // outside click closes dropdown on release (treat as begin hit)
                st.pressedBeginHit = .closeDropdownOutside
                st.pressedHit = nil
            } else {
                st.pressedBeginHit = nil
                st.pressedHit = nil
            }
            rt.setState(id, st)
            return true

        case .moved:
            guard rt.downId(pointerId: e.id) == id else { return false }
            let dx = e.location.x - st.scrollBeginPoint.x
            let dy = e.location.y - st.scrollBeginPoint.y

            if !st.isScrollingX,
               abs(dx) > 6,
               abs(dx) > abs(dy),
               layout.maxScrollX > 0
            {
                st.isScrollingX = true
                st.pressedHit = nil
            }

            if st.isScrollingX {
                let next = max(0, min(st.scrollBeginContentX - dx, layout.maxScrollX))
                st.contentScrollX = next
                rt.setState(id, st)
                return true
            } else {
                // pressed highlight: slide out cancels; slide back restores
                if let begin = st.pressedBeginHit, begin != .barBlank {
                    let cur = computeHit(e.location)
                    let nextPressed: Hit? = (cur == begin) ? begin : nil
                    st.pressedHit = nextPressed
                    rt.setState(id, st)
                }
                return true
            }

        case .ended:
            guard rt.downId(pointerId: e.id) == id else { return false }
            defer {
                rt.setDown(pointerId: e.id, id: nil)
            }

            if st.isScrollingX {
                st.isScrollingX = false
                st.pressedBeginHit = nil
                st.pressedHit = nil
                rt.setState(id, st)
                return true
            }

            let endHit = computeHit(e.location)
            if let begin = st.pressedBeginHit, endHit == begin {
                let action = toAction(begin)
                if action != .none {
                    // internal state transitions
                    switch action {
                    case .toggleThreadDropdown:
                        st.dropdown = (st.dropdown == .thread) ? .none : .thread
                    case .toggleHighlightThreadDropdown:
                        st.dropdown = (st.dropdown == .highlightThread) ? .none : .highlightThread
                    case .toggleTypeDropdown:
                        st.dropdown = (st.dropdown == .type) ? .none : .type
                    case .toggleZoomLock:
                        break
                    case .closeDropdown:
                        st.dropdown = .none
                    case .threadPageUp:
                        st.threadPageStart = max(0, st.threadPageStart - 10)
                    case .threadPageDown:
                        let total = 1 + model.threads.count
                        let maxStart = max(0, total - 1)
                        st.threadPageStart = min(maxStart, st.threadPageStart + 10)
                    case .selectThread, .selectHighlightThread, .selectType, .refresh, .reset:
                        // external will handle; close dropdown for selects/refresh/reset
                        if case .selectThread = action { st.dropdown = .none }
                        if case .selectHighlightThread = action { st.dropdown = .none }
                        if case .selectType = action { st.dropdown = .none }
                        if case .refresh = action { st.dropdown = .none }
                        if case .reset = action { st.dropdown = .none }
                    case .none:
                        break
                    }
                    onAction(action)
                }
            }

            st.pressedBeginHit = nil
            st.pressedHit = nil
            st.isScrollingX = false
            rt.setState(id, st)
            return true

        case .cancelled:
            guard rt.downId(pointerId: e.id) == id else { return false }
            rt.setDown(pointerId: e.id, id: nil)
            st.pressedBeginHit = nil
            st.pressedHit = nil
            st.isScrollingX = false
            rt.setState(id, st)
            return true

        case .scrollWheel:
            // 仅在 pointer 在 bar 内时响应（macOS）
            if layout.barRectScreen.contains(e.location), layout.maxScrollX > 0 {
                let dx = e.delta.x
                let next = max(0, min(st.contentScrollX - dx, layout.maxScrollX))
                st.contentScrollX = next
                rt.setState(id, st)
                return true
            }
            return false
        }
    }

    // MARK: - Private

    private var layoutId: CanvasUIID { CanvasUIID(raw: "\(id.raw).layout") }

    private func computeLayout(env: CanvasUIEnv, barFrame: CGRect, state: State) -> Layout {
        var l = Layout()
        l.barRectScreen = barFrame

        // content base (520xH), centered in bar; allow horizontal scroll when bar narrower than base
        let contentBaseW = max(1, model.barSize.width)
        let contentBaseH = max(1, model.barSize.height)
        l.contentBaseRect = CGRect(x: 0, y: 0, width: contentBaseW, height: contentBaseH)

        let barW = barFrame.width
        let contentW = contentBaseW
        let maxScrollX = max(0, contentW - barW)
        l.maxScrollX = maxScrollX

        let originX: CGFloat = {
            switch model.align {
            case .left: return barFrame.minX
            case .center: return barFrame.minX + max(0, (barW - contentW) / 2)
            case .right: return barFrame.minX + max(0, barW - contentW)
            }
        }()
        let originY: CGFloat = barFrame.minY
        l.contentOriginScreen = CGPoint(x: originX, y: originY)

        // control inset: match current bar padding rule (outer taller than controls)
        let controlInsetY: CGFloat = 4
        let controlY = controlInsetY
        let controlH = max(0, contentBaseH - controlInsetY * 2)

        // fonts & attrs
        #if os(iOS)
        let btnFont = CanvasUIFont.semibold(12)
        let percentFont = CanvasUIFont.regularMonoDigit(12)
        #elseif os(macOS)
        let btnFont = CanvasUIFont.semibold(12)
        let percentFont = CanvasUIFont.regularMonoDigit(12)
        #endif

        let btnAttrs: [NSAttributedString.Key: Any] = [
            .font: btnFont,
            .foregroundColor: CanvasUIColor.label
        ]

        let resetTitle = "复位" as NSString
        let refreshTitle = (model.isLoading ? "加载中…" : "刷新") as NSString
        let resetSize = resetTitle.size(withAttributes: btnAttrs)
        let refreshSize = refreshTitle.size(withAttributes: btnAttrs)
        let btnPaddingX: CGFloat = 10
        let resetW = resetSize.width + btnPaddingX * 2
        let refreshW = refreshSize.width + btnPaddingX * 2

        let resetRect = CGRect(x: contentBaseW - resetW, y: controlY, width: resetW, height: controlH)
        let refreshRect = CGRect(x: resetRect.minX - 8 - refreshW, y: controlY, width: refreshW, height: controlH)

        let zoomLockTitle = (model.isZoomLocked ? "🔒" : "🔓") as NSString
        let zoomLockSize = zoomLockTitle.size(withAttributes: btnAttrs)
        let zoomLockPaddingX: CGFloat = 10
        let zoomLockW = zoomLockSize.width + zoomLockPaddingX * 2
        let zoomLockRect = CGRect(x: refreshRect.minX - 8 - zoomLockW, y: controlY, width: zoomLockW, height: controlH)

        let percentText = "\(Int((max(model.zoomScale, 0.0001) * 100).rounded()))%" as NSString
        let percentAttrs: [NSAttributedString.Key: Any] = [
            .font: percentFont,
            .foregroundColor: CanvasUIColor.secondaryLabel
        ]
        let percentSize = percentText.size(withAttributes: percentAttrs)
        let percentRect = CGRect(
            x: zoomLockRect.minX - 8 - percentSize.width,
            y: contentBaseH / 2 - percentSize.height / 2,
            width: percentSize.width,
            height: percentSize.height
        )

        // left controls widths
        let innerLeft: CGFloat = 8
        let rightGroupLeft = percentRect.minX
        let leftMaxW = max(0, rightGroupLeft - 12 - innerLeft)
        let gapX: CGFloat = 10

        // 右侧 group 不变；左侧增加一个“高亮”控件（Thread / Highlight / Type）
        let minTypeW: CGFloat = 90
        let maxTypeW: CGFloat = 140
        let typeW = min(maxTypeW, max(minTypeW, leftMaxW * 0.18))
        let remaining = max(0, leftMaxW - typeW - gapX * 2)
        let threadW = min(240, max(140, remaining * 0.52))
        let highlightW = max(0, remaining - threadW)

        let threadRect = CGRect(x: innerLeft, y: controlY, width: threadW, height: controlH)
        let highlightRect = CGRect(x: threadRect.maxX + gapX, y: controlY, width: highlightW, height: controlH)
        let typeRect = CGRect(x: highlightRect.maxX + gapX, y: controlY, width: typeW, height: controlH)

        // map to screen coords (content origin - scrollX)
        let scrollX = max(0, min(state.contentScrollX, maxScrollX))
        func map(_ r: CGRect) -> CGRect {
            CGRect(
                x: l.contentOriginScreen.x + r.minX - scrollX,
                y: l.contentOriginScreen.y + r.minY,
                width: r.width,
                height: r.height
            )
        }

        // local rects (draw)
        l.resetRectLocal = resetRect
        l.refreshRectLocal = refreshRect
        l.zoomLockRectLocal = zoomLockRect
        l.percentRectLocal = percentRect
        l.threadRectLocal = threadRect
        l.highlightThreadRectLocal = highlightRect
        l.typeRectLocal = typeRect

        // screen rects (hit/overlay)
        l.resetRect = map(resetRect)
        l.refreshRect = map(refreshRect)
        l.zoomLockRect = map(zoomLockRect)
        l.percentRect = map(percentRect)
        l.threadRect = map(threadRect)
        l.highlightThreadRect = map(highlightRect)
        l.typeRect = map(typeRect)

        // dropdown overlay (screen coords)
        if state.dropdown != .none {
            let rowH: CGFloat = 28
            let pageSize = 10
            let dropdownW = max(threadRect.width, 240)
            let anchor: CGRect = {
                switch state.dropdown {
                case .thread:
                    return l.threadRect
                case .highlightThread:
                    return l.highlightThreadRect
                case .type:
                    return l.typeRect
                case .none:
                    return .zero
                }
            }()

            // entries
            let rows: [(title: String, hit: Hit)] = {
                switch state.dropdown {
                case .thread:
                    let entries: [(String, String?)] = [("全部", nil)] + model.threads.map { ($0.title, $0.uuid) }
                    let start = max(0, min(state.threadPageStart, max(0, entries.count - 1)))
                    let slice = entries.dropFirst(start).prefix(pageSize)
                    return slice.map { (title: $0.0, hit: .threadSelect($0.1)) }
                case .highlightThread:
                    let entries: [(String, String?)] = [("全部", nil)] + model.threads.map { ($0.title, $0.uuid) }
                    let start = max(0, min(state.threadPageStart, max(0, entries.count - 1)))
                    let slice = entries.dropFirst(start).prefix(pageSize)
                    return slice.map { (title: $0.0, hit: .highlightThreadSelect($0.1)) }
                case .type:
                    let entries: [(String, Record.RecordType?)] = [("全部", nil), ("cue", .cue), ("move", .move)]
                    return entries.map { (title: $0.0, hit: .typeSelect($0.1)) }
                case .none:
                    return []
                }
            }()

            let hasPaging = (state.dropdown == .thread || state.dropdown == .highlightThread)
            let listH = CGFloat(rows.count) * rowH + (hasPaging ? rowH : 0) // page controls occupy one row
            let dropdownRect = CGRect(x: anchor.minX, y: anchor.maxY + 6, width: dropdownW, height: listH)
            l.dropdownRect = dropdownRect
            l.dropdownRowRects = []
            l.dropdownRowHits = []

            var yCursor = dropdownRect.minY
            if hasPaging {
                l.dropdownPageUpRect = CGRect(x: dropdownRect.minX, y: yCursor, width: dropdownRect.width / 2, height: rowH)
                l.dropdownPageDownRect = CGRect(x: dropdownRect.midX, y: yCursor, width: dropdownRect.width / 2, height: rowH)
                yCursor += rowH
            } else {
                l.dropdownPageUpRect = .zero
                l.dropdownPageDownRect = .zero
            }

            for r in rows {
                let rr = CGRect(x: dropdownRect.minX, y: yCursor, width: dropdownRect.width, height: rowH)
                l.dropdownRowRects.append(rr)
                l.dropdownRowHits.append(r.hit)
                yCursor += rowH
            }
        }

        return l
    }

    private func drawControls(ctx: CanvasUIRenderContext, layout: Layout, state: State) {
        let ap = ctx.env.appearance
        #if os(iOS)
        let btnFont = CanvasUIFont.semibold(12)
        let percentFont = CanvasUIFont.regularMonoDigit(12)
        #elseif os(macOS)
        let btnFont = CanvasUIFont.semibold(12)
        let percentFont = CanvasUIFont.regularMonoDigit(12)
        #endif

        let ctlRadius: CGFloat = model.useRoundedCorners ? 8 : 0

        func drawButton(_ rect: CGRect, pressed: Bool, title: String, enabled: Bool = true) {
            let fill = pressed ? CanvasUIColor.ctlFillActive(ap) : CanvasUIColor.ctlFillIdle(ap)
            let stroke = CanvasUIColor.ctlStroke(ap)
            canvasDrawRoundedRect(context: ctx.cg, rect: rect, radius: ctlRadius, fill: fill, stroke: stroke, lineWidth: 1)

            #if os(iOS)
            let tColor = enabled ? CanvasUIColor.label : UIColor.secondaryLabel
            let attrs: [NSAttributedString.Key: Any] = [.font: btnFont, .foregroundColor: tColor]
            #elseif os(macOS)
            let tColor = enabled ? CanvasUIColor.label : NSColor.secondaryLabelColor
            let attrs: [NSAttributedString.Key: Any] = [.font: btnFont, .foregroundColor: tColor]
            #endif
            let ns = title as NSString
            let size = ns.size(withAttributes: attrs)
            let textRect = CGRect(x: rect.midX - size.width / 2, y: rect.midY - size.height / 2, width: size.width, height: size.height)
            ns.draw(in: textRect, withAttributes: attrs)
        }

        func threadTitle() -> String {
            guard let uuid = model.selectedThreadUUID else { return "Thread: 全部" }
            if let t = model.threads.first(where: { $0.uuid == uuid }) { return "Thread: \(t.title)" }
            return "Thread: \(String(uuid.prefix(6)))…"
        }

        func highlightThreadTitle() -> String {
            guard let uuid = model.highlightThreadUUID else { return "高亮: 全部" }
            if let t = model.threads.first(where: { $0.uuid == uuid }) { return "高亮: \(t.title)" }
            return "高亮: \(String(uuid.prefix(6)))…"
        }

        func typeTitle() -> String {
            guard let t = model.selectedRecordType else { return "Type: 全部" }
            return "Type: \(t.rawValue)"
        }

        drawButton(layout.refreshRectLocal, pressed: state.pressedHit == .refresh, title: model.isLoading ? "加载中…" : "刷新", enabled: !model.isLoading)
        drawButton(layout.resetRectLocal, pressed: state.pressedHit == .reset, title: "复位")
        drawButton(layout.zoomLockRectLocal, pressed: state.pressedHit == .zoomLockToggle, title: model.isZoomLocked ? "🔒" : "🔓")
        drawButton(layout.threadRectLocal, pressed: state.pressedHit == .threadToggle || state.dropdown == .thread, title: threadTitle())
        drawButton(layout.highlightThreadRectLocal, pressed: state.pressedHit == .highlightThreadToggle || state.dropdown == .highlightThread, title: highlightThreadTitle())
        drawButton(layout.typeRectLocal, pressed: state.pressedHit == .typeToggle || state.dropdown == .type, title: typeTitle())

        let percentText = "\(Int((max(model.zoomScale, 0.0001) * 100).rounded()))%" as NSString
        let attrs: [NSAttributedString.Key: Any] = [
            .font: percentFont,
            .foregroundColor: CanvasUIColor.secondaryLabel
        ]
        percentText.draw(in: layout.percentRectLocal, withAttributes: attrs)
    }

    private func drawDropdownOverlay(ctx: CanvasUIRenderContext, layout: Layout, state: State) {
        guard layout.dropdownRect != .zero else { return }
        let ap = ctx.env.appearance

        let radius: CGFloat = model.useRoundedCorners ? 10 : 0
        canvasDrawRoundedRect(
            context: ctx.cg,
            rect: layout.dropdownRect,
            radius: radius,
            fill: CanvasUIColor.barFill(ap),
            stroke: CanvasUIColor.barStroke(ap),
            lineWidth: 1
        )

        #if os(iOS)
        let rowFont = UIFont.systemFont(ofSize: 12, weight: .regular)
        let rowTextColor = UIColor.label
        #elseif os(macOS)
        let rowFont = NSFont.systemFont(ofSize: 12, weight: .regular)
        let rowTextColor = NSColor.labelColor
        #endif
        let rowAttrs: [NSAttributedString.Key: Any] = [
            .font: rowFont,
            .foregroundColor: rowTextColor
        ]

        // page controls for thread dropdown
        if state.dropdown == .thread || state.dropdown == .highlightThread {
            let up = "上一页" as NSString
            let dn = "下一页" as NSString
            up.draw(in: layout.dropdownPageUpRect.insetBy(dx: 10, dy: 6), withAttributes: rowAttrs)
            dn.draw(in: layout.dropdownPageDownRect.insetBy(dx: 10, dy: 6), withAttributes: rowAttrs)
        }

        for (i, r) in layout.dropdownRowRects.enumerated() {
            let hit = layout.dropdownRowHits[safe: i] ?? .none
            let isPressed = (state.pressedHit == hit)
            if isPressed {
                ctx.cg.setFillColor(CanvasUIColor.ctlFillActive(ap))
                ctx.cg.fill(r)
            }
            let title: NSString = {
                switch hit {
                case .threadSelect(let uuid):
                    if uuid == nil { return "全部" }
                    if let t = model.threads.first(where: { $0.uuid == uuid }) { return t.title as NSString }
                    return "Thread" as NSString
                case .highlightThreadSelect(let uuid):
                    if uuid == nil { return "全部" }
                    if let t = model.threads.first(where: { $0.uuid == uuid }) { return t.title as NSString }
                    return "Thread" as NSString
                case .typeSelect(let t):
                    if t == nil { return "全部" }
                    return (t!.rawValue) as NSString
                default:
                    return "" as NSString
                }
            }()
            title.draw(in: r.insetBy(dx: 10, dy: 6), withAttributes: rowAttrs)
        }
    }
}

private extension Array {
    subscript(safe idx: Int) -> Element? {
        guard idx >= 0, idx < count else { return nil }
        return self[idx]
    }
}

