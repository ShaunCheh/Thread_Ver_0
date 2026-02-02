//
//  EventListHudBar.swift
//  Thread_Ver_0
//
//  顶部栏目（HUD）自绘组件：Thread/Type 下拉 + 缩放% + 复位
//

import Foundation
import CoreGraphics

#if os(iOS)
import UIKit
#elseif os(macOS)
import AppKit
#endif

/// EventListHudBar - 顶部栏目（屏幕坐标）自绘与命中封装（方案A）
/// - 仅负责：布局计算、绘制、命中→Action
/// - 不直接修改外部状态（由宿主视图执行 Action 并回写）
struct EventListHudBar {
    struct SafeInsets {
        var top: CGFloat
        var left: CGFloat
        var right: CGFloat
        
        static let zero = SafeInsets(top: 0, left: 0, right: 0)
    }
    
    enum Dropdown: Equatable {
        case none
        case thread
        case type
    }
    
    enum Action: Equatable {
        case none
        case refresh
        case reset
        case toggleThreadDropdown
        case toggleTypeDropdown
        case closeDropdown
        case threadPageUp
        case threadPageDown
        case selectThread(String?)                 // nil = 全部
        case selectType(Record.RecordType?)        // nil = 全部
    }
    
    /// HUD 的“命中目标”，用于按下态与抬手触发语义（按下不立即执行 Action）
    enum Hit: Equatable {
        case none
        case refresh
        case reset
        case threadToggle
        case typeToggle
        
        // Dropdown related
        case closeDropdownOutside
        case threadPageUp
        case threadPageDown
        case threadSelect(String?)                 // nil = 全部
        case typeSelect(Record.RecordType?)        // nil = 全部
    }
    
    struct State: Equatable {
        var dropdown: Dropdown = .none
        /// thread 下拉分页起点（包含“全部”项）
        var threadPageStart: Int = 0
        
        var isDropdownOpen: Bool { dropdown != .none }
    }
    
    struct Layout: Equatable {
        var barRect: CGRect = .zero
        var threadRect: CGRect = .zero
        var typeRect: CGRect = .zero
        var percentRect: CGRect = .zero
        var refreshRect: CGRect = .zero
        var resetRect: CGRect = .zero
        var dropdownRect: CGRect = .zero
        var maxScrollX: CGFloat = 0
    }
    
    struct Input {
        var bounds: CGRect
        var safeInsets: SafeInsets
        /// 顶部冻结区（屏幕坐标）的底边，用于方案A避让（iOS 有；macOS 可传 0）
        var topFrozenBottomY: CGFloat
        
        enum Align {
            case left
            case center
            case right
        }
        enum OverflowPolicy {
            case clamp
            case scaleDown
            case ellipsis
        }
        
        /// 显式栏目尺寸（pt，屏幕坐标语义）
        var barSize: CGSize
        /// 显式栏目对齐（在可用区域内）
        var align: Align
        /// 屏幕太窄时的处理策略
        var overflow: OverflowPolicy
        
        /// 是否允许 scaleDown（保留 overflow/.scaleDown 代码；当 false 时强制 contentScale=1，超出改为横向滚动）
        var enableScaleDown: Bool
        
        /// 内容横向滚动偏移（屏幕坐标 px，向右滑动内容时 contentScrollX 减小）
        var contentScrollX: CGFloat
        
        /// 是否启用圆角（外框/控件/下拉列表）
        var useRoundedCorners: Bool
        
        /// 刷新状态：用于“刷新”按钮禁用态
        var isLoading: Bool
        
        /// 当前 pressed 的命中目标（用于绘制按下态）
        var pressedHit: Hit?
        
        var zoomScale: CGFloat
        var threads: [Thread]
        var selectedThreadUUID: String?
        var selectedRecordType: Record.RecordType?
    }
    
    var state: State = .init()
    private(set) var layout: Layout = .init()
    
