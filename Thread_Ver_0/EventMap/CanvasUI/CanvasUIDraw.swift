//
//  CanvasUIDraw.swift
//  Thread_Ver_0
//
//  Canvas UI drawing helpers (colors/fonts/rounded rect)
//

import CoreGraphics
import Foundation

#if os(iOS)
import UIKit
#elseif os(macOS)
import AppKit
#endif

enum CanvasUIColor {
    #if os(iOS)
    static let barFill = UIColor.systemBackground.withAlphaComponent(0.92).cgColor
    static let barStroke = UIColor.systemGray3.withAlphaComponent(0.9).cgColor
    static let ctlFillIdle = UIColor.systemGray6.cgColor
    static let ctlFillActive = UIColor.systemGray4.cgColor
    static let ctlStroke = UIColor.systemGray3.cgColor
    static let label = UIColor.label
    static let secondaryLabel = UIColor.secondaryLabel
    #elseif os(macOS)
    static let barFill = NSColor.windowBackgroundColor.withAlphaComponent(0.92).cgColor
    static let barStroke = NSColor.separatorColor.withAlphaComponent(0.9).cgColor
    static let ctlFillIdle = NSColor.windowBackgroundColor.cgColor
    static let ctlFillActive = NSColor.controlColor.cgColor
    static let ctlStroke = NSColor.separatorColor.cgColor
    static let label = NSColor.labelColor
    static let secondaryLabel = NSColor.secondaryLabelColor
    #endif
}

enum CanvasUIFont {
    #if os(iOS)
    static func semibold(_ size: CGFloat) -> UIFont { UIFont.systemFont(ofSize: size, weight: .semibold) }
    static func regularMonoDigit(_ size: CGFloat) -> UIFont { UIFont.monospacedDigitSystemFont(ofSize: size, weight: .regular) }
    #elseif os(macOS)
    static func semibold(_ size: CGFloat) -> NSFont { NSFont.systemFont(ofSize: size, weight: .semibold) }
    static func regularMonoDigit(_ size: CGFloat) -> NSFont { NSFont.monospacedDigitSystemFont(ofSize: size, weight: .regular) }
    #endif
}

func canvasDrawRoundedRect(context: CGContext, rect: CGRect, radius: CGFloat, fill: CGColor, stroke: CGColor, lineWidth: CGFloat) {
    context.saveGState()
    defer { context.restoreGState() }

    let r = max(0, radius)
    let path: CGPath
    if r <= 0.001 {
        path = CGPath(rect: rect, transform: nil)
    } else {
        path = CGPath(roundedRect: rect, cornerWidth: r, cornerHeight: r, transform: nil)
    }

    context.addPath(path)
    context.setFillColor(fill)
    context.fillPath()

    context.addPath(path)
    context.setStrokeColor(stroke)
    context.setLineWidth(lineWidth)
    context.strokePath()
}

