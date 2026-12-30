import Foundation
import AppKit
import Vision
import PDFKit

struct Problem:LocalizedError {
    let errorDescription:String?
    init(_ message:String){errorDescription=message}
}
enum Importer {
    static let supportedExtensions:[String]=["pdf","txt","md","markdown","html","htm","docx","doc","rtf","odt","epub"]
    private static let documentTypes:[String:NSAttributedString.DocumentType]=[
        "docx":.officeOpenXML, "doc":.docFormat, "rtf":.rtf, "odt":.openDocument
    ]

    // Pass bytes to a specific document reader, never the URL or a WebKit
    // importer. Keep the visible string only, discarding objects and links.
    private static func documentText(_ data:Data, format:NSAttributedString.DocumentType,
                                     cancelled:()->Bool) throws -> String {
        let error=Problem("无法读取这份文档。请检查是否加密或损坏，也可以另存为 DOCX 或纯文本后导入。")
        let type:NSAttributedString.DocumentType
        if (format == .docFormat || format == .rtf) && data.starts(with:Data(#"{\rtf"#.utf8)) {
            type = .rtf // Some editors save RTF documents using a .doc extension.
        } else if format == .docFormat && data.starts(with:[0xD0,0xCF,0x11,0xE0,0xA1,0xB1,0x1A,0xE1]) {
            type = .docFormat
        } else if (format == .officeOpenXML || format == .openDocument) && data.starts(with:[0x50,0x4B,0x03,0x04]) {
            type = format
        } else {throw error}
        guard let rich=try? NSAttributedString(data:data,options:[.documentType:type],documentAttributes:nil) else {throw error}
        if cancelled() {throw Problem("已取消导入")}
        let source=rich.string as NSString
        var body="", offset=0
        while offset<source.length {
            if cancelled() {throw Problem("已取消导入")}
            let range=source.paragraphRange(for:NSRange(location:offset,length:0))
            defer {offset=NSMaxRange(range)}
            let text=source.substring(with:range)
                .replacingOccurrences(of:"\u{FFFC}",with:"")
                .replacingOccurrences(of:"\u{000C}",with:"\n")
                .replacingOccurrences(of:"\u{000B}",with:"\n")
                .trimmingCharacters(in:.whitespacesAndNewlines)
            if text.isEmpty {continue}
            let style=rich.attribute(.paragraphStyle,at:offset,effectiveRange:nil) as? NSParagraphStyle
            if !body.isEmpty {body.append("\n")}
            if (style?.headerLevel ?? 0)>0 && text.utf16.count<=180 && !text.hasPrefix("#") {
                body.append("## ") // TextKit consumes this marker as a chapter.
            }
            body.append(text)
        }
        guard !body.isEmpty else {throw Problem("文档中没有可读文字。若正文是图片，请导出为 PDF 后再尝试识别。")}
        return body
    }
    // A scan can have a selectable page number and no text layer for the page itself.
    static func needsOCR(_ body:String) -> Bool {
        if body.isEmpty {return true}
        if body.contains("\u{fffd}") && body.filter({$0 == "\u{fffd}"}).count*3 >= body.count {return true}
        guard body.utf8.count<96 else {return false}
        return body.range(of:#"(?i)^[\s·•—–\-\(\)（）\[\]【】]*(?:第|p(?:age)?\.?)?\s*\d{1,7}\s*(?:(?:/|of)\s*\d{1,7})?页?[\s·•—–\-\(\)（）\[\]【】]*$"#,options:.regularExpression) != nil
    }
    static func text(_ d:Data) -> String? {
        if d.starts(with:[0xff,0xfe]) || d.starts(with:[0xfe,0xff]) {return String(data:d,encoding:.utf16)}
        if let s = String(data:d,encoding:.utf8) {return s}
        let gb = CFStringConvertEncodingToNSStringEncoding(CFStringEncoding(CFStringEncodings.GB_18030_2000.rawValue))
        return String(data:d,encoding:String.Encoding(rawValue:gb))
    }
    static func read(_ file:URL, progress:(String)->Void, cancelled:()->Bool) throws -> Dict {
        let ext=file.pathExtension.lowercased(), title=file.deletingPathExtension().lastPathComponent
        if ext=="epub" {return try Epub.read(file,progress:progress,cancelled:cancelled)}
        if ext=="pdf" {
            guard let doc=PDFDocument(url:file) else {throw Problem("这份 PDF 无法打开，请检查文件是否完整。")}
            guard !doc.isLocked && doc.allowsCopying else {throw Problem("PDF 需要密码或限制了文字复制，请选择允许读取的副本。")}
            guard doc.pageCount>0 else {throw Problem("这份 PDF 没有可读取的页面。")}
            var pages=[String](),ocr=0, missed=0
            for i in 0..<doc.pageCount {
                if cancelled(){throw Problem("已取消导入")}
                let output:String = autoreleasepool{
                    guard let page=doc.page(at:i) else {missed+=1;return ""}
                    let body=(page.string ?? "").trimmingCharacters(in:.whitespacesAndNewlines)
                    if !needsOCR(body) {
                        if i%12==0 {progress("正在提取文字  \(i+1) / \(doc.pageCount)")}
                        return body
                    }
                    progress("正在识别扫描页  \(i+1) / \(doc.pageCount)")
                    let rect=page.bounds(for:.cropBox)
                    guard rect.width>0,rect.height>0,rect.width.isFinite,rect.height.isFinite else {missed+=1;return ""}
                    let scale=min(3.5,2200/max(rect.width,rect.height))
                    let image=page.thumbnail(of:NSSize(width:rect.width*scale,height:rect.height*scale),for:.cropBox)
                    guard let cg=image.cgImage(forProposedRect:nil,context:nil,hints:nil) else {missed+=1;return ""}
                    let request=VNRecognizeTextRequest()
                    request.recognitionLevel = .accurate
                    request.recognitionLanguages=["zh-Hans","zh-Hant","en-US"]
                    request.usesLanguageCorrection=true
                    request.minimumTextHeight=0.004
                    try? VNImageRequestHandler(cgImage:cg,options:[:]).perform([request])
                    let lines = request.results?.compactMap{$0.topCandidates(1).first?.string} ?? []
                    let recognized=lines.joined(separator:"\n")
                    guard !needsOCR(recognized) else {missed+=1;return ""}
                    ocr+=1
                    return recognized
                }
                pages.append(output)
            }
            guard pages.contains(where:{!$0.isEmpty}) else {throw Problem("未识别出正文。可改用「粘贴正文」添加文字。")}
            return ["kind":"pdf","title":title,"pages":pages,"ocr":ocr,"missed":missed]
        }
        guard supportedExtensions.contains(ext) else {throw Problem("支持 PDF、EPUB、Word、RTF、ODT、TXT、Markdown 和 HTML 文件。")}
        if cancelled() {throw Problem("已取消导入")}
        let data=try Data(contentsOf:file,options:.mappedIfSafe)
        guard data.count <= 60*1024*1024 else {throw Problem("文档超过 60 MB，请分段导入或另存为纯文本。")}
        if let format=documentTypes[ext] {
            progress("正在提取文档正文…")
            return try autoreleasepool {
                let body=try documentText(data,format:format,cancelled:cancelled)
                return ["kind":"plain","title":title,"body":body]
            }
        }
        guard let body=text(data) else {throw Problem("文本编码无法识别，请转为 UTF-8 后再导入。")}
        return ["kind":ext.hasPrefix("ht") ? "html":"plain","title":title,"body":body]
    }
}

final class Article:NSObject,URLSessionDataDelegate,@unchecked Sendable {
    static func valid(_ url:URL?) -> Bool {
        guard let url, url.scheme?.lowercased()=="https", url.host?.lowercased()=="mp.weixin.qq.com",
              url.user==nil, url.password==nil, url.port==nil || url.port==443 else {return false}
        guard url.standardized.path==url.path else {return false}
        return url.path=="/s" || url.path.range(of:#"^/s/[\w-]+$"#,options:.regularExpression) != nil || url.path=="/mp/appmsg/show" || url.path=="/mp/appmsg"
    }
    static func address(_ value:String)->URL? {
        var s = value.trimmingCharacters(in:.whitespacesAndNewlines).replacingOccurrences(of:"&amp;",with:"&")
        if s.hasPrefix("http://mp.weixin.qq.com/") {s="https://"+String(s.dropFirst(7))}
        guard let url=URL(string:s), valid(url) else {return nil}
        return url
    }
    var bytes=Data()
    var session:URLSession?
    var failure:String?
    let finish:(Result<String,Error>)->Void
    init(_ url:URL, _ done:@escaping(Result<String,Error>)->Void){
        finish=done
        super.init()
        guard Self.valid(url) else {done(.failure(Problem("请使用微信公众号文章链接。")));return}
        let config=URLSessionConfiguration.ephemeral
        config.httpShouldSetCookies=false
        config.httpCookieStorage=nil
        config.urlCache=nil
        config.urlCredentialStorage=nil
        config.timeoutIntervalForResource=28
        config.timeoutIntervalForRequest=15
        session = URLSession(configuration:config,delegate:self,delegateQueue:nil)
        let task=session!.dataTask(with:url)
        task.resume()
    }
    func cancel(){session?.invalidateAndCancel()}
    func urlSession(_ session:URLSession,task:URLSessionTask,willPerformHTTPRedirection response:HTTPURLResponse,newRequest request:URLRequest,completionHandler:@escaping(URLRequest?)->Void){
        let ok=Self.valid(request.url)
        if !ok {failure="微信没有直接返回文章。点「打开网页」完成验证，看到文章后点「提取正文」。"}
        completionHandler(ok ? request:nil)
    }
    func urlSession(_ session:URLSession,dataTask:URLSessionDataTask,didReceive data:Data){
        if bytes.count+data.count>12*1024*1024 {failure="文章体积过大，请粘贴正文。";dataTask.cancel();return}
        bytes.append(data)
    }
    func urlSession(_ session:URLSession,task:URLSessionTask,didCompleteWithError error:Error?){
        defer {session.finishTasksAndInvalidate()}
        if let msg = failure {finish(.failure(Problem(msg)));return}
        guard error==nil, let response=task.response as? HTTPURLResponse, response.statusCode==200,
            Self.valid(response.url), let body=Importer.text(bytes), !body.isEmpty
        else {finish(.failure(Problem("链接暂时无法读取。可在浏览器打开文章，复制后粘贴正文。")));return}
        finish(.success(body))
    }
}