    // 诊断：避免刷屏，仅当关键指标变化时输出一次
    private var lastScrollMetricsLog: (barW: Int, contentW: Int, maxScrollX: Int, scaleDown: Bool)? = nil
    
    var isDropdownOpen: Bool { state.isDropdownOpen }
    
    // MARK: - Hit / Action Mapping
    func action(for hit: Hit, input: Input) -> Action {
        switch hit {
        case .none:
            return .none
        case .refresh:
            return input.isLoading ? .none : .refresh
        case .reset:
            return .reset
        case .threadToggle:
            return .toggleThreadDropdown
        case .typeToggle:
            return .toggleTypeDropdown
        case .closeDropdownOutside:
            return .closeDropdown
        case .threadPageUp:
            return .threadPageUp
        case .threadPageDown:
            return .threadPageDown
        case .threadSelect(let uuid):
            return .selectThread(uuid)
        case .typeSelect(let t):
            return .selectType(t)
        }
    }
    
    // MARK: - Draw
    mutating func draw(context: CGContext, input: Input) {
        // 顶部栏目固定在上方：不再依赖 pinned 冻结区避让（避免循环依赖）
        let topAvoidY = input.safeInsets.top + 8
        let screenLeft = input.safeInsets.left
        let screenRight = input.bounds.width - input.safeInsets.right
        let availableW = max(0, screenRight - screenLeft)
        
        let s = max(input.zoomScale, 0.0001)
        let scalePercent = Int((s * 100).rounded())
        
        // 内容布局基准（用于内部控件布局与字体尺寸）
        let contentBaseW = max(1, input.barSize.width)
        let contentBaseH = max(1, input.barSize.height)
        
        // 顶部栏目外框：使用“可用宽度”全宽铺满（只保留左右 12pt 边距）
        let barX = screenLeft
        let barY = topAvoidY
        let barW = availableW
        let barH = contentBaseH
        let barRectScreen = CGRect(x: barX, y: barY, width: barW, height: barH)
        
        // 窄屏策略：只对“内容” scaleDown；外框始终全宽
        let contentScaleRaw: CGFloat = {
            switch input.overflow {
            case .scaleDown:
                return min(1, barW / contentBaseW)
            case .clamp:
                return 1
            case .ellipsis:
                return 1
            }
        }()
        let contentScale: CGFloat = input.enableScaleDown ? contentScaleRaw : 1
        let contentWScreen = contentBaseW * contentScale
        let contentHScreen = contentBaseH * contentScale
        
        // 横向滚动：当内容比外框更宽时，允许滚动（类似 overflow-x: auto）
        let maxScrollX = max(0, contentWScreen - barW)
        let scrollX = max(0, min(input.contentScrollX, maxScrollX))
        
        // 诊断：证明“只能滚一小段”的根因（通常是 maxScrollX 很小）
        do {
            let barWi = Int(barW.rounded())
            let contentWi = Int(contentWScreen.rounded())
            let maxSi = Int(maxScrollX.rounded())
            let key = (barW: barWi, contentW: contentWi, maxScrollX: maxSi, scaleDown: input.enableScaleDown)
            if lastScrollMetricsLog == nil || lastScrollMetricsLog! != key {
                lastScrollMetricsLog = key
                Debugger.log(
                    "🧭 HudBarScrollMetrics | barW=\(barWi) contentW=\(contentWi) maxScrollX=\(maxSi) | enableScaleDown=\(input.enableScaleDown) overflow=\(input.overflow) scrollX(in)=\(Int(input.contentScrollX.rounded()))"
                )
            }
        }
        
        let contentOriginX: CGFloat = {
            switch input.align {
            case .left:
                return 0
            case .center:
                return max(0, (barW - contentWScreen) / 2)
            case .right:
                return max(0, barW - contentWScreen)
            }
        }()
        let contentOriginY: CGFloat = max(0, (barH - contentHScreen) / 2)
        
        // ---------- Bar background (fill + border) ----------
        // 外框全宽：绘制在屏幕坐标（不随 contentScale 缩放）
        #if os(iOS)
        let barFill = UIColor.systemBackground.withAlphaComponent(0.92).cgColor
        let barStroke = UIColor.systemGray3.withAlphaComponent(0.9).cgColor
        #elseif os(macOS)
        let barFill = NSColor.windowBackgroundColor.withAlphaComponent(0.92).cgColor
        let barStroke = NSColor.separatorColor.withAlphaComponent(0.9).cgColor
        #endif
        let barRadius: CGFloat = input.useRoundedCorners ? 12 : 0
        drawRoundedRect(context: context, rect: barRectScreen, radius: barRadius, fill: barFill, stroke: barStroke, lineWidth: 1)

        let barRectBase = CGRect(x: 0, y: 0, width: contentBaseW, height: contentBaseH)
        
        // 栏目外框需比控件更高：上下边界与控件之间留出间距
        // 控件在 barRectBase 内垂直居中，且控件高度 < barRectBase.height
        let controlInsetY: CGFloat = 4
        let controlY = barRectBase.minY + controlInsetY
        let controlH = max(0, barRectBase.height - controlInsetY * 2)
        
        // ---------- Geometry (compute first; draw later) ----------
        #if os(iOS)
        let btnFont = UIFont.systemFont(ofSize: 12, weight: .semibold)
        let btnTextColor = UIColor.label
        let btnFillColorActive = UIColor.systemGray5
        let btnStrokeColor = UIColor.systemGray3
        #elseif os(macOS)
        let btnFont = NSFont.systemFont(ofSize: 12, weight: .semibold)
        let btnTextColor = NSColor.labelColor
        let btnFillColorActive = NSColor.controlBackgroundColor
        let btnStrokeColor = NSColor.separatorColor
        #endif
        
        let resetTitle = "复位" as NSString
        let refreshTitle = (input.isLoading ? "加载中…" : "刷新") as NSString
        let btnAttrs: [NSAttributedString.Key: Any] = [
            .font: btnFont,
            .foregroundColor: btnTextColor
        ]
        let resetTextSize = resetTitle.size(withAttributes: btnAttrs)
        let refreshTextSize = refreshTitle.size(withAttributes: btnAttrs)
        let btnPaddingX: CGFloat = 10
        let resetW = resetTextSize.width + btnPaddingX * 2
        let refreshW = refreshTextSize.width + btnPaddingX * 2
        let resetRectBase = CGRect(x: barRectBase.maxX - resetW, y: controlY, width: resetW, height: controlH)
        let refreshRectBase = CGRect(x: resetRectBase.minX - 8 - refreshW, y: controlY, width: refreshW, height: controlH)

        // ---------- Percent Text (left of reset) geometry ----------
        #if os(iOS)
        let percentFont = UIFont.monospacedDigitSystemFont(ofSize: 12, weight: .regular)
        let percentColor = UIColor.secondaryLabel
        #elseif os(macOS)
        let percentFont = NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .regular)
        let percentColor = NSColor.secondaryLabelColor
        #endif
        
