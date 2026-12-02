import AppKit

/// Whether the app can draw Liquid Glass where it runs.
enum LiquidGlass {
    /// macOS 26 and later draw Liquid Glass. An app built with Xcode 16 or earlier — the toolchain
    /// that runs on the older systems this app supports — has no such class in its SDK at all, so
    /// there glass stays off and windows keep a frosted material instead.
    static var isAvailable: Bool {
        #if compiler(>=6.2)
        if #available(macOS 26.0, *) { return true }
        #endif
        return false
    }
}

/// What a `GlassView` can be told, whichever surface it ends up drawing.
@MainActor
protocol GlassSurface: AnyObject {
    var view: NSView { get }
    /// `NSGlassEffectView.Style`: 0 is regular, 1 is clear.
    var glassStyle: Int { get set }
    var cornerRadius: CGFloat { get set }
    var contentView: NSView? { get set }
    var isInteractive: Bool { get set }
}

#if compiler(>=6.2)
/// Liquid Glass itself: `NSGlassEffectView`, which the SDK knows from macOS 26 on. Declared only
/// where the SDK has it, so this file also compiles with the toolchains that build on Sonoma.
@available(macOS 26.0, *)
@MainActor
private final class LiquidGlassSurface: NSView, GlassSurface {
    private let effect = NSGlassEffectView(frame: .zero)

    override init(frame: NSRect) {
        super.init(frame: frame)
        effect.autoresizingMask = [.width, .height]
        addSubview(effect)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override func layout() {
        super.layout()
        effect.frame = bounds
    }

    var view: NSView { self }

    var glassStyle: Int {
        get { effect.style == .clear ? 1 : 0 }
        set { effect.style = newValue == 1 ? .clear : .regular }
    }

    var cornerRadius: CGFloat {
        get { effect.cornerRadius }
        set { effect.cornerRadius = newValue }
    }

    var contentView: NSView? {
        get { effect.contentView }
        set { effect.contentView = newValue }
    }

    /// Live lensing under the pointer and on press (macOS 27). Set by name: the macOS 26 SDK
    /// declares the property as beta, and an older system must not see the message at all.
    var isInteractive: Bool {
        get { false }
        set {
            guard #available(macOS 27.0, *), effect.responds(to: NSSelectorFromString("setEffectIsInteractive:")) else { return }
            effect.setValue(newValue, forKey: "effectIsInteractive")
        }
    }
}
#endif

/// The surface behind a window, a floating card or a selection lens.
///
/// On macOS 26 and later this is the system's Liquid Glass. From macOS 14 (Sonoma) on, the same
/// surface is an `NSVisualEffectView` with the closest frost, so the app keeps its translucency
/// without the newer class. Views use this type instead of naming the glass class themselves,
/// which is what lets the app build with an SDK older than 26.
@MainActor
class GlassView: NSView {
    /// Where the surface is used: without glass each place wants its own frost.
    enum Kind {
        /// The sheet behind a whole window.
        case window
        /// A floating card: the command palette, the progress card, a question.
        case card
        /// The selection lens that travels over a glass window.
        case lens
    }

    /// Which of the system's two glass looks to draw.
    enum Style {
        case regular
        case clear
    }

    private let kind: Kind
    private let surface: (any GlassSurface)?
    private var frost: NSVisualEffectView?
    private var cardContent: NSView?

    /// The corner radius of the surface, in points.
    var cornerRadius: CGFloat = 0 {
        didSet { applyCornerRadius() }
    }

    /// The standard glass, or the clearer one.
    var style: Style = .regular {
        didSet { surface?.glassStyle = style == .clear ? 1 : 0 }
    }

    /// Live lensing under the pointer (macOS 27 and later).
    var isInteractive: Bool = false {
        didSet { surface?.isInteractive = isInteractive }
    }

    /// The view drawn inside the glass; on a frost it is simply a subview filling it.
    var contentView: NSView? {
        get { cardContent }
        set {
            cardContent?.removeFromSuperview()
            cardContent = newValue
            guard let newValue else { return }
            if let surface {
                surface.contentView = newValue
            } else {
                newValue.frame = bounds
                newValue.autoresizingMask = [.width, .height]
                addSubview(newValue)
            }
        }
    }

    init(kind: Kind = .card, cornerRadius: CGFloat = 0) {
        self.kind = kind
        var surface: (any GlassSurface)?
        #if compiler(>=6.2)
        if #available(macOS 26.0, *) {
            surface = LiquidGlassSurface(frame: .zero)
        }
        #endif
        self.surface = surface
        super.init(frame: .zero)
        wantsLayer = true
        if let surface {
            surface.view.autoresizingMask = [.width, .height]
            addSubview(surface.view)
        } else {
            let frost = GlassView.makeFrost(kind)
            frost.frame = bounds
            frost.autoresizingMask = [.width, .height]
            addSubview(frost)
            self.frost = frost
        }
        self.cornerRadius = cornerRadius
        // observers do not run for assignments in an initializer
        applyCornerRadius()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        // a card's frost blends with what is behind the window, so the window must be clear;
        // the glass draws itself and leaves the window as its owner made it
        guard frost != nil, kind == .card, let window else { return }
        window.isOpaque = false
        window.backgroundColor = .clear
    }

    private func applyCornerRadius() {
        surface?.cornerRadius = cornerRadius
        // the window's own corners are the system's; a card and a lens round their frost
        guard kind != .window else { return }
        frost?.layer?.cornerRadius = cornerRadius
        frost?.layer?.masksToBounds = cornerRadius > 0
    }

    private static func makeFrost(_ kind: Kind) -> NSVisualEffectView {
        let v = NSVisualEffectView(frame: .zero)
        switch kind {
        case .window:
            // the Translucent window material (Settings › Appearance)
            v.material = .sidebar
            v.blendingMode = .behindWindow
            v.state = .followsWindowActiveState
        case .card:
            v.material = .popover
            v.blendingMode = .behindWindow
            v.state = .active
        case .lens:
            v.material = .selection
            v.blendingMode = .withinWindow
            v.state = .followsWindowActiveState
        }
        v.wantsLayer = true
        return v
    }
}
