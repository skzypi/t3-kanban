import XCTest
@testable import KanbanCore

/// Runs `test/fixtures/columns-cases.json`, the same cases `npm test` runs against `src/columns.js`.
final class ColumnRulesTests: XCTestCase {
    private func rules() throws -> ColumnRules { try ColumnRules.load(from: RepoFixtures.url("src/column-rules.json")) }
    private func cases() throws -> [String: [[String: Any]]] {
        try XCTUnwrap(RepoFixtures.json("test/fixtures/columns-cases.json") as? [String: [[String: Any]]])
    }

    private static func text(_ input: [String: Any]) -> String? {
        if let parts = input["textParts"] as? [[Any]] {
            return parts.map { String(repeating: $0[0] as! String, count: $0[1] as! Int) }.joined()
        }
        return input["text"] as? String
    }

    func testSharedAutoColumnCases() throws {
        let rules = try rules()
        let all = try XCTUnwrap(cases()["autoColumn"])
        XCTAssertGreaterThan(all.count, 20)
        for c in all {
            let input = c["input"] as! [String: Any]
            let state = ThreadState(settled: input["settled"] as! Bool, pendingRequest: input["pendingRequest"] as! Bool,
                                    runStatus: input["runStatus"] as? String, lastAssistantText: Self.text(input))
            XCTAssertEqual(rules.autoColumn(state), c["expected"] as? String, c["name"] as! String)
        }
    }

    func testSharedApplyOverrideCases() throws {
        for c in try XCTUnwrap(cases()["applyOverride"]) {
            let move = (c["override"] as? [String: String]).map { ManualMove(column: $0["column"]!, autoColumnAtMove: $0["autoColumnAtMove"]!, round: $0["round"]) }
            XCTAssertEqual(ColumnRules.applyOverride(auto: c["auto"] as! String, move: move, round: c["round"] as? String), c["expected"] as? String, c["name"] as! String)
        }
    }
}
