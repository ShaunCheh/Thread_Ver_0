//
//  EventListCanvasWorldList.swift
//  Thread_Ver_0
//
//  EventList world-space renderer (CanvasUI 方案A)
//  - 将“虚拟化渲染（日期Header+Record行）”从 EventList.swift 中抽出，iOS/macOS 共用
//

import CoreGraphics
import Foundation

#if os(iOS)
import UIKit
#elseif os(macOS)
import AppKit
#endif

enum EventListCanvasWorldList {
    enum RecordDecorStyle: Equatable {
        /// iOS 端：绿/红/橙/蓝 + 蓝圈数量文本（与旧实现一致）
        case iOSFull
        /// iOS 端：单锚悬浮行（绿/红/蓝 + 蓝圈数量文本；不含橙圈，保持旧实现）
        case iOSAnchored
        /// macOS 端：绿色小圆 +（可选）蓝色小圆（与旧实现一致）
        case macCompact
    }

    private static let decorVisibilityEpsilon: CGFloat = 0.001

    private static func withCenteredScaleAndAlpha(
        context: CGContext,
        center: CGPoint,
        scale: CGFloat,
        alpha: CGFloat,
        _ body: () -> Void
    ) {
        guard scale > decorVisibilityEpsilon, alpha > decorVisibilityEpsilon else { return }
        context.saveGState()
        context.setAlpha(alpha)
        context.translateBy(x: center.x, y: center.y)
        context.scaleBy(x: scale, y: scale)
        context.translateBy(x: -center.x, y: -center.y)
        body()
        context.restoreGState()
    }

    private static func fillScaledCircle(
        context: CGContext,
        center: CGPoint,
        radius: CGFloat,
        color: CGColor,
        visibility: CGFloat
    ) {
        withCenteredScaleAndAlpha(context: context, center: center, scale: visibility, alpha: visibility) {
            context.setFillColor(color)
            context.fillEllipse(
                in: CGRect(
                    x: center.x - radius,
                    y: center.y - radius,
                    width: radius * 2,
                    height: radius * 2
                )
            )
        }
    }

    static func drawPinnedOverlays(
        context: CGContext,
        drawingBoundsWorld: CGRect,
        pinnedTopIndices: [Int],
        pinnedBottomIndices: [Int],
        anchoredIndex: Int?,
        anchoredEdgeIsPinned: Bool,
        records: [Record],
        pinnedDecorStyle: RecordDecorStyle,
        anchoredDecorStyle: RecordDecorStyle,
        decorVisibility: CGFloat,
        pinnedTopRect: (_ recordIndex: Int, _ stackOffset: Int) -> CGRect,
        pinnedBottomRect: (_ recordIndex: Int, _ stackOffset: Int) -> CGRect,
        anchoredRect: (_ recordIndex: Int) -> CGRect
    ) {
        // 顶部堆叠：按 stackOffset 自上而下
        if !pinnedTopIndices.isEmpty {
            for (stackIdx, idx) in pinnedTopIndices.enumerated() {
                guard idx >= 0, idx < records.count else { continue }
                let rect = pinnedTopRect(idx, stackIdx)
                let record = records[idx]
                // 方案C：背景随缩放开始染色；进度与圆圈 fadeEnd 同步（t=1-decorVisibility）
                let tintProgress = max(0, min(1, 1 - decorVisibility))
                EventEntity.drawBackground(record: record, in: rect, context: context, tintProgress: tintProgress)
                EventEntity.drawContent(record: record, in: rect, context: context, dateHeader: nil)
                drawRecordDecor(context: context, itemRect: rect, record: record, style: pinnedDecorStyle, decorVisibility: decorVisibility)
            }
        }

        // 底部堆叠：按 stackOffset 自下而上（rect 由调用方决定）
        if !pinnedBottomIndices.isEmpty {
            for (stackIdx, idx) in pinnedBottomIndices.enumerated() {
                guard idx >= 0, idx < records.count else { continue }
                let rect = pinnedBottomRect(idx, stackIdx)
                let record = records[idx]
                // 方案C：背景随缩放开始染色；进度与圆圈 fadeEnd 同步（t=1-decorVisibility）
                let tintProgress = max(0, min(1, 1 - decorVisibility))
                EventEntity.drawBackground(record: record, in: rect, context: context, tintProgress: tintProgress)
                EventEntity.drawContent(record: record, in: rect, context: context, dateHeader: nil)
                drawRecordDecor(context: context, itemRect: rect, record: record, style: pinnedDecorStyle, decorVisibility: decorVisibility)
            }
        }

        // 单锚：若存在且处于 pinned 状态，且不与顶部/底部堆叠重复
        if anchoredEdgeIsPinned,
           let aIndex = anchoredIndex,
           aIndex >= 0, aIndex < records.count,
           !pinnedTopIndices.contains(aIndex),
           !pinnedBottomIndices.contains(aIndex) {
            let rect = anchoredRect(aIndex)
            let record = records[aIndex]
            // 方案C：背景随缩放开始染色；进度与圆圈 fadeEnd 同步（t=1-decorVisibility）
            let tintProgress = max(0, min(1, 1 - decorVisibility))
            EventEntity.drawBackground(record: record, in: rect, context: context, tintProgress: tintProgress)
            EventEntity.drawContent(record: record, in: rect, context: context, dateHeader: nil)
            drawRecordDecor(context: context, itemRect: rect, record: record, style: anchoredDecorStyle, decorVisibility: decorVisibility)
        }
    }

