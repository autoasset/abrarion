import Foundation
import STJSON
import XCTest

@testable import Features

final class HarmonyOSColorMakerTests: XCTestCase {
    private let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    private var input: URL { root.appendingPathComponent("colors.json") }
    private var base: URL { root.appendingPathComponent("base/element/color.json") }
    private var dark: URL { root.appendingPathComponent("dark/element/color.json") }

    override func setUpWithError() throws {
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try FileManager.default.removeItem(at: root)
    }

    private func generate(_ colors: String, outputDark: URL? = nil) async throws {
        try Data(colors.utf8).write(to: input)
        var options = ["inputs": input.path, "output": base.path, "color_prefix_when_name_is_hex": "hex_"]
        options["output_dark"] = outputDark?.path
        let json = try JSON(JSONEncoder().encode(options))
        try await HarmonyOSColorMaker().evaluate(from: json, context: MissionContext(shell: .init()))
    }

    private func colors(at url: URL) throws -> [String] {
        let resource = try JSONDecoder().decode(HarmonyOSColorMaker.ColorResource.self, from: Data(contentsOf: url))
        return resource.color.map { "\($0.name)=\($0.value)" }
    }

    func testDarkOutputPreservesBaseNamesAndFallsBackToAny() async throws {
        let source = """
        [
            {"names":["surface","FFFFFF"],"any":"#ffffff","dark":"#1a1a1a"},
            {"names":["accent"],"any":"#123456"}
        ]
        """
        try await generate(source)
        XCTAssertFalse(FileManager.default.fileExists(atPath: dark.path))
        let original = try Data(contentsOf: base)
        try await generate(source, outputDark: dark)
        XCTAssertEqual(try Data(contentsOf: base), original)
        XCTAssertEqual(try colors(at: base), ["accent=#123456", "hex_FFFFFF=#FFFFFF", "surface=#FFFFFF"])
        XCTAssertEqual(try colors(at: dark), ["accent=#123456", "hex_FFFFFF=#1A1A1A", "surface=#1A1A1A"])
    }

    func testIdenticalColorsClearPreviousDarkOutput() async throws {
        try await generate(##"[{"any":"#ffffff","dark":"#000000"}]"##, outputDark: dark)
        XCTAssertTrue(FileManager.default.fileExists(atPath: dark.path))
        try await generate(##"[{"any":"#ffffff","dark":"#FFFFFF"}]"##, outputDark: dark)
        XCTAssertFalse(FileManager.default.fileExists(atPath: dark.path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: base.path))
    }

    func testAlphaOnlyDifferenceUsesHarmonyARGB() async throws {
        let source = """
        [
            {"names":["overlay"],"any":"#112233","dark":"#11223380"},
            {"names":["shadow"],"any":"#000000","dark":"#00000080"},
            {"names":["clear"],"any":"#000080","dark":"#00000000"}
        ]
        """
        try await generate(source, outputDark: dark)
        XCTAssertEqual(try colors(at: base), ["clear=#000080", "overlay=#112233", "shadow=#000000"])
        XCTAssertEqual(try colors(at: dark), ["clear=#00000000", "overlay=#80112233", "shadow=#80000000"])
    }

    func testRejectsConflictingOutputs() async throws {
        let source = ##"[{"any":"#ffffff"}]"##
        for path in [base, base.deletingLastPathComponent(), input, root] {
            do {
                try await generate(source, outputDark: path)
                XCTFail("Expected conflicting path to fail: \(path)")
            } catch {
                XCTAssertEqual(try Data(contentsOf: input), Data(source.utf8))
            }
        }
    }
}
