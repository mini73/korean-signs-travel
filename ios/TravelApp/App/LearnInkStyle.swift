import SwiftUI
import CoreText
import TravelInfrastructure

// Presentation tokens from ink-layer-harmony-v2; learning and storage stay in Core.
enum LearnInk {
    static let ink = Color(red: 0.149, green: 0.173, blue: 0.188)
    static let foreground = Color(uiColor: UIColor { $0.userInterfaceStyle == .dark
        ? UIColor(red: 0.973, green: 0.953, blue: 0.910, alpha: 1)
        : UIColor(red: 0.149, green: 0.173, blue: 0.188, alpha: 1) })
    static let paper = Color(red: 0.973, green: 0.953, blue: 0.910)
    static let again = Color(red: 1, green: 0.580, blue: 0.580)
    static let known = Color(red: 0.541, green: 0.941, blue: 0.682)
    static let veil = LinearGradient(colors: [Color(red:0.169,green:0.188,blue:0.2).opacity(0.91),Color(red:0.110,green:0.129,blue:0.145).opacity(0.89)], startPoint:.topLeading,endPoint:.bottomTrailing)
    static let tile = LinearGradient(colors: [Color(red:0.204,green:0.231,blue:0.243).opacity(0.93),Color(red:0.141,green:0.169,blue:0.184).opacity(0.95)],startPoint:.topLeading,endPoint:.bottomTrailing)
    static let sheet = LinearGradient(colors:[Color(red:0.980,green:0.969,blue:0.933),Color(red:0.906,green:0.925,blue:0.875)],startPoint:.topLeading,endPoint:.bottomTrailing)
    static func title(_ size:CGFloat = 30) -> Font { .custom("SongMyung-Regular",size:size,relativeTo:.title) }
    static func body(_ size:CGFloat = 16) -> Font { .custom("GothicA1-Regular",size:size,relativeTo:.body) }
    static func strong(_ size:CGFloat = 16) -> Font { .custom("GothicA1-Bold",size:size,relativeTo:.headline) }
    static let registerFonts: Void = {
        for name in ["SongMyung-Regular", "BlackHanSans-Regular", "GothicA1-Regular", "GothicA1-Medium", "GothicA1-Bold", "GothicA1-ExtraBold"] {
            if let url=Bundle.main.url(forResource:name,withExtension:"ttf") { CTFontManagerRegisterFontsForURL(url as CFURL,.process,nil) }
        }
    }()
}

struct LearnLandscape: View {
    @Environment(\.landscapeMode) private var mode
    private var name: String { "ink-" + mode.rawValue }
    var body: some View {
        GeometryReader { proxy in
            Image(uiImage: UIImage(named: name+"@3x.png", in: .main, compatibleWith: nil) ?? UIImage()).resizable().scaledToFill()
                .frame(width:proxy.size.width,height:proxy.size.height,alignment:.top).clipped()
        }.ignoresSafeArea().accessibilityHidden(true).allowsHitTesting(false)
    }
}

private struct LandscapeModeKey: EnvironmentKey { static let defaultValue = BackgroundMode.day }
extension EnvironmentValues {
    var landscapeMode: BackgroundMode {
        get { self[LandscapeModeKey.self] }
        set { self[LandscapeModeKey.self] = newValue }
    }
}

// Child-owned operations must finish before the common navigation can replace their view.
struct HarmonyNavigationBlocked: PreferenceKey {
    static let defaultValue = false
    static func reduce(value: inout Bool, nextValue: () -> Bool) { value = value || nextValue() }
}

struct LearnActionStyle: ButtonStyle {
    var primary = true
    var subtle = false
    @Environment(\.isEnabled) private var enabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(LearnInk.strong()).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, minHeight: 48)
            .padding(.horizontal, 10)
            .foregroundStyle(primary ? LearnInk.ink : LearnInk.paper)
            .background(subtle ? Color.white.opacity(primary ? 0.45 : 0.07) : (primary ? LearnInk.paper : LearnInk.ink), in: RoundedRectangle(cornerRadius: 22))
            .overlay(RoundedRectangle(cornerRadius:22).stroke(subtle ? LearnInk.foreground.opacity(primary ? 0.16 : 0.19) : primary ? Color.clear:LearnInk.paper.opacity(0.25),lineWidth:1))
            .opacity(enabled ? (configuration.isPressed ? 0.75 : 1) : 0.5)
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.98:1)
            .animation(reduceMotion ? nil:.easeOut(duration:0.18),value:configuration.isPressed)
    }
}