        let percentText = "\(scalePercent)%" as NSString
        let percentAttrs: [NSAttributedString.Key: Any] = [
            .font: percentFont,
            .foregroundColor: percentColor
        ]
        let percentSize = percentText.size(withAttributes: percentAttrs)
        let percentRectBase = CGRect(
            x: refreshRectBase.minX - 8 - percentSize.width,
            y: barRectBase.midY - percentSize.height / 2,
            width: percentSize.width,
            height: percentSize.height
        )

        // ---------- Thread / Type Controls (left) geometry ----------
        #if os(iOS)
        let ctlFont = UIFont.systemFont(ofSize: 12, weight: .semibold)
        let ctlTextColor = UIColor.label
        let ctlFillActive = UIColor.systemGray4
        let ctlFillIdle = UIColor.systemGray6
        let ctlStroke = UIColor.systemGray3
        #elseif os(macOS)
        let ctlFont = NSFont.systemFont(ofSize: 12, weight: .semibold)
        let ctlTextColor = NSColor.labelColor
        let ctlFillActive = NSColor.controlColor
        let ctlFillIdle = NSColor.windowBackgroundColor
        let ctlStroke = NSColor.separatorColor
        #endif
        
        func threadTitle() -> String {
            guard let uuid = input.selectedThreadUUID else { return "Thread: 全部" }
            if let t = input.threads.first(where: { $0.uuid == uuid }) { return "Thread: \(t.title)" }
            return "Thread: \(String(uuid.prefix(6)))…"
        }
        func typeTitle() -> String {
            guard let t = input.selectedRecordType else { return "Type: 全部" }
            return "Type: \(t.rawValue)"
        }
        
