import Foundation

@MainActor
protocol TokenVault {
    func read() throws -> Tokens?
    func save(_ tokens: Tokens) throws
    func clear() throws
}