    static func rectForRecordIndex(
        _ idx: Int,
        drawingBoundsWorld: CGRect,
        pinnedTopIndices: [Int],
        pinnedBottomIndices: [Int],
        anchoredIndex: Int?,
        anchoredEdgeIsPinned: Bool,
        pinnedTopRect: (_ recordIndex: Int, _ stackOffset: Int) -> CGRect,
        pinnedBottomRect: (_ recordIndex: Int, _ stackOffset: Int) -> CGRect,
        anchoredRect: (_ recordIndex: Int) -> CGRect,
        scrollingRect: (_ recordIndex: Int) -> CGRect?
    ) -> CGRect {
        if let stackPos = pinnedTopIndices.firstIndex(of: idx) {
            return pinnedTopRect(idx, stackPos)
        }
        if let stackPosB = pinnedBottomIndices.firstIndex(of: idx) {
            return pinnedBottomRect(idx, stackPosB)
        }
        if anchoredEdgeIsPinned, let aIndex = anchoredIndex, aIndex == idx {
            return anchoredRect(idx)
        }
        return scrollingRect(idx)
            ?? CGRect(
                x: drawingBoundsWorld.minX + 12,
                y: drawingBoundsWorld.minY,
                width: drawingBoundsWorld.width - 24,
                height: EventEntity.itemHeight
            )
    }

    static func fillOverlayRects(context: CGContext, rects: [CGRect], color: CGColor) {
        guard !rects.isEmpty else { return }
        context.saveGState()
        context.setFillColor(color)
        for r in rects {
            context.fill(r)
        }
        context.restoreGState()
    }

    static func strokeDashedSegments(
        context: CGContext,
        segments: [(from: CGPoint, to: CGPoint)],
        strokeColor: CGColor,
        lineWidth: CGFloat,
        dash: [CGFloat]
    ) {
        guard !segments.isEmpty else { return }
        context.saveGState()
        context.setLineWidth(lineWidth)
        context.setLineDash(phase: 0, lengths: dash)
        context.setStrokeColor(strokeColor)
        for s in segments {
            context.beginPath()
            context.move(to: s.from)
            context.addLine(to: s.to)
            context.strokePath()
        }
        context.setLineDash(phase: 0, lengths: [])
        context.restoreGState()
    }

    static func rectsForRecordIndices<S: Sequence>(
        _ indices: S,
        drawingBoundsWorld: CGRect,
        pinnedTopIndices: [Int],
        pinnedBottomIndices: [Int],
        anchoredIndex: Int?,
        anchoredEdgeIsPinned: Bool,
        pinnedTopRect: (_ recordIndex: Int, _ stackOffset: Int) -> CGRect,
        pinnedBottomRect: (_ recordIndex: Int, _ stackOffset: Int) -> CGRect,
        anchoredRect: (_ recordIndex: Int) -> CGRect,
        scrollingRect: (_ recordIndex: Int) -> CGRect?
    ) -> [CGRect] where S.Element == Int {
        var out: [CGRect] = []
        for idx in indices {
            out.append(
                rectForRecordIndex(
                    idx,
                    drawingBoundsWorld: drawingBoundsWorld,
                    pinnedTopIndices: pinnedTopIndices,
                    pinnedBottomIndices: pinnedBottomIndices,
                    anchoredIndex: anchoredIndex,
                    anchoredEdgeIsPinned: anchoredEdgeIsPinned,
                    pinnedTopRect: pinnedTopRect,
                    pinnedBottomRect: pinnedBottomRect,
                    anchoredRect: anchoredRect,
                    scrollingRect: scrollingRect
                )
            )
        }
        return out
    }

