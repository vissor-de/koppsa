import Foundation
import KoppsaColor
import Testing
@testable import KoppsaTokens

/// Audit 1, S3: a colour holding NaN or infinity exports as numbers (read as 0, then mapped), never "nan" or "inf"
/// and never a trap.
@Suite struct AuditNaNExportTests {
    @Test(arguments: [Double.nan, .infinity, -.infinity])
    func everyColourFormatWritesNumbers(_ v: Double) {
        let colours = [OKLCH(L: v, C: 0.1, h: 30), OKLCH(L: 0.6, C: v, h: v), OKLCH(L: v, C: v, h: v)]
        for c in colours {
            let written = [NumberFormat.oklch(c), NumberFormat.hex(c), NumberFormat.displayP3(c),
                           DTCGExporter.colourObject(c), NumberFormat.fixed(v, 2)]
            for text in written {
                #expect(!text.lowercased().contains("nan") && !text.lowercased().contains("inf"), "\(text)")
            }
            #expect(NumberFormat.hex(c).count == 7)
        }
        #expect(NumberFormat.fixed(v, 2) == "0.00")
    }
}
