import Foundation

/// Totali di sempre: quanto hai rivisto e quanto spazio hai recuperato.
public struct Totali: Codable, Equatable, Sendable {
    public var viste = 0
    public var foto = 0
    public var video = 0
    public var byte: Int64 = 0
    public var compressi: Int64 = 0
    public init() {}
    public var liberati: Int64 { byte + compressi }
}
