import Foundation

func testDownloads(_ dir: URL) throws {
    for mime in [
        "application/pdf", "Application/PDF;charset=utf-8", "application/epub+zip",
        "text/markdown", "application/msword", "application/rtf", "application/vnd.oasis.opendocument.text",
        "application/vnd.openxmlformats-officedocument.wordprocessingml.document"
    ] {
        check("handle \(mime)", BookDownload.handles(mime: mime))
    }
    for mime in ["text/html", "text/plain; charset=utf-8", "application/octet-stream",
                 "application/zip", "application/json", "application/javascript", "application/xhtml+xml", ""] {
        check("skip \(mime)", !BookDownload.handles(mime: mime))
    }
    for (suggestion, mime, expected) in [
        ("雨夜来信", "application/pdf", "雨夜来信.pdf"),
        ("文档.2026.PDF", "application/octet-stream", "文档.2026.PDF"),
        ("花开。风起……完整版.epub", "application/epub+zip", "花开。风起……完整版.epub"),
        ("第一章.txt", "text/plain; charset=utf-8", "第一章.txt"),
        ("中文文章", "text/plain", "中文文章.txt"),
        ("小说1.2.epub", "application/zip", "小说1.2.epub"),
        ("笔记.markdown", "text/plain", "笔记.markdown"),
        ("笔记.markdown", "text/markdown", "笔记.markdown"),
        ("Word文档.doc", "application/rtf", "Word文档.doc"),
        ("书籍下载", "application/epub+zip", "书籍下载.epub")
    ] {
        check(suggestion, try BookDownload.filename(suggested: suggestion, mime: mime) == expected)
    }
    let rejected = [
        "", "file", "../test.pdf", "foo..pdf", ".hidden.pdf", "foo:\\x.pdf", "..%2fx.pdf",
        "test.pdf.command", "test.exe.pdf", "test.pdf.exe", "foo.js.md", "test.sh.txt", "书籍.docx.pdf",
        "abc\u{202e}fdp.txt", "书籍\u{2066}fdp.txt", "test.p\u{200b}df", "a\nb.pdf", "script.php",
        "a．exe.pdf", "file.pdf ", "/folder/file.pdf", "a/b.pdf", "test.html", "test.docm",
        "../test.txt", "a\u{0000}.pdf", String(repeating: "字", count: 90) + ".pdf"
    ]
    for (i, name) in rejected.enumerated() {
        check("reject invalid name \(i)", (try? BookDownload.filename(suggested: name, mime: nil)) == nil)
    }
    for mime in ["text/html", "application/javascript", "application/pdf", "application/x-powershell"] {
        check("reject mismatch \(mime)", (try? BookDownload.filename(suggested: "foo.txt", mime: mime)) == nil)
    }

    // These are inert prefixes and minimal containers for the signature checks.
    // Only valid documents are passed to the book importer.
    func accepts(_ file: URL) -> Bool {
        do { try BookDownload.validate(file); return true } catch { return false }
    }
    func probe(_ name: String, _ data: Data, _ valid: Bool) throws {
        let file = dir.appendingPathComponent(name)
        try data.write(to: file)
        check(name, accepts(file) == valid)
    }
    for (name, sample) in [
        ("version.pdf", "%PDF-1.7\n"), ("example.rtf", #"{\rtf1\ansi Example}"#),
        ("中文.txt", "第一章 海边。"), ("note.markdown", "# Chapter 1\nHello world."),
        ("long.md", String(repeating: "书籍。", count: 25000))
    ] {
        try probe(name, Data(sample.utf8), true)
    }
    try probe("old.doc", Data([0xd0,0xcf,0x11,0xe0,0xa1,0xb1,0x1a,0xe1]), true)
    try probe("utf16.txt", "第二章 夜雨".data(using: .utf16)!, true)
    try probe("gbk.txt", Data([0xd6,0xd0,0xce,0xc4]), true)
    for (name, sample) in [
        ("script.pdf", "#!"), ("script.txt", "#!"), ("inline.md", "<script></script>"),
        ("source.markdown", "const sample ="), ("web.txt", "\u{feff}   <!DOCTYPE html>"),
        ("title.txt", "<html><title>403</title>"), ("login.md", "请先登录"),
        ("response.txt", #"{"error":"test"}"#), ("empty.txt", ""),
        ("article.pdf", "<html>"), ("truncated.docx", "PK\u{3}\u{4}"),
        ("article.doc", "<html>"), ("article.rtf", "<html>"), ("status.txt", "403 Forbidden"),
        ("wrong.txt", "%PDF-1.4"), ("version-error.pdf", "%PDF-error"), ("image.txt", "GIF89a"),
        ("denied.md", "Access denied"), ("gone.md", "链接已失效")
    ] {
        try probe(name, Data(sample.utf8), false)
    }
    try probe("control.txt", Data([0x41,0,0,0x42]), false)
    try probe("binary.txt", Data(UInt8.min...UInt8.max), false)
    try probe("html16.txt", "<html>请完成验证</html>".data(using: .utf16)!, false)
    for name in ["structure.docx","structure.odt"] {
        check("recognize \(name)", accepts(dir.appendingPathComponent(name)))
    }
    let unrelated = try Data(contentsOf: dir.appendingPathComponent("unrelated.zip"))
    for ext in ["epub","odt","docx"] { try probe("unrelated."+ext, unrelated, false) }
    check("reject remote URL", !accepts(URL(string:"https://example.invalid/sample.pdf")!))
    check("reject missing file", !accepts(dir.appendingPathComponent("missing.pdf")))
    check("reject directory", !accepts(dir))
    for (ext,mb) in [("txt",60),("epub",300),("pdf",300)] {
        let file = dir.appendingPathComponent("large."+ext)
        // Sparse truncate sets logical size without generating a huge fixture.
        try Data("%PDF-1.7".utf8).write(to: file)
        let handle = try FileHandle(forWritingTo: file)
        try handle.truncate(atOffset: UInt64(mb*1024*1024+1))
        try handle.close()
        do {
            try BookDownload.validate(file)
            check("oversized \(ext)", false)
        } catch {
            check("size limit \(ext)", error.localizedDescription.contains("\(mb) MB"))
        }
    }
}