    static func circleDragSegments(
        states: [(circleRecordUUID: String, touchPoint: CGPoint)],
        resolveIndex: (String) -> Int?,
        circleCenter: (Int) -> CGPoint?
    ) -> [(from: CGPoint, to: CGPoint)] {
        var segments: [(from: CGPoint, to: CGPoint)] = []
        segments.reserveCapacity(states.count)
        for s in states {
            guard let srcIndex = resolveIndex(s.circleRecordUUID) else { continue }
            guard let c = circleCenter(srcIndex) else { continue }
            segments.append((from: c, to: s.touchPoint))
        }
        return segments
    }

    static func circleDragHighlightIndices(
        states: [(circleRecordUUID: String, touchPoint: CGPoint)],
        resolveIndex: (String) -> Int?,
        indexAtWorldPoint: (CGPoint) -> Int?
    ) -> Set<Int> {
        var out = Set<Int>()
        for s in states {
            guard let srcIndex = resolveIndex(s.circleRecordUUID) else { continue }
            guard let idx = indexAtWorldPoint(s.touchPoint) else { continue }
            if idx != srcIndex {
                out.insert(idx)
            }
        }
        return out
    }

    /// 绘制“随内容滚动”的可见行（日期Header + Record行）
    /// - File: Thread_Ver_0/EventMap/EventList.swift (called from draw world closure)
    /// - Purpose: 抽离虚拟化渲染主循环，减少 EventList.swift 体积与分支差异
    static func drawVisibleItems(
        context: CGContext,
        drawingBoundsWorld: CGRect,
        topWorld: CGFloat,
        bottomWorld: CGFloat,
        displayItems: [EventListDisplayItem],
        displayBaseMinY: [CGFloat],
        dateHeaderHeight: CGFloat,
        recordDecorStyle: RecordDecorStyle,
        decorVisibility: CGFloat,
        records: [Record],
        indentWorldForRecordIndex: (Int) -> CGFloat,
        contentRectForRecordIndex: (Int, CGRect, CGFloat) -> CGRect?,
        contentOffsetWorld: CGFloat,
        anchoredEdgeIsPinned: (Int) -> Bool,
        pinnedTopContains: (Int) -> Bool,
        pinnedBottomContains: (Int) -> Bool
    ) -> (visibleCount: Int, skippedCount: Int) {
        var visibleCount = 0
        var skippedCount = 0

        func displayItemHeight(_ item: EventListDisplayItem) -> CGFloat {
            switch item {
            case .dateHeader:
                return dateHeaderHeight
            case .record:
                return EventEntity.itemHeight
            }
        }

        for (displayIndex, item) in displayItems.enumerated() {
            guard displayIndex < displayBaseMinY.count else { break }
            let itemMinY = drawingBoundsWorld.minY + displayBaseMinY[displayIndex]
            let itemH = displayItemHeight(item)
            let indentX: CGFloat = {
                if case .record(let recordIndex) = item { return indentWorldForRecordIndex(recordIndex) }
                return 0
            }()

            let itemRect = CGRect(
                x: drawingBoundsWorld.minX + 12 + indentX,
                y: itemMinY,
                width: drawingBoundsWorld.width - 24,
                height: itemH
            )

            if itemRect.minY > bottomWorld { break }
            guard itemRect.maxY >= topWorld && itemRect.minY <= bottomWorld else {
                skippedCount += 1
                continue
            }

            switch item {
            case .dateHeader(let text):
                #if os(iOS)
                let paragraphStyle = NSMutableParagraphStyle()
                paragraphStyle.alignment = .left
                paragraphStyle.lineBreakMode = .byTruncatingTail
                let attributes: [NSAttributedString.Key: Any] = [
                    .font: UIFont.systemFont(ofSize: 13, weight: .semibold),
                    .foregroundColor: UIColor.secondaryLabel,
                    .paragraphStyle: paragraphStyle
                ]
                (text as NSString).draw(in: itemRect.insetBy(dx: 12, dy: 4), withAttributes: attributes)
                #elseif os(macOS)
                let paragraphStyle = NSMutableParagraphStyle()
                paragraphStyle.alignment = .left
                paragraphStyle.lineBreakMode = .byTruncatingTail
                let attributes: [NSAttributedString.Key: Any] = [
                    .font: NSFont.systemFont(ofSize: 13, weight: .semibold),
                    .foregroundColor: NSColor.secondaryLabelColor,
                    .paragraphStyle: paragraphStyle
                ]
                (text as NSString).draw(in: itemRect.insetBy(dx: 12, dy: 4), withAttributes: attributes)
                #endif
                visibleCount += 1

            case .record(let recordIndex):
                if anchoredEdgeIsPinned(recordIndex) || pinnedTopContains(recordIndex) || pinnedBottomContains(recordIndex) {
                    continue
                }

                guard recordIndex >= 0, recordIndex < records.count else { continue }
                let record = records[recordIndex]
                // 方案C：背景层/内容层拆分。背景随缩放开始染色，与圆圈 fadeEnd 使用同一 decorVisibility 映射。
                let tintProgress = max(0, min(1, 1 - decorVisibility))
                EventEntity.drawBackground(record: record, in: itemRect, context: context, tintProgress: tintProgress)
                EventEntity.drawContent(record: record, in: itemRect, context: context, dateHeader: nil)

                drawRecordDecor(context: context, itemRect: itemRect, record: record, style: recordDecorStyle, decorVisibility: decorVisibility)

                visibleCount += 1
            }
        }

        return (visibleCount, skippedCount)
    }

