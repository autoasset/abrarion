//
//  File.swift
//
//
//  Created by linhey on 2026/1/19.
//

import Foundation
import Logging
import STColor
import STFilePath
import STJSON
import Stem

public struct HarmonyOSColorMaker: MissionInstance {

    // MARK: - Models

    struct ColorItem: Codable {
        let name: String
        let value: String
    }

    struct ColorResource: Codable {
        let color: [ColorItem]
    }

    // MARK: - Options

    public struct Options {

        /// 当颜色色值为Hex形式时所添加的前缀
        var color_prefix_when_name_is_hex: String
        let inputs: [String]
        let output: STFile
        let output_dark: STFile?

        public init(from json: JSON, variables: VariablesManager) async throws {
            let color_prefix_when_name_is_hex = try await variables.parse(
                json["color_prefix_when_name_is_hex"].stringValue)
            if color_prefix_when_name_is_hex.isEmpty {
                self.color_prefix_when_name_is_hex = "c_"
            } else {
                self.color_prefix_when_name_is_hex = color_prefix_when_name_is_hex
            }
            self.output = try await STFile(variables.parse(json["output"].stringValue))
            if let path = json["output_dark"].string {
                let resolved = try await variables.parse(path)
                guard !resolved.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                    throw StemError(message: "harmonyos_colors: output_dark 不能为空")
                }
                let dark = STFile(resolved)
                let darkPath = dark.url.standardizedFileURL.resolvingSymlinksInPath().pathComponents
                let basePath = output.url.standardizedFileURL.resolvingSymlinksInPath().pathComponents
                guard !darkPath.starts(with: basePath), !basePath.starts(with: darkPath) else {
                    throw StemError(message: "harmonyos_colors: output_dark 和 output 必须指向独立文件")
                }
                self.output_dark = dark
            } else {
                self.output_dark = nil
            }

            if let item = json["inputs"].string {
                self.inputs = [try await variables.parse(item)]
            } else {
                self.inputs = try await variables.parse(
                    json["inputs"].arrayValue.compactMap(\.string))
            }
        }
    }

    // MARK: - Properties

    public var logger: Logger?

    public init() {}

    // MARK: - Evaluate

    public func evaluate(from json: JSON, context: MissionContext) async throws {
        let options = try await Options(from: json, variables: context.variables)
        let records = try await XCColorMaker().records(options.inputs) { value in
            if options.output_dark == nil { return try StemColor(throwing: value) }
            return try Self.parseColor(value)
        }

        // 如果没有颜色，不输出文件
        guard !records.isEmpty else {
            return
        }

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]

        func resource(dark: Bool) throws -> Data {
            let items = records.flatMap { record -> [ColorItem] in
                let color = dark ? (record.dark ?? record.any) : record.any
                let value = color.hexString(options.output_dark == nil ? .digits6 : .auto, prefix: .hashKey).uppercased()
                return record.names.map { name in
                    ColorItem(name: HarmonyOSVariable.parseColor(name: name, option: options), value: value)
                }
            }
            return try encoder.encode(ColorResource(color: items.sorted { $0.name < $1.name }))
        }

        let base = try resource(dark: false)
        try options.output.overlay(with: base)
        guard let output = options.output_dark else { return }
        // overlay 和 delete 都会移除已有路径，只允许替换独立的颜色资源。
        if output.isExists {
            let keys: Set<URLResourceKey> = [.isRegularFileKey, .fileResourceIdentifierKey]
            let existing = try output.url.resourceValues(forKeys: keys)
            let primary = try options.output.url.resourceValues(forKeys: keys)
            guard existing.isRegularFile == true,
                  let id = existing.fileResourceIdentifier, !id.isEqual(primary.fileResourceIdentifier),
                  (try? JSONDecoder().decode(ColorResource.self, from: output.data())) != nil else {
                throw StemError(message: "harmonyos_colors: output_dark 不能覆盖默认资源、源色表或其他文件")
            }
        }
        let dark = try resource(dark: true)
        if dark != base {
            try output.overlay(with: dark)
        } else if output.isExists {
            try output.delete()
        }
    }

    // StemColor 按数值推断位数，前导零会让 RRGGBBAA 或 RRGGBB 被当成更短的格式。
    private static func parseColor(_ value: String) throws -> StemColor {
        var hex = value.trimmingCharacters(in: .whitespacesAndNewlines)
        if hex.hasPrefix("#") { hex.removeFirst() }
        if hex.lowercased().hasPrefix("0x") { hex.removeFirst(2) }
        guard (hex.count == 6 || hex.count == 8), hex.allSatisfy(\.isHexDigit),
              let rgba = UInt32(hex.count == 6 ? hex + "FF" : hex, radix: 16) else {
            return try StemColor(throwing: value)
        }
        func channel(_ shift: Int) -> Double { Double((rgba >> shift) & 0xff) / 255 }
        return StemColor(rgb: .init(red: channel(24), green: channel(16), blue: channel(8)), alpha: channel(0))
    }

}