        let innerLeft: CGFloat = 8
        let rightGroupLeft = percentRectBase.minX
        let leftMaxW = max(0, rightGroupLeft - 12 - innerLeft)
        let threadW = min(220, max(140, leftMaxW * 0.62))
        let typeW = min(140, max(90, leftMaxW - threadW - 10))
        
        let threadRectBase = CGRect(x: innerLeft, y: controlY, width: threadW, height: controlH)
        let typeRectBase = CGRect(x: threadRectBase.maxX + 10, y: controlY, width: typeW, height: controlH)

        // ---------- Draw controls (clipped to bar rect) ----------
        context.saveGState()
        context.clip(to: barRectScreen)
        
        // 进入内容局部坐标绘制（base=barSize），内容可 scaleDown；当 enableScaleDown=false 时 contentScale=1，改为横向滚动
        context.translateBy(x: barX + contentOriginX - scrollX, y: barY + contentOriginY)
        context.scaleBy(x: contentScale, y: contentScale)
        
        let ctlRadius: CGFloat = input.useRoundedCorners ? 8 : 0
        
        let isRefreshPressed = (input.pressedHit == .refresh)
        let isResetPressed = (input.pressedHit == .reset)
        let isThreadPressed = (input.pressedHit == .threadToggle)
        let isTypePressed = (input.pressedHit == .typeToggle)
        
        // Refresh button (disabled when loading)
        let refreshFill: CGColor = {
            #if os(iOS)
            if input.isLoading { return UIColor.systemGray6.cgColor }
            return (isRefreshPressed ? UIColor.systemGray4 : UIColor.systemGray5).cgColor
            #elseif os(macOS)
            if input.isLoading { return NSColor.controlBackgroundColor.withAlphaComponent(0.6).cgColor }
            return (isRefreshPressed ? NSColor.controlColor : NSColor.controlBackgroundColor).cgColor
            #endif
        }()
        let refreshStroke: CGColor = btnStrokeColor.cgColor
        let refreshTextColor: CGColor = {
            #if os(iOS)
            return (input.isLoading ? UIColor.secondaryLabel : UIColor.label).cgColor
            #elseif os(macOS)
            return (input.isLoading ? NSColor.secondaryLabelColor : NSColor.labelColor).cgColor
            #endif
        }()
        drawRoundedRect(context: context, rect: refreshRectBase, radius: ctlRadius, fill: refreshFill, stroke: refreshStroke, lineWidth: 1)
        let refreshTextRect = CGRect(
            x: refreshRectBase.midX - refreshTextSize.width / 2,
            y: refreshRectBase.midY - refreshTextSize.height / 2,
            width: refreshTextSize.width,
            height: refreshTextSize.height
        )
        #if os(iOS)
        let refreshTextUIColor = UIColor(cgColor: refreshTextColor)
        #elseif os(macOS)
        let refreshTextNSColor = NSColor(cgColor: refreshTextColor) ?? btnTextColor
        #endif
        refreshTitle.draw(in: refreshTextRect, withAttributes: [
            .font: btnFont,
            .foregroundColor: {
                #if os(iOS)
                return refreshTextUIColor
                #elseif os(macOS)
                return refreshTextNSColor
                #endif
            }()
        ])

