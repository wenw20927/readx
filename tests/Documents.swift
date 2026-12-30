import Foundation
import JavaScriptCore

// Two text pages using a standard PDF font name. No font bytes or metadata.
private func pdfSample() -> Data {
    func stream(_ text: String) -> String {
        let content = "BT /F1 14 Tf 20 100 Td (\(text)) Tj ET\n"
        return "<< /Length \(content.utf8.count) >>\nstream\n\(content)endstream"
    }
    func page(_ ref: Int) -> String {
        "<< /Type /Page /Parent 2 0 R /MediaBox [0 0 400 200] /Resources << /Font << /F1 3 0 R >> >> /Contents \(ref) 0 R >>"
    }
    let objects = [
        "<< /Type /Catalog /Pages 2 0 R >>",
        "<< /Type /Pages /Count 2 /Kids [4 0 R 6 0 R] >>",
        "<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>",
        page(5), stream("Chapter 1. Rain"), page(7), stream("Chapter 2. Harbor")
    ]
    var pdf = "%PDF-1.4\n"
    var xref = "xref\n0 \(objects.count+1)\n0000000000 65535 f \n"
    for (i, obj) in objects.enumerated() {
        xref += String(format: "%010d 00000 n \n", pdf.utf8.count)
        pdf += "\(i+1) 0 obj\n\(obj)\nendobj\n"
    }
    let offset = pdf.utf8.count
    pdf += xref + "trailer\n<< /Size \(objects.count+1) /Root 1 0 R >>\nstartxref\n\(offset)\n%%EOF\n"
    return Data(pdf.utf8)
}

// Decode only the embedded book's data. Never execute the sample page.
private func epubSample() throws -> Data {
    let html = try String(contentsOfFile: "Sample.html", encoding: .utf8)
    guard let prefix = html.range(of: "attach('epub','"),
          let encoded = html[prefix.upperBound...].split(separator: "'", maxSplits: 1).first,
          let bytes = Data(base64Encoded: String(encoded)) else {throw Problem("Sample EPUB unavailable")}
    return bytes
}

func testDocuments(_ dir: URL) throws {
    func read(_ url: URL, cancelled: Bool = false) throws -> Dict {
        try Importer.read(url, progress: {_ in}, cancelled: {cancelled})
    }
    let pdf = dir.appendingPathComponent("pages.pdf")
    try pdfSample().write(to: pdf)
    try BookDownload.validate(pdf)
    let result = try read(pdf)
    check("PDF pages", result["pages"] as? [String] == ["Chapter 1. Rain","Chapter 2. Harbor"])
    check("PDF native text", result["ocr"] as? Int == 0 && result["missed"] as? Int == 0)
    check("page numbers trigger OCR", Importer.needsOCR("— 12 —"))
    check("garbled text triggers OCR", Importer.needsOCR("a\u{fffd}\u{fffd}"))
    check("chapter heading skips OCR", !Importer.needsOCR("第十二章 码头"))

    let epub = dir.appendingPathComponent("sample.epub")
    let bytes = try epubSample()
    try bytes.write(to: epub)
    try BookDownload.validate(epub)
    let book = try read(epub)
    check("EPUB title", book["title"] as? String == "雨夜来信")
    let body = book["body"] as? String ?? ""
    check("EPUB first chapter", body.hasPrefix("## 第一章 雨夜"))
    check("EPUB second chapter", body.contains("## 第二章 码头"))
    check("EPUB inline text", body.contains("白色钟楼"))
    let truncated = dir.appendingPathComponent("incomplete.epub")
    try bytes.prefix(70).write(to: truncated)
    check("reject truncated EPUB", (try? read(truncated)) == nil)
    for url in [pdf,epub] {
        check("cancel \(url.pathExtension)", (try? read(url,cancelled:true)) == nil)
    }

    let md = dir.appendingPathComponent("notes.md")
    let sample = "## 第十二章 灯塔\n夜里 🌙 Light 亮起。"
    try Data(sample.utf8).write(to: md)
    let notes = try read(md)
    check("Markdown text", notes["body"] as? String == sample && notes["kind"] as? String == "plain")
    check("UTF-16", Importer.text(sample.data(using:.utf16)!) == sample)
    check("GB18030", Importer.text(Data([0xd6,0xd0,0xce,0xc4])) == "中文")
    check("public article path", Article.address("https://mp.weixin.qq.com/s/sample") != nil)
    check("reject arbitrary article host", Article.address("https://example.invalid/s/sample") == nil)

    // Run the actual chapter and search logic without a browser, Node or a DOM.
    guard let js = JSContext() else {throw Problem("Cannot initialize JavaScriptCore")}
    js.setObject(book, forKeyedSubscript:"book" as NSString)
    js.setObject(notes, forKeyedSubscript:"notes" as NSString)
    js.setObject(result, forKeyedSubscript:"pdf" as NSString)
    for path in ["Web/text.js","tests/Text.js"] {
        js.evaluateScript(try String(contentsOfFile:path,encoding:.utf8))
        if let error = js.exception {throw Problem(path + " " + (error.toString() ?? "script error"))}
    }
    guard let names = js.objectForKeyedSubscript("passed")?.toArray() as? [String],names.count>=10 else {
        throw Problem("JavaScript test results missing")
    }
    for name in names {check(name,true)}
}
