// SPDX-License-Identifier: GPL-3.0-only
import AppKit
import CoreImage
import ImageIO

// MacLaunchpad 使用桌面墙纸。先缩图再模糊，不截取屏幕，也不会把当前窗口内容带进背景。
final class Wallpaper {
    private var key = ""
    private var image: NSImage?
    func render(screen: NSScreen) -> NSImage? {
        let size = screen.frame.size
        guard let url = NSWorkspace.shared.desktopImageURL(for: screen) else { return nil }
        let newKey = url.path + NSStringFromSize(size)
        if newKey == key { return image }
        let opts: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true,
                                     kCGImageSourceThumbnailMaxPixelSize: 620,
                                     kCGImageSourceCreateThumbnailWithTransform: true]
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let cg = CGImageSourceCreateThumbnailAtIndex(source, 0, opts as CFDictionary) else { return nil }
        let original = CIImage(cgImage: cg)
        let rect = original.extent
        let scale = min(rect.width / size.width, rect.height / size.height)
        let crop = CGRect(x: (rect.width - size.width * scale)/2, y: (rect.height - size.height * scale)/2,
                          width: size.width * scale, height: size.height * scale).integral
        let output = original.clampedToExtent()
            .applyingGaussianBlur(sigma: max(6, 34 * scale))
            .cropped(to: crop)
            .applyingFilter("CIColorControls", parameters: [kCIInputSaturationKey: 1.49])
        guard let result = CIContext(options: [.cacheIntermediates: false, .workingColorSpace: CGColorSpace(name: CGColorSpace.sRGB)!]).createCGImage(output, from: crop) else { return nil }
        key = newKey
        image = NSImage(cgImage: result, size: size)
        return image
    }
}

final class Backdrop: NSView {
    var picture: NSImage? { didSet { needsDisplay = true } }
    override func draw(_ dirtyRect: NSRect) {
        if let picture {
            picture.draw(in: bounds)
            NSColor(white: 0.112, alpha: 0.394).setFill()
            bounds.fill()
        } else {
            NSGradient(colors: [NSColor(srgbRed: 0.06, green: 0.16, blue: 0.32, alpha: 1),
                                NSColor(srgbRed: 0.12, green: 0.38, blue: 0.50, alpha: 1),
                                NSColor(srgbRed: 0.23, green: 0.24, blue: 0.45, alpha: 1)])!.draw(in: bounds, angle: 27)
        }
    }
}

// 所有坐标以左上为原点，图标绘制、键盘选择、落点测试共用这一套尺寸。
struct Grid {
    let size: CGSize
    let dx, dy, icon, font, top, bottom, searchY: CGFloat
    init(_ size: CGSize, safeTop: CGFloat) {
        self.size = size
        let w = size.width, h = size.height
        // 以 1800 × 1169 点的原版截图为基准，调整间距时保留整列和标题。
        dx = floor(min(w / 9, h * 0.195))
        dy = floor(h * 179 / 1169)
        icon = floor(min(dx * 0.69, dy * 0.72, 128))
        font = min(13, max(11, round(icon * 0.102)))
        searchY = max(safeTop + 5, round(h * 68 / 1169))
        let firstCenter = max(round(h * 180 / 1169), searchY + 26 + icon/2 + 5)
        top = firstCenter - floor(dy / 2) + 9
        bottom = round(h * 1037 / 1169)
    }
    func folderRect(rows: Int) -> NSRect {
        let height = dy * CGFloat(rows) + 32
        return NSRect(x: (size.width - dx * 7) / 2, y: (size.height - height) / 2 + 3,
                      width: dx * 7, height: height).integral
    }
    func cell(_ i: Int, folderRows: Int = 0) -> NSRect {
        let x = floor((size.width - dx * 7) / 2) - 2 + CGFloat(i % 7) * dx
        let y = (folderRows > 0 ? folderRect(rows: folderRows).minY + 12 : top) + CGFloat(i / 7) * dy
        return NSRect(x: x, y: y, width: dx, height: dy).integral
    }
    func iconRect(_ i: Int, folderRows: Int = 0) -> NSRect {
        let tile = cell(i, folderRows: folderRows)
        return NSRect(x: floor(tile.midX - icon / 2), y: floor(tile.midY) - 9 - floor(icon / 2),
                      width: icon, height: icon)
    }
}