        // Reset button
        drawRoundedRect(
            context: context,
            rect: resetRectBase,
            radius: ctlRadius,
            fill: (isResetPressed ? btnStrokeColor.cgColor : btnFillColorActive.cgColor),
            stroke: btnStrokeColor.cgColor,
            lineWidth: 1
        )
        let resetTextRect = CGRect(
            x: resetRectBase.midX - resetTextSize.width / 2,
            y: resetRectBase.midY - resetTextSize.height / 2,
            width: resetTextSize.width,
            height: resetTextSize.height
        )
        resetTitle.draw(in: resetTextRect, withAttributes: btnAttrs)

        percentText.draw(in: percentRectBase, withAttributes: percentAttrs)
        
        drawRoundedRect(
            context: context,
            rect: threadRectBase,
            radius: ctlRadius,
            fill: (isThreadPressed ? ctlFillActive : (state.dropdown == .thread ? ctlFillActive : ctlFillIdle)).cgColor,
            stroke: ctlStroke.cgColor,
            lineWidth: 1
        )
        drawTextInControl(
            context: context,
            text: threadTitle(),
            rect: threadRectBase,
            font: ctlFont,
            color: ctlTextColor,
            paddingX: 10
        )
        
        drawRoundedRect(
            context: context,
            rect: typeRectBase,
            radius: ctlRadius,
            fill: (isTypePressed ? ctlFillActive : (state.dropdown == .type ? ctlFillActive : ctlFillIdle)).cgColor,
            stroke: ctlStroke.cgColor,
            lineWidth: 1
        )
        drawTextInControl(
            context: context,
            text: typeTitle(),
            rect: typeRectBase,
            font: ctlFont,
            color: ctlTextColor,
            paddingX: 10
        )

        // 退出内容局部绘制（controls）
        context.restoreGState()
        
