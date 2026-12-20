import SwiftUI
import UIKit

enum FieldStyle {
    static let canvas = adaptive(light: 0xF4F5EF, dark: 0x101613)
    static let surface = adaptive(light: 0xFFFFFF, dark: 0x1B2520)
    static let inset = adaptive(light: 0xE8EFE8, dark: 0x26372F)
    static let line = adaptive(light: 0xD8E1D8, dark: 0x35443D)
    static let accent = adaptive(light: 0x166044, dark: 0xA9DFC0)
    static let emergency = adaptive(light: 0x9C2F27, dark: 0xFFB4AA)
    static let ochre = adaptive(light: 0x87531F, dark: 0xE8BE86)
    static let forest = Color(red: 0.062, green: 0.181, blue: 0.137)
    static let mint = Color(red: 0.790, green: 0.920, blue: 0.690)
    static let pale = Color(red: 0.831, green: 0.894, blue: 0.846)

    private static func adaptive(light: UInt32, dark: UInt32) -> Color {
        Color(uiColor: UIColor { traits in
            let value = traits.userInterfaceStyle == .dark ? dark : light
            return UIColor(
                red: CGFloat((value >> 16) & 255) / 255,
                green: CGFloat((value >> 8) & 255) / 255,
                blue: CGFloat(value & 255) / 255,
                alpha: 1
            )
        })
    }

    static func categoryIcon(_ id: String) -> String {
        switch id {
        case "communication", "radio": "antenna.radiowaves.left.and.right"
        case "disasters", "weather", "earth-processes": "cloud.bolt.rain"
        case "first-aid": "cross.case"
        case "hygiene", "water-environment": "drop"
        case "preparedness": "backpack"
        case "safety": "shield"
        case "survival", "navigation", "shelter-gear": "location.north.circle"
        case Article.readingCategoryID: "book.closed"
        default: "book"
        }
    }

    static func categoryTint(_ id: String) -> Color {
        switch id {
        case "first-aid", "safety": emergency
        case "preparedness", Article.readingCategoryID: ochre
        default: accent
        }
    }
}

extension View {
    func fieldPanel(radius: CGFloat = 18) -> some View {
        background(FieldStyle.surface, in: .rect(cornerRadius: radius))
            .overlay {
                RoundedRectangle(cornerRadius: radius)
                    .strokeBorder(FieldStyle.line, lineWidth: 1)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
    }

    func fieldPage(maxWidth: CGFloat = 746) -> some View {
        frame(maxWidth: maxWidth, alignment: .leading)
            .padding(.horizontal, 20)
            .padding(.top, 12)
            .padding(.bottom, 28)
            .frame(maxWidth: .infinity)
    }
}

struct FieldHeading: View {
    let title: String
    var detail: String? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title)
                .font(.system(.title3, design: .serif).weight(.semibold))
                .accessibilityAddTraits(.isHeader)
            if let detail {
                Text(detail)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct FieldGlyph: View {
    let name: String
    var tint: Color = FieldStyle.accent

    var body: some View {
        Image(systemName: name)
            .font(.system(size: 18, weight: .semibold))
            .foregroundStyle(tint)
            .frame(width: 44, height: 44)
            .background(tint.opacity(0.13), in: .rect(cornerRadius: 12))
            .accessibilityHidden(true)
    }
}

struct FieldRow: View {
    let title: String
    var detail: String? = nil
    let symbol: String
    var tint: Color = FieldStyle.accent
    var trailing: String? = "chevron.forward"

    var body: some View {
        HStack(spacing: 13) {
            FieldGlyph(name: symbol, tint: tint)
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(.primary)
                if let detail {
                    Text(detail)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
            if let trailing {
                Image(systemName: trailing)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
            }
        }
        .padding(14)
        .contentShape(Rectangle())
    }
}

struct FieldHero<Actions: View>: View {
    let title: String
    let detail: String
    let status: String
    let symbol: String
    @ViewBuilder var actions: Actions

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Label(status, systemImage: symbol)
                .font(.caption.weight(.semibold))
                .foregroundStyle(FieldStyle.mint)
            Text(title)
                .font(.system(.largeTitle, design: .serif).weight(.semibold))
                .foregroundStyle(.white)
                .accessibilityAddTraits(.isHeader)
            Text(detail)
                .font(.subheadline)
                .foregroundStyle(FieldStyle.pale)
                .fixedSize(horizontal: false, vertical: true)
            actions
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(22)
        .background {
            ZStack {
                FieldStyle.forest
                Canvas { context, size in
                    for index in 0..<8 {
                        let radius = CGFloat(42 + index * 20)
                        let contour = CGRect(
                            x: size.width - radius - 8,
                            y: -radius + 21,
                            width: radius * 2.2,
                            height: radius * 1.6
                        )
                        context.stroke(Path(ellipseIn: contour), with: .color(FieldStyle.mint.opacity(0.13)), lineWidth: 1)
                    }
                }
                .accessibilityHidden(true)
            }
        }
        .clipShape(.rect(cornerRadius: 26))
    }
}
