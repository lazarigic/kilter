import AppKit

/// A short on-screen message that looks like the system HUD ("Restored: 7 windows").
enum HUD {
    private static var panel: NSPanel?
    private static var hideWork: DispatchWorkItem?

    static func show(_ text: String, symbol: String = "rectangle.split.2x2") {
        hideWork?.cancel()
        panel?.orderOut(nil)

        let screen = NSScreen.screens.first { NSMouseInRect(NSEvent.mouseLocation, $0.frame, false) } ?? NSScreen.main
        guard let screen else { return }

        let label = NSTextField(labelWithString: text)
        label.font = .systemFont(ofSize: 15, weight: .medium)
        label.textColor = .labelColor
        let icon = NSImageView(image: NSImage(systemSymbolName: symbol, accessibilityDescription: nil) ?? NSImage())
        icon.symbolConfiguration = .init(pointSize: 18, weight: .medium)
        icon.contentTintColor = .labelColor

        let stack = NSStackView(views: [icon, label])
        stack.spacing = 10
        stack.edgeInsets = NSEdgeInsets(top: 14, left: 20, bottom: 14, right: 22)
        let size = stack.fittingSize

        let p = makeOverlayPanel(size: size)
        let effect = p.contentView as! NSVisualEffectView
        stack.frame = effect.bounds
        stack.autoresizingMask = [.width, .height]
        effect.addSubview(stack)

        let visible = screen.visibleFrame
        p.setFrameOrigin(NSPoint(x: visible.midX - size.width / 2, y: visible.minY + visible.height * 0.18))
        p.alphaValue = 1
        p.orderFrontRegardless()
        panel = p

        let work = DispatchWorkItem { fadeOut(p) }
        hideWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.6, execute: work)
    }

    /// A big number in the middle of every display, to show which one is "Display 1", "Display 2"...
    static func identifyDisplays() {
        for (index, display) in Displays.current().enumerated() {
            guard let screen = Displays.screen(for: display) else { continue }
            let number = NSTextField(labelWithString: "\(index + 1)")
            number.font = .systemFont(ofSize: 110, weight: .bold)
            number.alignment = .center
            let name = NSTextField(labelWithString: display.name)
            name.font = .systemFont(ofSize: 15, weight: .medium)
            name.alignment = .center
            name.textColor = .secondaryLabelColor
            let stack = NSStackView(views: [number, name])
            stack.orientation = .vertical
            stack.spacing = 2
            stack.edgeInsets = NSEdgeInsets(top: 18, left: 30, bottom: 24, right: 30)
            let size = NSSize(width: max(240, stack.fittingSize.width), height: stack.fittingSize.height)

            let p = makeOverlayPanel(size: size)
            stack.frame = p.contentView!.bounds
            stack.autoresizingMask = [.width, .height]
            p.contentView!.addSubview(stack)
            p.setFrameOrigin(NSPoint(x: screen.frame.midX - size.width / 2, y: screen.frame.midY - size.height / 2))
            p.orderFrontRegardless()
            identifyPanels.append(p)
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) {
                fadeOut(p) { identifyPanels.removeAll { $0 === p } }
            }
        }
    }

    private static var identifyPanels: [NSPanel] = []

    private static func makeOverlayPanel(size: NSSize) -> NSPanel {
        let p = NSPanel(contentRect: NSRect(origin: .zero, size: size),
                        styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        p.level = .statusBar
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = true
        p.ignoresMouseEvents = true
        p.isReleasedWhenClosed = false
        p.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]
        let effect = NSVisualEffectView(frame: NSRect(origin: .zero, size: size))
        effect.material = .hudWindow
        effect.blendingMode = .behindWindow
        effect.state = .active
        effect.wantsLayer = true
        effect.layer?.cornerRadius = 16
        effect.layer?.masksToBounds = true
        p.contentView = effect
        return p
    }

    private static func fadeOut(_ panel: NSPanel, completion: (() -> Void)? = nil) {
        NSAnimationContext.runAnimationGroup({ context in
            context.duration = 0.35
            panel.animator().alphaValue = 0
        }, completionHandler: {
            panel.orderOut(nil)
            completion?()
        })
    }
}
