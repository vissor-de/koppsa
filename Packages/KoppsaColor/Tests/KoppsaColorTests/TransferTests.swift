import Testing
@testable import KoppsaColor

@Suite struct TransferTests {
    @Test(arguments: [0.0, 0.04045, 0.5, 1.0, -0.5])
    func roundTrip(_ c: Double) {
        let linear = Transfer.toLinear(c)
        let back = Transfer.toEncoded(linear)
        #expect(abs(back - c) < 1e-12)
    }

    @Test func negativeKeepsSign() {
        #expect(Transfer.toLinear(-0.5) < 0)
        #expect(Transfer.toLinear(-0.5) == -Transfer.toLinear(0.5))
        #expect(Transfer.toEncoded(-0.2) < 0)
        #expect(Transfer.toEncoded(-0.2) == -Transfer.toEncoded(0.2))
    }
}
