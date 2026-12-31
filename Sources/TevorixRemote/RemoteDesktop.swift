//
// Tevorix VNC
// Copyright (c) 2026 Tevorix Labs
// SPDX-License-Identifier: GPL-2.0-or-later
//
// See LICENSE for licensing details.
//

import SwiftUI
import AppKit

struct RemoteDesktop: NSViewRepresentable {
    @ObservedObject var session: VNCSession
    func makeNSView(context: Context) -> DesktopView {
        let view = DesktopView()
        view.session = session
        return view
    }
    func updateNSView(_ view: DesktopView, context: Context) {
        view.session = session
        if session.readOnly { view.releaseInput() }
        view.image = session.frame
    }
    static func dismantleNSView(_ nsView: DesktopView, coordinator: ()) { nsView.releaseInput() }
}
final class DesktopView: NSView {
    weak var session: VNCSession?
    var image: CGImage? { didSet { needsDisplay = true } }
    private var mouseMask: Int32 = 0
    private var lastPoint: (Int32, Int32) = (0, 0)
    private var pressed: [UInt16: UInt32] = [:]
    private var modifiers: [UInt16: UInt32] = [:]
    private var tracker: NSTrackingArea?
    override var acceptsFirstResponder: Bool { true }
    override var isFlipped: Bool { true }
    private var fitted: CGRect {
        guard let image, image.width > 0, image.height > 0 else { return .zero }
        let ratio = min(bounds.width / CGFloat(image.width), bounds.height / CGFloat(image.height))
        let size = CGSize(width: CGFloat(image.width) * ratio, height: CGFloat(image.height) * ratio)
        return CGRect(x: (bounds.width-size.width)/2, y: (bounds.height-size.height)/2, width: size.width, height: size.height)
    }
    override func draw(_ dirtyRect: NSRect) {
        NSColor.black.setFill(); NSBezierPath.fill(bounds)
        guard let image, let context = NSGraphicsContext.current?.cgContext else { return }
        let rect = fitted
        context.saveGState()
        context.translateBy(x: rect.minX, y: rect.maxY)
        context.scaleBy(x: 1, y: -1)
        context.interpolationQuality = .medium
        context.draw(image, in: CGRect(origin: .zero, size: rect.size))
        context.restoreGState()
    }
    override func updateTrackingAreas() {
        if let tracker { removeTrackingArea(tracker) }
        let area = NSTrackingArea(rect: .zero, options: [.inVisibleRect, .activeInKeyWindow, .mouseMoved], owner: self, userInfo: nil)
        addTrackingArea(area); tracker = area
        super.updateTrackingAreas()
    }
    private func point(_ event: NSEvent, clamp: Bool = false) -> (Int32, Int32)? {
        guard let image, fitted.width > 0 else { return nil }
        let p = convert(event.locationInWindow, from: nil)
        let r = fitted
        guard clamp || r.contains(p) else { return nil }
        let x = max(0, min(image.width-1, Int((p.x-r.minX)/r.width*CGFloat(image.width))))
        let y = max(0, min(image.height-1, Int((p.y-r.minY)/r.height*CGFloat(image.height))))
        return (Int32(x), Int32(y))
    }
    private func move(_ event: NSEvent, button: Int32 = 0, down: Bool? = nil) {
        guard session?.readOnly == false else { return }
        guard let p = point(event, clamp: mouseMask != 0 || down == false) else { return }
        if let down {
            if down { window?.makeFirstResponder(self); mouseMask |= button }
            else { mouseMask &= ~button }
        }
        lastPoint = p
        session?.enqueue(.pointer(p.0, p.1, mouseMask))
    }
    override func mouseMoved(with event: NSEvent) { move(event) }
    override func mouseDown(with event: NSEvent) { move(event, button: 1, down: true) }
    override func mouseUp(with event: NSEvent) { move(event, button: 1, down: false) }
    override func mouseDragged(with event: NSEvent) { move(event) }
    override func rightMouseDown(with event: NSEvent) { move(event, button: 4, down: true) }
    override func rightMouseUp(with event: NSEvent) { move(event, button: 4, down: false) }
    override func rightMouseDragged(with event: NSEvent) { move(event) }
    override func otherMouseDown(with event: NSEvent) { move(event, button: 2, down: true) }
    override func otherMouseUp(with event: NSEvent) { move(event, button: 2, down: false) }
    override func otherMouseDragged(with event: NSEvent) { move(event) }
    override func scrollWheel(with event: NSEvent) {
        guard let p = point(event), session?.readOnly == false, event.scrollingDeltaY != 0 else { return }
        let bit: Int32 = event.scrollingDeltaY > 0 ? 8 : 16
        session?.enqueue(.pointer(p.0, p.1, mouseMask | bit))
        session?.enqueue(.pointer(p.0, p.1, mouseMask))
    }
    private func keysym(_ event: NSEvent) -> UInt32? {
        let special: [UInt16: UInt32] = [
            36:0xff0d, 48:0xff09, 51:0xff08, 53:0xff1b, 117:0xffff,
            123:0xff51, 124:0xff53, 125:0xff54, 126:0xff52,
            115:0xff50, 119:0xff57, 116:0xff55, 121:0xff56,
            122:0xffbe, 120:0xffbf, 99:0xffc0, 118:0xffc1, 96:0xffc2, 97:0xffc3,
            98:0xffc4, 100:0xffc5, 101:0xffc6, 109:0xffc7, 103:0xffc8, 111:0xffc9,
            76:0xff8d
        ]
        if let value = special[event.keyCode] { return value }
        guard let scalar = event.charactersIgnoringModifiers?.unicodeScalars.first, scalar.value >= 32 else { return nil }
        let v = scalar.value
        return v <= 255 ? v : (0x01000000 | v)
    }
    override func keyDown(with event: NSEvent) {
        guard let key = keysym(event), session?.readOnly == false else { return }
        pressed[event.keyCode] = key; session?.enqueue(.key(key, true))
    }
    override func keyUp(with event: NSEvent) {
        guard let key = pressed.removeValue(forKey: event.keyCode) else { return }
        session?.enqueue(.key(key, false))
    }
    override func flagsChanged(with event: NSEvent) {
        let mapping: [UInt16: (NSEvent.ModifierFlags, UInt32)] = [
            56:(.shift,0xffe1), 60:(.shift,0xffe2), 59:(.control,0xffe3), 62:(.control,0xffe4),
            58:(.option,0xffe9), 61:(.option,0xffea), 55:(.command,0xffeb), 54:(.command,0xffec)
        ]
        guard let (flag, key) = mapping[event.keyCode], session?.readOnly == false else { return }
        let down = event.modifierFlags.contains(flag) && modifiers[event.keyCode] == nil
        if down { modifiers[event.keyCode] = key } else { modifiers.removeValue(forKey: event.keyCode) }
        session?.enqueue(.key(key, down))
    }
    override func resignFirstResponder() -> Bool { releaseInput(); return super.resignFirstResponder() }
    func releaseInput() {
        for key in pressed.values { session?.enqueue(.key(key, false), releasing: true) }
        for key in modifiers.values { session?.enqueue(.key(key, false), releasing: true) }
        if mouseMask != 0 { session?.enqueue(.pointer(lastPoint.0, lastPoint.1, 0), releasing: true) }
        pressed.removeAll(); modifiers.removeAll(); mouseMask = 0
    }
}