final class Artwork {
    private var cache = [String: NSImage]()
    #if GALLERY
    func configureSample(_ images: [String: NSImage]) { cache = images }
    #endif
    func clear() { cache.removeAll() }
    func image(_ id: String, layout: Layout) -> NSImage {
        if let cached = cache[id] { return cached }
        let image: NSImage
        if let folder = layout.folders[id] {
            let icons = folder.members.prefix(9).map { self.image($0, layout: layout) }
            image = NSImage(size: NSSize(width: 128, height: 128), flipped: true) { rect in
                let frame = rect.insetBy(dx: 12, dy: 12)
                let shape = NSBezierPath(roundedRect: frame, xRadius: 23, yRadius: 23)
                NSColor.white.withAlphaComponent(0.50).setFill()
                shape.fill()
                for (i, icon) in icons.enumerated() {
                    let target = NSRect(x: 24 + 28 * (i % 3), y: 24 + 28 * (i / 3), width: 24, height: 24)
                    icon.draw(in: target, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
                }
                return true
            }
        } else if let url = layout.apps[id]?.url, Catalog.exists(url) {
            image = NSWorkspace.shared.icon(forFile: url.path)
        } else if let app = layout.apps[id], let fallback = LaunchpadImporter.cachedIcon(id, app: app) {
            image = fallback
        } else {
            image = NSImage(systemSymbolName: "questionmark.app.fill", accessibilityDescription: L10n.missingApp.text)!
        }
        cache[id] = image
        return image
    }
}

func label(_ text: String, in rect: NSRect, size: CGFloat, weight: NSFont.Weight = .regular, dim: Bool = false) {
    let style = NSMutableParagraphStyle()
    style.alignment = .center
    style.lineBreakMode = .byTruncatingMiddle
    let shadow = NSShadow()
    shadow.shadowOffset = NSSize(width: 0, height: -1)
    shadow.shadowColor = NSColor.black.withAlphaComponent(0.62)
    shadow.shadowBlurRadius = 3
    let attrs: [NSAttributedString.Key: Any] = [
        .paragraphStyle: style, .font: NSFont.systemFont(ofSize: size, weight: weight),
        .foregroundColor: NSColor.white.withAlphaComponent(dim ? 0.62 : 1), .shadow: shadow
    ]
    (text as NSString).draw(in: rect, withAttributes: attrs)
}

class FlatView: NSView {
    override var isFlipped: Bool { true }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
}

final class SearchBox: NSView {
    let field = NSTextField()
    let clear = NSButton()
    override var isFlipped: Bool { true }
    override init(frame: NSRect) {
        super.init(frame: frame)
        field.isBordered = false
        field.drawsBackground = false
        field.textColor = .white
        field.focusRingType = .none
        field.font = .systemFont(ofSize: 14)
        field.isEditable = true
        field.usesSingleLineMode = true
        field.cell?.isScrollable = true
        addSubview(field)
        clear.isBordered = false
        clear.contentTintColor = .white.withAlphaComponent(0.85)
        addSubview(clear)
        updateLanguage()
    }
    func updateLanguage() {
        clear.image = NSImage(systemSymbolName: "xmark.circle.fill", accessibilityDescription: L10n.clearSearch.text)
        clear.setAccessibilityLabel(L10n.clearSearch.text)
        field.setAccessibilityLabel(L10n.search.text)
        update()
    }
    required init?(coder: NSCoder) { fatalError() }
    func update() {
        clear.isHidden = field.stringValue.isEmpty
        needsDisplay = true
    }
    override func layout() {
        super.layout()
        field.frame = NSRect(x: 26, y: round((bounds.height - 19) / 2), width: bounds.width - 51, height: 20)
        clear.frame = NSRect(x: bounds.width - 25, y: 2, width: 23, height: bounds.height - 4)
    }
    override func mouseDown(with event: NSEvent) { window?.makeFirstResponder(field) }
    override func draw(_ dirtyRect: NSRect) {
        let panel = NSBezierPath(roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), xRadius: 4, yRadius: 4)
        NSColor.white.withAlphaComponent(0.06).setFill()
        panel.fill()
        NSColor.white.withAlphaComponent(0.16).setStroke()
        panel.stroke()
        let empty = field.stringValue.isEmpty
        let hint = L10n.search.text as NSString
        let style: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: 16, weight: .light),
                                                    .foregroundColor: NSColor.white.withAlphaComponent(0.4)]
        let x = empty ? round(bounds.midX - (20 + hint.size(withAttributes: style).width) / 2) : 7
        let y = bounds.midY
        let glass = NSBezierPath(ovalIn: NSRect(x: x, y: y - 6, width: 9.5, height: 9.5))
        glass.move(to: NSPoint(x: x + 8.5, y: y + 2.5))
        glass.line(to: NSPoint(x: x + 12, y: y + 6))
        glass.lineCapStyle = .round
        glass.lineWidth = 1.65
        NSColor.white.setStroke()
        glass.stroke()
        if empty {
            hint.draw(at: NSPoint(x: x + 20, y: y - 10.5), withAttributes: style)
        }
    }
}
