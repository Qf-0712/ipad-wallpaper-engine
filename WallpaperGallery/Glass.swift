import SwiftUI
import UIKit

// MARK: - v6.2 主题：亮色底 + 参考 iOS 18 系统按键（胶囊 / 半透明灰 / 着色蓝 / 红字）
// 颜色都取 iOS 18 系统色：systemBlue #007AFF、systemRed #FF3B30、tertiarySystemFill（半透明灰 12%）、
// secondarySystemFill（按下时 24%）、systemBlue 着色背景 14%、iOS 深色画面的 systemBlue #409CFF。
// 形状：系统按钮全部是胶囊（Capsule），按下时轻微缩小（0.955）+ 颜色加深，松手用弹簧回弹。
// 性能：滚动区域里的按钮 / 面板只用纯色填充，不用实时毛玻璃、阴影或模糊；只有弹窗遮罩（不滚动）才用 ultraThinMaterial。
enum GlassTheme {
    // 文字（iOS label / secondaryLabel）
    static let textPrimary = Color(red: 0.0, green: 0.0, blue: 0.0)
    static let textSecondary = Color(red: 0.235, green: 0.235, blue: 0.263).opacity(0.60)
    static let textTertiary = Color(red: 0.235, green: 0.235, blue: 0.263).opacity(0.38)

    // iOS 系统色（浅色模式）
    static let blue = Color(red: 0.0, green: 0.478, blue: 1.0)          // #007AFF systemBlue
    static let bluePressed = Color(red: 0.0, green: 0.38, blue: 0.88)
    static let blueBright = Color(red: 0.25, green: 0.62, blue: 1.0)    // #409CFF 深色背景上的 systemBlue
    static let red = Color(red: 1.0, green: 0.231, blue: 0.188)         // #FF3B30 systemRed
    static let redPressed = Color(red: 0.82, green: 0.15, blue: 0.12)
    static let green = Color(red: 0.204, green: 0.78, blue: 0.349)      // systemGreen
    static let orange = Color(red: 1.0, green: 0.584, blue: 0.0)        // systemOrange
    static let violet = Color(red: 0.56, green: 0.36, blue: 0.99)
    static let pink = Color(red: 0.99, green: 0.45, blue: 0.74)
    static let cyan = Color(red: 0.10, green: 0.72, blue: 0.88)

    // iOS 系统填充色
    static let grayFill = Color(red: 0.463, green: 0.463, blue: 0.502).opacity(0.12)       // tertiarySystemFill
    static let grayFillPressed = Color(red: 0.463, green: 0.463, blue: 0.502).opacity(0.24) // secondarySystemFill
    static let tintFill = Color(red: 0.0, green: 0.478, blue: 1.0).opacity(0.14)
    static let tintFillPressed = Color(red: 0.0, green: 0.478, blue: 1.0).opacity(0.24)
    static let separator = Color(red: 0.235, green: 0.235, blue: 0.263).opacity(0.26)      // iOS 系统分割线
    static let hairline = Color.black.opacity(0.07)
    static let shadow = Color(red: 0.28, green: 0.38, blue: 0.62)
}

// MARK: - 背景：近白底 + 淡紫粉 / 亮蓝 / 淡青柔光（启动时用 CoreGraphics 画成一张小图，之后只做贴图，零实时模糊）

enum GlassBackdrop {
    static let image: UIImage = render()

