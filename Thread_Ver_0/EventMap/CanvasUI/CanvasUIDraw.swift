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
    static func barFill(_ ap: CanvasUIAppearance) -> CGColor {
        resolve(UIColor.systemBackground, ap, alpha: 0.92)
    }
    static func barStroke(_ ap: CanvasUIAppearance) -> CGColor {
        resolve(UIColor.systemGray3, ap, alpha: 0.9)
    }
    static func ctlFillIdle(_ ap: CanvasUIAppearance) -> CGColor {
        resolve(UIColor.systemGray6, ap)
    }
    static func ctlFillActive(_ ap: CanvasUIAppearance) -> CGColor {
        resolve(UIColor.systemGray4, ap)
    }
    static func ctlStroke(_ ap: CanvasUIAppearance) -> CGColor {
        resolve(UIColor.systemGray3, ap)
    }

    static var label: UIColor { UIColor.label }
    static var secondaryLabel: UIColor { UIColor.secondaryLabel }

    private static func resolve(_ color: UIColor, _ ap: CanvasUIAppearance, alpha: CGFloat? = nil) -> CGColor {
        let style: UIUserInterfaceStyle = {
            switch ap {
            case .light: return .light
            case .dark: return .dark
            case .unspecified: return .unspecified
            }
        }()
        let trait = UITraitCollection(userInterfaceStyle: style)
        let resolved = color.resolvedColor(with: trait)
        return (alpha != nil ? resolved.withAlphaComponent(alpha!) : resolved).cgColor
    }
    #elseif os(macOS)
    static func barFill(_ ap: CanvasUIAppearance) -> CGColor {
        resolve(NSColor.windowBackgroundColor, ap, alpha: 0.92)
    }
    static func barStroke(_ ap: CanvasUIAppearance) -> CGColor {
        resolve(NSColor.separatorColor, ap, alpha: 0.9)
    }
    static func ctlFillIdle(_ ap: CanvasUIAppearance) -> CGColor {
        resolve(NSColor.windowBackgroundColor, ap)
    }
    static func ctlFillActive(_ ap: CanvasUIAppearance) -> CGColor {
        resolve(NSColor.controlColor, ap)
    }
    static func ctlStroke(_ ap: CanvasUIAppearance) -> CGColor {
        resolve(NSColor.separatorColor, ap)
    }

    static var label: NSColor { NSColor.labelColor }
    static var secondaryLabel: NSColor { NSColor.secondaryLabelColor }

    private static func resolve(_ color: NSColor, _ ap: CanvasUIAppearance, alpha: CGFloat? = nil) -> CGColor {
        let appearanceName: NSAppearance.Name? = {
            switch ap {
            case .light: return .aqua
            case .dark: return .darkAqua
            case .unspecified: return nil
            }
        }()
        let c = (alpha != nil ? color.withAlphaComponent(alpha!) : color)
        guard let appearanceName, let appearance = NSAppearance(named: appearanceName) else {
            return c.cgColor
        }
        var out: CGColor = c.cgColor
        appearance.performAsCurrentDrawingAppearance {
            out = c.cgColor
        }
        return out
    }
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

