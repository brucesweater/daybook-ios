import UIKit
import XCTest
@testable import Daybook

/// The colour tokens are the contract with the website: same values in both products, and the text colours were
/// chosen to pass WCAG AA. This reads them back out of the asset catalog, in both appearances.
final class DesignTokenTests: XCTestCase {
    private struct RGB: Equatable, CustomStringConvertible {
        let red: Int, green: Int, blue: Int, alpha: Double

        init(_ hex: Int, alpha: Double = 1) {
            red = hex >> 16 & 0xFF
            green = hex >> 8 & 0xFF
            blue = hex & 0xFF
            self.alpha = alpha
        }

        init(_ color: UIColor) {
            var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
            color.getRed(&r, green: &g, blue: &b, alpha: &a)
            red = Int((r * 255).rounded())
            green = Int((g * 255).rounded())
            blue = Int((b * 255).rounded())
            alpha = (Double(a) * 100).rounded() / 100
        }

        /// WCAG relative luminance.
        var luminance: Double {
            func linear(_ channel: Int) -> Double {
                let value = Double(channel) / 255
                return value <= 0.039_28 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
            }
            return 0.2126 * linear(red) + 0.7152 * linear(green) + 0.0722 * linear(blue)
        }

        func contrast(with other: RGB) -> Double {
            let lighter = max(luminance, other.luminance), darker = min(luminance, other.luminance)
            return (lighter + 0.05) / (darker + 0.05)
        }

        var description: String { "#\(String(format: "%02X%02X%02X", red, green, blue)) at \(alpha)" }
    }

    private func token(_ name: String, _ style: UIUserInterfaceStyle) throws -> RGB {
        let traits = UITraitCollection(userInterfaceStyle: style)
        let color = try XCTUnwrap(UIColor(named: name, in: Bundle(for: DaybookStore.self), compatibleWith: traits), name)
        return RGB(color.resolvedColor(with: traits))
    }

    func testTokensMatchTheSpec() throws {
        let table: [(name: String, light: RGB, dark: RGB)] = [
            ("AccentFill", RGB(0xE0281D), RGB(0xE0281D)),
            ("AccentColor", RGB(0xE0281D), RGB(0xFF6259)),
            ("Label2", RGB(0x6E6E73), RGB(0x98989D)),
            ("Label3", RGB(0x8E8E93), RGB(0x7C7C80)),
            ("Hairline", RGB(0x000000, alpha: 0.08), RGB(0xFFFFFF, alpha: 0.10)),
            ("AgeWarm", RGB(0xB25F00), RGB(0xFFB340)),
            ("AgeOld", RGB(0xD70015), RGB(0xFF6961)),
        ]
        for row in table {
            XCTAssertEqual(try token(row.name, .light), row.light, row.name)
            XCTAssertEqual(try token(row.name, .dark), row.dark, row.name)
        }
    }

    func testTextTokensPassAA() throws {
        let white = RGB(0xFFFFFF), black = RGB(0x000000)
        for name in ["AccentColor", "Label2", "AgeWarm", "AgeOld"] {
            XCTAssertGreaterThanOrEqual(try token(name, .light).contrast(with: white), 4.5, "\(name) on white")
            XCTAssertGreaterThanOrEqual(try token(name, .dark).contrast(with: black), 4.5, "\(name) on black")
        }
        // White text and icons sit on the accent fill.
        XCTAssertGreaterThanOrEqual(try token("AccentFill", .light).contrast(with: white), 4.5)
        // The quiet tier, only for placeholders and the empty circle's stroke (adjacent-month days are label-2). The spec
        // fixes this value and it sits under 4.5 on white, so it's held to the 3:1 that interface graphics need.
        XCTAssertGreaterThanOrEqual(try token("Label3", .light).contrast(with: white), 3)
        XCTAssertGreaterThanOrEqual(try token("Label3", .dark).contrast(with: black), 3)
    }
}