        // ---------- Dropdown (not clipped by bar rect; still follows content scrollX) ----------
        var dropdownRect: CGRect = .zero
        if state.dropdown != .none {
            let rowH: CGFloat = 28
            let pageSize = 10
            
            func drawDropdown(anchor: CGRect, rows: [(title: String, isNav: Bool)], width: CGFloat) {
                let listH = CGFloat(rows.count) * rowH
                let rect = CGRect(x: anchor.minX, y: anchor.maxY + 6, width: width, height: listH)
                dropdownRect = rect
                
                #if os(iOS)
                let bg = UIColor.systemBackground.withAlphaComponent(0.98).cgColor
                let sep = UIColor.systemGray3.cgColor
                let rowSep = UIColor.systemGray5.cgColor
                #elseif os(macOS)
                let bg = NSColor.windowBackgroundColor.withAlphaComponent(0.98).cgColor
                let sep = NSColor.separatorColor.cgColor
                let rowSep = NSColor.separatorColor.withAlphaComponent(0.5).cgColor
                #endif
                
                let ddRadius: CGFloat = input.useRoundedCorners ? 10 : 0
                drawRoundedRect(context: context, rect: rect, radius: ddRadius, fill: bg, stroke: sep, lineWidth: 1)
                
                for (i, row) in rows.enumerated() {
                    let r = CGRect(x: rect.minX, y: rect.minY + CGFloat(i) * rowH, width: rect.width, height: rowH)
                    
                    // pressed highlight for row
                    let isPressedRow: Bool = {
                        switch state.dropdown {
                        case .thread:
                            let entries: [(String, String?)] = [("全部", nil)] + input.threads.map { ($0.title, $0.uuid) }
                            let pageSize = 10
                            var rowKinds: [Hit] = []
                            if state.threadPageStart > 0 { rowKinds.append(.threadPageUp) }
                            rowKinds.append(contentsOf: entries.dropFirst(state.threadPageStart).prefix(pageSize).map { .threadSelect($0.1) })
                            if state.threadPageStart + pageSize < entries.count { rowKinds.append(.threadPageDown) }
                            guard i >= 0, i < rowKinds.count else { return false }
                            return input.pressedHit == rowKinds[i]
                        case .type:
                            let entries: [(String, Record.RecordType?)] = [("全部", nil), ("cue", .cue), ("move", .move)]
                            guard i >= 0, i < entries.count else { return false }
                            return input.pressedHit == .typeSelect(entries[i].1)
                        case .none:
                            return false
                        }
                    }()
                    if isPressedRow {
                        #if os(iOS)
                        context.setFillColor(UIColor.systemGray5.cgColor)
                        #elseif os(macOS)
                        context.setFillColor(NSColor.controlColor.withAlphaComponent(0.6).cgColor)
                        #endif
                        context.fill(r)
                    }
                    
                    if i > 0 {
                        context.setStrokeColor(rowSep)
                        context.setLineWidth(1)
                        context.beginPath()
                        context.move(to: CGPoint(x: r.minX + 10, y: r.minY))
                        context.addLine(to: CGPoint(x: r.maxX - 10, y: r.minY))
                        context.strokePath()
                    }
                    
                    #if os(iOS)
                    let rowFont = UIFont.systemFont(ofSize: 13, weight: row.isNav ? .semibold : .regular)
                    let rowColor = row.isNav ? UIColor.secondaryLabel : UIColor.label
                    #elseif os(macOS)
                    let rowFont = NSFont.systemFont(ofSize: 13, weight: row.isNav ? .semibold : .regular)
                    let rowColor = row.isNav ? NSColor.secondaryLabelColor : NSColor.labelColor
                    #endif
                    
                    drawTextRow(context: context, text: row.title, rect: r, font: rowFont, color: rowColor)
                }
            }
            
            // dropdown 使用与 controls 相同的内容坐标（跟随 scrollX），但不做 barRectScreen 裁剪，避免下拉被截断
            context.saveGState()
            context.translateBy(x: barX + contentOriginX - scrollX, y: barY + contentOriginY)
            context.scaleBy(x: contentScale, y: contentScale)
            
            switch state.dropdown {
            case .thread:
                let entries: [(String, String?)] = [("全部", nil)] + input.threads.map { ($0.title, $0.uuid) }
                var rows: [(String, Bool)] = []
                if state.threadPageStart > 0 { rows.append(("↑ 上一页", true)) }
                rows.append(contentsOf: entries.dropFirst(state.threadPageStart).prefix(pageSize).map { ($0.0, false) })
                if state.threadPageStart + pageSize < entries.count { rows.append(("↓ 下一页", true)) }
                drawDropdown(anchor: threadRectBase, rows: rows.map { (title: $0.0, isNav: $0.1) }, width: threadRectBase.width)
            case .type:
                let rows: [(String, Bool)] = [("全部", false), ("cue", false), ("move", false)]
                drawDropdown(anchor: typeRectBase, rows: rows.map { (title: $0.0, isNav: $0.1) }, width: typeRectBase.width)
            case .none:
                break
            }
            
            context.restoreGState()
        }
        
        // base -> screen rect 映射（用于命中）
        func mapRect(_ r: CGRect) -> CGRect {
            CGRect(
                x: barX + contentOriginX - scrollX + r.minX * contentScale,
                y: barY + contentOriginY + r.minY * contentScale,
                width: r.width * contentScale,
                height: r.height * contentScale
            )
        }
        