    private static func render() -> UIImage {
        let size = CGSize(width: 480, height: 340)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        return UIGraphicsImageRenderer(size: size, format: format).image { ctx in
            let cg = ctx.cgContext
            let space = CGColorSpaceCreateDeviceRGB()

            // 近白底
            UIColor(red: 0.965, green: 0.972, blue: 0.990, alpha: 1).setFill()
            cg.fill(CGRect(origin: .zero, size: size))

            // 各色柔光（径向渐变，边缘自然衰减）
            glow(cg, space: space, center: CGPoint(x: size.width * 0.88, y: size.height * 0.04), radius: size.width * 0.52,
                 color: UIColor(red: 0.56, green: 0.36, blue: 0.99, alpha: 0.30))
            glow(cg, space: space, center: CGPoint(x: size.width * 0.04, y: size.height * 0.98), radius: size.width * 0.46,
                 color: UIColor(red: 0.99, green: 0.45, blue: 0.74, alpha: 0.24))
            glow(cg, space: space, center: CGPoint(x: size.width * 0.92, y: size.height * 0.94), radius: size.width * 0.50,
                 color: UIColor(red: 0.10, green: 0.50, blue: 1.0, alpha: 0.24))
            glow(cg, space: space, center: CGPoint(x: size.width * 0.34, y: size.height * 0.42), radius: size.width * 0.36,
                 color: UIColor(red: 0.10, green: 0.72, blue: 0.88, alpha: 0.16))

            // 顶部白色罩光，让整体更白更亮
            let sheenColors = [
                UIColor(white: 1.0, alpha: 0.55).cgColor,
                UIColor(white: 1.0, alpha: 0.10).cgColor
            ] as CFArray
            if let sheen = CGGradient(colorsSpace: space, colors: sheenColors, locations: [0.0, 1.0]) {
                cg.drawLinearGradient(sheen, start: .zero, end: CGPoint(x: 0, y: size.height), options: [])
            }
        }
    }

    private static func glow(_ cg: CGContext, space: CGColorSpace, center: CGPoint, radius: CGFloat, color: UIColor) {
        let colors = [color.cgColor, color.withAlphaComponent(0).cgColor] as CFArray
        guard let g = CGGradient(colorsSpace: space, colors: colors, locations: [0.0, 1.0]) else { return }
        cg.drawRadialGradient(g, startCenter: center, startRadius: 0, endCenter: center, endRadius: radius, options: [])
    }
}

struct LiquidBackground: View {
    var body: some View {
        Image(uiImage: GlassBackdrop.image)
            .resizable()
            .scaledToFill()
            .ignoresSafeArea()
            .accessibilityHidden(true)
    }
}

// MARK: - 面板：白色半透明底 + 极细描边（静态绘制，无实时模糊 / 阴影，滚动不拖 GPU）

struct LiquidGlass: ViewModifier {
    var cornerRadius: CGFloat = 20
    var tint: Color = GlassTheme.blue
    var strength: Double = 1.0

    func body(content: Content) -> some View {
        content
            .background(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(Color.white.opacity(0.78 + 0.10 * min(max(strength, 0), 1)))
            )
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(
                        LinearGradient(
                            colors: [
                                Color.white.opacity(0.95),
                                tint.opacity(0.10 * strength),
                                Color.black.opacity(0.05)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 1
                    )
            )
    }
}

extension View {
    func liquidGlass(cornerRadius: CGFloat = 20, tint: Color = GlassTheme.blue, strength: Double = 1.0) -> some View {
        modifier(LiquidGlass(cornerRadius: cornerRadius, tint: tint, strength: strength))
    }
}

// MARK: - iOS 18 系统风格按键样式
// .glass          半透明灰胶囊 + 黑字（iOS「灰色」按钮，如控制中心 / 相册工具按钮）
// .tinted         淡蓝胶囊 + 蓝字（iOS「着色」按钮，如选中的筛选项）
// .primary        实心蓝胶囊 + 白字（iOS「填充」主按钮，如「继续」）
// .destructive    实心红胶囊 + 白字（危险操作）
// .overlay        深色画面上的半透明浅色胶囊 + 白字（全屏预览控制栏）
// .overlayActive  深色画面上的蓝色着色胶囊（全屏预览里已打开的开关，如「画面：完整」「轮播」）
// .plain          无底色、纯蓝字（iOS 导航栏右上角的「完成」）
enum GlassButtonKind: Equatable {
    case glass
    case tinted
    case primary
    case destructive
    case overlay
    case overlayActive
    case plain
}

extension GlassButtonKind {
    var foreground: Color {
        switch self {
        case .glass: return GlassTheme.textPrimary
        case .tinted, .plain: return GlassTheme.blue
        case .primary, .destructive, .overlay: return .white
        case .overlayActive: return GlassTheme.blueBright
        }
    }