    private static func drawRecordDecor(
        context: CGContext,
        itemRect: CGRect,
        record: Record,
        style: RecordDecorStyle,
        decorVisibility: CGFloat
    ) {
        guard decorVisibility > decorVisibilityEpsilon else { return }
        switch style {
        case .iOSFull:
            let circleRadius: CGFloat = 12
            let spacing: CGFloat = 8
            let greenCenterX = itemRect.maxX - circleRadius - 8
            let circleCenterY = itemRect.midY

            #if os(iOS)
            let green = UIColor.green.cgColor
            #elseif os(macOS)
            let green = NSColor.green.cgColor
            #endif
            let greenCenter = CGPoint(x: greenCenterX, y: circleCenterY)
            fillScaledCircle(context: context, center: greenCenter, radius: circleRadius, color: green, visibility: decorVisibility)

            #if os(iOS)
            let red = UIColor.red.cgColor
            #elseif os(macOS)
            let red = NSColor.red.cgColor
            #endif
            let redCenterX = greenCenterX - (2 * circleRadius + spacing)
            let redCenter = CGPoint(x: redCenterX, y: circleCenterY)
            fillScaledCircle(context: context, center: redCenter, radius: circleRadius, color: red, visibility: decorVisibility)

            #if os(iOS)
            let orange = UIColor.orange.cgColor
            #elseif os(macOS)
            let orange = NSColor.orange.cgColor
            #endif
            let orangeCenterX = redCenterX - (2 * circleRadius + spacing)
            let orangeCenter = CGPoint(x: orangeCenterX, y: circleCenterY)
            fillScaledCircle(context: context, center: orangeCenter, radius: circleRadius, color: orange, visibility: decorVisibility)

            // 蓝圈语义：图片附件数量（视频附件暂不计入）
            let attachments = record.imageAttachmentIDs
            if !attachments.isEmpty {
                let blueCenterX = orangeCenterX - (2 * circleRadius + spacing)
                #if os(iOS)
                let blue = UIColor.systemBlue.cgColor
                #elseif os(macOS)
                let blue = NSColor.systemBlue.cgColor
                #endif
                let blueCenter = CGPoint(x: blueCenterX, y: circleCenterY)
                withCenteredScaleAndAlpha(context: context, center: blueCenter, scale: decorVisibility, alpha: decorVisibility) {
                    context.setFillColor(blue)
                    context.fillEllipse(
                        in: CGRect(
                            x: blueCenterX - circleRadius,
                            y: circleCenterY - circleRadius,
                            width: circleRadius * 2,
                            height: circleRadius * 2
                        )
                    )

                    let countText = "\(attachments.count)" as NSString
                    #if os(iOS)
                    let font = UIFont.systemFont(ofSize: circleRadius * 1.0, weight: .bold)
                    let attrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: UIColor.white]
                    #elseif os(macOS)
                    let font = NSFont.systemFont(ofSize: circleRadius * 1.0, weight: .bold)
                    let attrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: NSColor.white]
                    #endif
                    let size = countText.size(withAttributes: attrs)
                    let textRect = CGRect(x: blueCenterX - size.width / 2, y: circleCenterY - size.height / 2, width: size.width, height: size.height)
                    countText.draw(in: textRect, withAttributes: attrs)
                }
            }