        layout = Layout(
            barRect: barRectScreen,
            threadRect: mapRect(threadRectBase),
            typeRect: mapRect(typeRectBase),
            percentRect: mapRect(percentRectBase),
            refreshRect: mapRect(refreshRectBase),
            resetRect: mapRect(resetRectBase),
            dropdownRect: dropdownRect == .zero ? .zero : mapRect(dropdownRect),
            maxScrollX: maxScrollX
        )
    }
    
    // MARK: - HitTest
    func hitTest(point: CGPoint, input: Input) -> Action {
        action(for: hitTarget(point: point, input: input), input: input)
    }

    func hitTarget(point: CGPoint, input: Input) -> Hit {
        if layout.refreshRect.contains(point) { return input.isLoading ? .none : .refresh }
        if layout.resetRect.contains(point) { return .reset }
        if layout.threadRect.contains(point) { return .threadToggle }
        if layout.typeRect.contains(point) { return .typeToggle }
        
        if state.dropdown != .none {
            if layout.dropdownRect.contains(point) {
                let rowH: CGFloat = 28
                let localY = point.y - layout.dropdownRect.minY
                let row = max(0, Int(floor(localY / rowH)))
                
                switch state.dropdown {
                case .thread:
                    let entries: [(String, String?)] = [("全部", nil)] + input.threads.map { ($0.title, $0.uuid) }
                    let pageSize = 10
                    var rowKinds: [Hit] = []
                    if state.threadPageStart > 0 { rowKinds.append(.threadPageUp) }
                    rowKinds.append(contentsOf: entries.dropFirst(state.threadPageStart).prefix(pageSize).map { .threadSelect($0.1) })
                    if state.threadPageStart + pageSize < entries.count { rowKinds.append(.threadPageDown) }
                    guard row >= 0, row < rowKinds.count else { return .none }
                    return rowKinds[row]
                case .type:
                    let entries: [(String, Record.RecordType?)] = [("全部", nil), ("cue", .cue), ("move", .move)]
                    guard row >= 0, row < entries.count else { return .none }
                    return .typeSelect(entries[row].1)
                case .none:
                    return .none
                }
            }
            // dropdown 打开时：点击非 HUD/非 dropdown 区域，视为关闭（抬手触发语义）
            return .closeDropdownOutside
        }
        
        return .none
    }
    
    // MARK: - Drawing helpers
    private func drawRoundedRect(context: CGContext, rect: CGRect, radius: CGFloat, fill: CGColor, stroke: CGColor, lineWidth: CGFloat) {
        let path = CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil)
        context.saveGState()
        context.addPath(path)
        context.setFillColor(fill)
        context.fillPath()
        context.addPath(path)
        context.setStrokeColor(stroke)
        context.setLineWidth(lineWidth)
        context.strokePath()
        context.restoreGState()
    }
    
    private func drawTextInControl(
        context: CGContext,
        text: String,
        rect: CGRect,
        font: Any,
        color: Any,
        paddingX: CGFloat
    ) {
        let t = text as NSString
        #if os(iOS)
        let attrs: [NSAttributedString.Key: Any] = [
            .font: font as! UIFont,
            .foregroundColor: color as! UIColor
        ]
        let size = t.size(withAttributes: attrs)
        let textRect = CGRect(
            x: rect.minX + paddingX,
            y: rect.midY - size.height / 2,
            width: max(0, rect.width - paddingX * 2),
            height: size.height
        )
        t.draw(in: textRect, withAttributes: attrs)
        #elseif os(macOS)
        let attrs: [NSAttributedString.Key: Any] = [
            .font: font as! NSFont,
            .foregroundColor: color as! NSColor
        ]
        let textRect = rect.insetBy(dx: paddingX, dy: 6)
        t.draw(in: textRect, withAttributes: attrs)
        #endif
    }
    
    private func drawTextRow(context: CGContext, text: String, rect: CGRect, font: Any, color: Any) {
        let t = text as NSString
        #if os(iOS)
        let attrs: [NSAttributedString.Key: Any] = [
            .font: font as! UIFont,
            .foregroundColor: color as! UIColor
        ]
        t.draw(in: rect.insetBy(dx: 12, dy: 6), withAttributes: attrs)
        #elseif os(macOS)
        let attrs: [NSAttributedString.Key: Any] = [
            .font: font as! NSFont,
            .foregroundColor: color as! NSColor
        ]
        t.draw(in: rect.insetBy(dx: 12, dy: 6), withAttributes: attrs)
        #endif
    }
}

