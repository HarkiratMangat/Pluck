import Foundation

/// A Word document: a zip with a few files in it. macOS can write one too, but leaves the tables out.
public enum WordFile {
    public static func data(_ parts: [Part]) -> Data {
        let body = parts.map(written).joined()
        let page = #"<w:sectPr><w:pgSz w:w="12240" w:h="15840"/><w:pgMar w:top="1440" w:right="1440" w:bottom="1440" w:left="1440" w:header="720" w:footer="720" w:gutter="0"/></w:sectPr>"#
        let head = #"<?xml version="1.0" encoding="UTF-8" standalone="yes"?>"# + "\n"
        return zip([
            ("[Content_Types].xml", head + #"<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types"><Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/><Default Extension="xml" ContentType="application/xml"/><Override PartName="/word/document.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"/><Override PartName="/word/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.styles+xml"/></Types>"#),
            ("_rels/.rels", head + #"<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="word/document.xml"/></Relationships>"#),
            ("word/_rels/document.xml.rels", head + #"<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles" Target="styles.xml"/></Relationships>"#),
            ("word/styles.xml", head + #"<w:styles xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main"><w:docDefaults><w:rPrDefault><w:rPr><w:rFonts w:ascii="Calibri" w:hAnsi="Calibri" w:cs="Calibri"/><w:sz w:val="22"/></w:rPr></w:rPrDefault><w:pPrDefault><w:pPr><w:spacing w:after="120" w:line="264" w:lineRule="auto"/></w:pPr></w:pPrDefault></w:docDefaults><w:style w:type="paragraph" w:default="1" w:styleId="Normal"><w:name w:val="Normal"/></w:style></w:styles>"#),
            ("word/document.xml", head + #"<w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main"><w:body>"# + body + page + "</w:body></w:document>"),
        ])
    }

    private static let mono = #"<w:rFonts w:ascii="Menlo" w:hAnsi="Menlo" w:cs="Menlo"/><w:sz w:val="18"/>"#

    private static func written(_ part: Part) -> String {
        switch part {
        case .text(let t): return t.components(separatedBy: "\n\n").map { paragraph($0) }.joined()
        case .code(let t, _), .formula(let t): return paragraph(t, mono)
        case .table(let rows):
            let edge = ["top", "left", "bottom", "right", "insideH", "insideV"].map { "<w:\($0) w:val=\"single\" w:sz=\"4\" w:space=\"0\" w:color=\"BFBFBF\"/>" }.joined(), n = rows.map(\.count).max() ?? 1, width = 9360 / max(1, n)
            let cells = rows.enumerated().map { i, row in
                "<w:tr>" + (i == 0 ? "<w:trPr><w:tblHeader/></w:trPr>" : "") + row.map { "<w:tc><w:tcPr><w:tcW w:w=\"\(width)\" w:type=\"dxa\"/></w:tcPr>\(paragraph($0, i == 0 ? "<w:b/>" : "", #"<w:spacing w:before="40" w:after="40"/>"#))</w:tc>" }.joined() + "</w:tr>"
            }.joined()
            // A table right at the end, or before another one, needs something after it.
            return "<w:tbl><w:tblPr><w:tblW w:w=\"9360\" w:type=\"dxa\"/><w:tblBorders>\(edge)</w:tblBorders></w:tblPr><w:tblGrid>\(String(repeating: "<w:gridCol w:w=\"\(width)\"/>", count: n))</w:tblGrid>\(cells)</w:tbl><w:p/>"
        }
    }
    private static func paragraph(_ text: String, _ look: String = "", _ room: String = "") -> String {
        let isLeftwards = Bidi.appears(in: text), setting = (isLeftwards ? "<w:bidi/>" : "") + room
        let lines = text.components(separatedBy: "\n").map { "<w:t xml:space=\"preserve\">\(safe($0))</w:t>" }.joined(separator: "<w:br/>")
        return "<w:p>" + (setting.isEmpty ? "" : "<w:pPr>\(setting)</w:pPr>") + "<w:r>" + (look.isEmpty && !isLeftwards ? "" : "<w:rPr>\(look)\(isLeftwards ? "<w:rtl/>" : "")</w:rPr>") + lines + "</w:r></w:p>"
    }
    /// XML allows no control characters at all.
    private static func safe(_ s: String) -> String { String(String.UnicodeScalarView(s.unicodeScalars.filter { $0 == "\t" || $0.value >= 32 && $0.value != 0xFFFE && $0.value != 0xFFFF })).forHTML(keepsLines: true) }

    // MARK: The zip, nothing in it packed

    private static func zip(_ files: [(name: String, text: String)]) -> Data {
        var out = Data(), list = Data()
        func put(_ d: inout Data, _ values: (UInt32, Int)...) { for (v, size) in values { for k in 0..<size { d.append(UInt8(truncatingIfNeeded: v >> (8 * UInt32(k)))) } } }
        for f in files {
            let name = Data(f.name.utf8), body = Data(f.text.utf8), sum = crc(body), at = UInt32(out.count), size = UInt32(body.count), length = UInt32(name.count)
            // 1980-01-01, the first day a zip knows: when it was captured is nobody's business.
            put(&out, (0x0403_4B50, 4), (20, 2), (0x0800, 2), (0, 2), (0, 2), (0x21, 2), (sum, 4), (size, 4), (size, 4), (length, 2), (0, 2))
            out += name + body
            put(&list, (0x0201_4B50, 4), (20, 2), (20, 2), (0x0800, 2), (0, 2), (0, 2), (0x21, 2), (sum, 4), (size, 4), (size, 4), (length, 2), (0, 2), (0, 2), (0, 2), (0, 2), (0, 4), (at, 4))
            list += name
        }
        let start = UInt32(out.count), n = UInt32(files.count)
        out += list
        put(&out, (0x0605_4B50, 4), (0, 2), (0, 2), (n, 2), (n, 2), (UInt32(list.count), 4), (start, 4), (0, 2))
        return out
    }
    private static let steps: [UInt32] = (0..<256).map { i in (0..<8).reduce(UInt32(i)) { c, _ in c & 1 == 1 ? 0xEDB8_8320 ^ (c >> 1) : c >> 1 } }
    private static func crc(_ d: Data) -> UInt32 { ~d.reduce(~UInt32(0)) { steps[Int(($0 ^ UInt32($1)) & 255)] ^ ($0 >> 8) } }
}