    var fontSize: CGFloat { self == .plain ? 16.5 : 16 }
    var hPadding: CGFloat { self == .plain ? 6 : 18 }
    var vPadding: CGFloat { self == .plain ? 6 : 11 }
    var hasFill: Bool { self != .plain }

    func fill(pressed: Bool) -> Color {
        switch self {
        case .glass: return pressed ? GlassTheme.grayFillPressed : GlassTheme.grayFill
        case .tinted: return pressed ? GlassTheme.tintFillPressed : GlassTheme.tintFill
        case .primary: return pressed ? GlassTheme.bluePressed : GlassTheme.blue
        case .destructive: return pressed ? GlassTheme.redPressed : GlassTheme.red
        case .overlay: return Color.white.opacity(pressed ? 0.30 : 0.16)
        case .overlayActive: return GlassTheme.blueBright.opacity(pressed ? 0.36 : 0.24)
        case .plain: return .clear
        }
    }

    var strokeColor: Color {
        switch self {
        case .glass: return Color.black.opacity(0.04)
        case .overlay: return Color.white.opacity(0.14)
        case .overlayActive: return GlassTheme.blueBright.opacity(0.38)
        case .tinted, .primary, .destructive, .plain: return .clear
        }
    }
}

/// 胶囊按钮外观（可用于任意 View，例如 PhotosPicker 的 label；不需要按下动画时用它）
struct LiquidGlassCapsule: ViewModifier {
    var kind: GlassButtonKind = .glass

    func body(content: Content) -> some View {
        content
            .font(.system(size: kind.fontSize, weight: .semibold))
            .foregroundStyle(kind.foreground)
            .padding(.horizontal, kind.hPadding)
            .padding(.vertical, kind.vPadding)
            .background {
                if kind.hasFill {
                    Capsule(style: .continuous).fill(kind.fill(pressed: false))
                }
            }
            .overlay {
                if kind.strokeColor != .clear {
                    Capsule(style: .continuous).strokeBorder(kind.strokeColor, lineWidth: 0.8)
                }
            }
            .contentShape(Capsule(style: .continuous))
    }
}

extension View {
    func liquidGlassCapsule(kind: GlassButtonKind = .glass) -> some View {
        modifier(LiquidGlassCapsule(kind: kind))
    }
}

struct LiquidGlassButtonStyle: ButtonStyle {
    var kind: GlassButtonKind = .glass

    init(kind: GlassButtonKind = .glass) {
        self.kind = kind
    }

    // 兼容旧写法：highlighted: true 等同实心蓝主按键
    init(highlighted: Bool) {
        self.kind = highlighted ? .primary : .glass
    }

    func makeBody(configuration: Configuration) -> some View {
        let pressed = configuration.isPressed
        configuration.label
            .font(.system(size: kind.fontSize, weight: .semibold))
            .foregroundStyle(kind.foreground)
            .padding(.horizontal, kind.hPadding)
            .padding(.vertical, kind.vPadding)
            .background {
                if kind.hasFill {
                    Capsule(style: .continuous).fill(kind.fill(pressed: pressed))
                }
            }
            .overlay {
                if kind.strokeColor != .clear {
                    Capsule(style: .continuous).strokeBorder(kind.strokeColor, lineWidth: 0.8)
                }
            }
            .contentShape(Capsule(style: .continuous))
            // iOS 18 的按下反馈：轻微缩小 + 颜色变深，松手弹簧回弹
            .scaleEffect(pressed && kind != .plain ? 0.955 : 1.0)
            .opacity(pressed && kind == .plain ? 0.45 : 1.0)
            .animation(.spring(response: 0.28, dampingFraction: 0.62), value: pressed)
    }
}