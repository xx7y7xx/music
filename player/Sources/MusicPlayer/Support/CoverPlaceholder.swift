import SwiftUI

/// 封面占位图：按名字取稳定色相的渐变 + 首字母。
/// M4 接入真实封面（内嵌 / 目录 jpg）后，它只在「无封面」时作为占位保留。
struct CoverPlaceholder: View {
    let seed: String
    let label: String?
    var cornerRadius: CGFloat = 8

    private var hue: Double { coverHue(for: seed) }

    var body: some View {
        GeometryReader { geo in
            let side = min(geo.size.width, geo.size.height)
            ZStack(alignment: .bottomLeading) {
                LinearGradient(
                    colors: [
                        Color(hue: hue, saturation: 0.62, brightness: 0.62),
                        Color(hue: (hue + 0.10).truncatingRemainder(dividingBy: 1), saturation: 0.55, brightness: 0.24)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                if let label, !label.isEmpty {
                    Text(label)
                        .font(.system(size: side * 0.42, weight: .heavy, design: .rounded))
                        .foregroundStyle(.white.opacity(0.30))
                        .padding(.leading, side * 0.07)
                        .padding(.bottom, side * 0.01)
                }
            }
        }
        .aspectRatio(1, contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius))
        .overlay(RoundedRectangle(cornerRadius: cornerRadius).strokeBorder(Color.white.opacity(0.08)))
    }
}

/// 由名字算出的稳定色相（0..<1），占位封面与沉浸页占位背景共用。
func coverHue(for seed: String) -> Double {
    var hash: UInt64 = 1469598103934665603
    for byte in seed.utf8 {
        hash ^= UInt64(byte)
        hash = hash &* 1099511628211
    }
    return Double(hash % 360) / 360.0
}
