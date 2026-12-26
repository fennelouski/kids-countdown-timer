import SwiftUI

// Bridge the shared SceneKit and Metal surfaces to AppKit.
typealias UIColor = NSColor
typealias UIFont = NSFont
typealias UIImage = NSImage
typealias UIView = NSView

extension NSImage {
    convenience init(cgImage: CGImage) { self.init(cgImage: cgImage, size: .zero) }
    var cgImage: CGImage? { cgImage(forProposedRect: nil, context: nil, hints: nil) }
}

func UIGraphicsGetCurrentContext() -> CGContext? { NSGraphicsContext.current?.cgContext }

extension NSView {
    func setNeedsDisplay() { needsDisplay = true }
}

@MainActor protocol UIViewRepresentable: NSViewRepresentable {
    func makeUIView(context: Context) -> NSViewType
    func updateUIView(_ view: NSViewType, context: Context)
    static func dismantleUIView(_ view: NSViewType, coordinator: Coordinator)
}

extension UIViewRepresentable {
    func makeNSView(context: Context) -> NSViewType { makeUIView(context: context) }
    func updateNSView(_ view: NSViewType, context: Context) { updateUIView(view, context: context) }
    static func dismantleUIView(_ view: NSViewType, coordinator: Coordinator) {}
    static func dismantleNSView(_ view: NSViewType, coordinator: Coordinator) {
        dismantleUIView(view, coordinator: coordinator)
    }
}