        case .iOSAnchored:
            let circleRadius: CGFloat = 12
            let spacing: CGFloat = 8
            let greenCenterX = itemRect.maxX - circleRadius - 8
            let circleCenterY = itemRect.midY

            #if os(iOS)
            let green = UIColor.green.cgColor
            #elseif os(macOS)
            let green = NSColor.green.cgColor
            #endif
            let greenCenter = CGPoint(x: greenCenterX, y: circleCenterY)
            fillScaledCircle(context: context, center: greenCenter, radius: circleRadius, color: green, visibility: decorVisibility)

            #if os(iOS)
            let red = UIColor.red.cgColor
            #elseif os(macOS)
            let red = NSColor.red.cgColor
            #endif
            let redCenterX = greenCenterX - (2 * circleRadius + spacing)
            let redCenter = CGPoint(x: redCenterX, y: circleCenterY)
            fillScaledCircle(context: context, center: redCenter, radius: circleRadius, color: red, visibility: decorVisibility)

            // 蓝圈语义：图片附件数量（视频附件暂不计入）
            let attachments = record.imageAttachmentIDs
            if !attachments.isEmpty {
                let blueCenterX = redCenterX - (2 * circleRadius + spacing)
                #if os(iOS)
                let blue = UIColor.systemBlue.cgColor
                #elseif os(macOS)
                let blue = NSColor.systemBlue.cgColor
                #endif
                let blueCenter = CGPoint(x: blueCenterX, y: circleCenterY)
                withCenteredScaleAndAlpha(context: context, center: blueCenter, scale: decorVisibility, alpha: decorVisibility) {
                    context.setFillColor(blue)
                    context.fillEllipse(
                        in: CGRect(
                            x: blueCenterX - circleRadius,
                            y: circleCenterY - circleRadius,
                            width: circleRadius * 2,
                            height: circleRadius * 2
                        )
                    )

                    let countText = "\(attachments.count)" as NSString
                    #if os(iOS)
                    let font = UIFont.systemFont(ofSize: circleRadius * 1.0, weight: .bold)
                    let attrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: UIColor.white]
                    #elseif os(macOS)
                    let font = NSFont.systemFont(ofSize: circleRadius * 1.0, weight: .bold)
                    let attrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: NSColor.white]
                    #endif
                    let size = countText.size(withAttributes: attrs)
                    let textRect = CGRect(x: blueCenterX - size.width / 2, y: circleCenterY - size.height / 2, width: size.width, height: size.height)
                    countText.draw(in: textRect, withAttributes: attrs)
                }
            }

        case .macCompact:
            let circleRadius: CGFloat = 6
            let circleCenterX = itemRect.maxX - circleRadius - 8
            let circleCenterY = itemRect.midY

            #if os(iOS)
            let green = UIColor.green.cgColor
            #elseif os(macOS)
            let green = NSColor.green.cgColor
            #endif
            let greenCenter = CGPoint(x: circleCenterX, y: circleCenterY)
            fillScaledCircle(context: context, center: greenCenter, radius: circleRadius, color: green, visibility: decorVisibility)

            // 蓝点语义：图片附件存在（视频附件暂不计入）
            let attachments = record.imageAttachmentIDs
            if !attachments.isEmpty {
                let spacing: CGFloat = 4
                let blueCenterX = circleCenterX - (2 * circleRadius + spacing)
                #if os(iOS)
                let blue = UIColor.systemBlue.cgColor
                #elseif os(macOS)
                let blue = NSColor.systemBlue.cgColor
                #endif
                let blueCenter = CGPoint(x: blueCenterX, y: circleCenterY)
                fillScaledCircle(context: context, center: blueCenter, radius: circleRadius, color: blue, visibility: decorVisibility)
            }
        }
    }
}

