import Foundation

enum BookDownload {
    static let limit: Int64 = 300 * 1024 * 1024
    private static let smallLimit: Int64 = 60 * 1024 * 1024
    private static let types = [
        "application/pdf":"pdf", "application/x-pdf":"pdf",
        "application/epub+zip":"epub", "application/epub":"epub", "application/x-epub+zip":"epub",
        "text/plain":"txt", "text/markdown":"md", "text/x-markdown":"md",
        "application/msword":"doc", "application/x-msword":"doc", "application/vnd.ms-word":"doc",
        "application/vnd.openxmlformats-officedocument.wordprocessingml.document":"docx",
        "application/rtf":"rtf", "text/rtf":"rtf", "application/x-rtf":"rtf",
        "application/vnd.oasis.opendocument.text":"odt"
    ]
    private static let allowed = Set(types.values).union(["markdown"])
    private static let dangerous = Set(("app exe com bat cmd command sh zsh bash csh ksh fish ps1 vbs vbe js jse mjs cjs ts jsx py pyw rb pl php cgi scpt scptd applescript workflow action shortcut pkg mpkg dmg iso jar class msi pif scr dll so dylib url webloc lnk desktop htm html shtml xhtml svg xml css webarchive docm dotm xlsm pptm zip rar 7z tar gz").split(separator:" ").map(String.init))
    private static func media(_ value:String?) -> String {
        (value ?? "").components(separatedBy:";")[0].trimmingCharacters(in:.whitespacesAndNewlines).lowercased()
    }
    static func handles(mime:String) -> Bool {
        let m=media(mime)
        return m != "text/plain" && types[m] != nil
    }
    static func filename(suggested:String,mime:String?) throws -> String {
        let m=media(mime)
        let fail=Problem("文件名或格式不安全。请选择 PDF、EPUB、TXT、Markdown、Word、RTF 或 ODT 文件。")
        let name=suggested.precomposedStringWithCanonicalMapping
        let folded=name.replacingOccurrences(of:"…",with:"⋯").precomposedStringWithCompatibilityMapping
        guard !name.isEmpty, name.utf8.count<=255,
              !folded.hasPrefix("."), !folded.hasSuffix("."),
              folded == folded.trimmingCharacters(in:.whitespacesAndNewlines),
              folded.rangeOfCharacter(from:CharacterSet(charactersIn:"/\\:<>\"|?*⁄∕⧸﹨")) == nil,
              folded.range(of:#"%[0-9a-fA-F]{2}"#,options:.regularExpression)==nil,
              !folded.unicodeScalars.contains(where:{
                  [.control,.format,.lineSeparator,.paragraphSeparator].contains($0.properties.generalCategory)
              }) else {throw fail}
        let parts=folded.lowercased().components(separatedBy:".")
        guard parts.count==name.components(separatedBy:".").count,
              parts.dropFirst().allSatisfy({!$0.isEmpty && !dangerous.contains($0.trimmingCharacters(in:.whitespaces))}),
              !parts.dropFirst().dropLast().contains(where:{allowed.contains($0.trimmingCharacters(in:.whitespaces))})
        else {throw fail}
        let inferred=types[m]
        let ext:String
        let result:String
        if parts.count==1 {
            guard let inferred else {throw Problem("文件没有可识别的书籍后缀。请使用原书下载链接。")}
            ext=inferred
            result=name+"."+ext
        } else {
            ext=(name as NSString).pathExtension.lowercased()
            result=name
        }
        guard allowed.contains(ext),result.utf8.count<=255 else {throw fail}
        let generic=["","application/octet-stream","binary/octet-stream","application/binary","application/force-download","application/download","application/x-download"].contains(m)
        let archive=["docx","epub","odt"].contains(ext) && ["application/zip","application/x-zip-compressed"].contains(m)
        let text=["txt","md","markdown"].contains(ext) && ["txt","md"].contains(inferred ?? "")
        guard generic || archive || text || inferred==ext || (inferred=="rtf" && ext=="doc")
        else {throw Problem("返回的文件类型和书籍后缀不一致。请检查链接是否指向下载页或验证页。")}
        return result
    }

    // Check only package structure here. Never extract, execute, or load external resources.
    private static func package(_ handle:FileHandle,size:Int,ext:String)throws->Bool {
        guard size>=22 else {return false}
        let offset=max(0,size-65557)
        try handle.seek(toOffset:UInt64(offset))
        guard let tail=try handle.read(upToCount:size-offset),tail.count==size-offset else {return false}
        func u16(_ b:Data,_ i:Int)->Int { Int(b[i]) | Int(b[i+1]) << 8 }
        func u32(_ b:Data,_ i:Int)->Int { u16(b,i) | (u16(b,i+2)<<16) }
        guard let end=stride(from:tail.count-22,through:0,by:-1).first(where:{
            u32(tail,$0)==0x06054b50 && $0+22+u16(tail,$0+20)==tail.count
        }) else {return false}
        let start=u32(tail,end+16), length=u32(tail,end+12)
        guard length>0,length<=16*1024*1024,start+length==offset+end else {return false}
        try handle.seek(toOffset:UInt64(start))
        guard let directory=try handle.read(upToCount:length), directory.count==length else {return false}
        var required:Set<String>
        switch ext {
        case "docx": required=["[Content_Types].xml","word/document.xml"]
        case "epub": required=["META-INF/container.xml"]
        default: required=["mimetype","content.xml"]
        }
        var at=0
        for _ in 0..<u16(tail,end+10) {
            guard at+46<=length,u32(directory,at)==0x02014b50 else {return false}
            let first=at+46, last=first+u16(directory,at+28)
            guard last<=length else {return false}
            let member=String(decoding:directory[first..<last],as:UTF8.self)
            if member.lowercased().hasSuffix("vbaproject.bin") || member.hasPrefix("/") ||
                member.contains("\\") || member.contains("\0") || member.split(separator:"/").contains("..") {return false}
            required.remove(member)
            at=last+u16(directory,at+30)+u16(directory,at+32)
        }
        return at==length && required.isEmpty
    }

    private static func plain(_ bytes:Data,partial:Bool)->Bool {
        let utf16=bytes.starts(with:[0xff,0xfe]) || bytes.starts(with:[0xfe,0xff])
        let gb=String.Encoding(rawValue:CFStringConvertEncodingToNSStringEncoding(CFStringEncoding(CFStringEncodings.GB_18030_2000.rawValue)))
        var decoded:String?
        for encoding in (utf16 ? [String.Encoding.utf16] : [.utf8, gb]) {
            for n in 0...(partial ? 3:0) {
                if let s=String(data:bytes.dropLast(n),encoding:encoding) {decoded=s;break}
            }
            if decoded != nil {break}
        }
        guard let text=decoded,!text.unicodeScalars.contains(where: {
            $0.properties.generalCategory == .control && ![9,10,12,13].contains($0.value)
        }) else {return false}
        let s=text.trimmingCharacters(in:CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn:"\u{feff}\u{200b}")))
        guard !s.isEmpty else {return false}
        let bad = [
            #"(?is)<\s*(?:!doctype\s+html|html|head|body|title|script|iframe|form|meta|link|svg|object|embed|frameset|\?php|\?xml)\b"#,
            #"(?i)^(?:#!|%PDF-|%![A-Z]|\{\\rtf|HTTP/\d|@echo\s+off\b|powershell\b|javascript:|(?:var|let|const)\s+\w+\s*=|(?:window|document)\.|(?:alert|eval|print|console\.log)\s*\(|(?:async\s+)?function\s+\w+\s*\(|import\s+(?:sys|os|subprocess)\b|GIF8[79]a)"#,
            #"(?i)^(?:[45]\d\d(?:\s|$)|access denied\b|forbidden\b|not found\b|bad gateway\b|please (?:verify|sign in|log in)\b|just a moment\.*$|请先登录|访问过于频繁|请完成验证|安全验证|环境异常|人机验证|验证码错误|文件已失效|链接已失效)"#,
            #"(?i)^\{\s*"(?:error|message|code|status|detail|success)"\s*:"#
        ]
        return !bad.contains(where:{s.range(of:$0,options:.regularExpression) != nil})
    }

    static func validate(_ url:URL)throws {
        guard url.isFileURL else {throw Problem("没有找到本机下载文件。")}
        _ = try filename(suggested:url.lastPathComponent,mime:nil)
        let ext=url.pathExtension.lowercased()
        let values=try url.resourceValues(forKeys:[.fileSizeKey,.isRegularFileKey,.isSymbolicLinkKey])
        guard values.isRegularFile==true,values.isSymbolicLink != true,
              let size=values.fileSize,size>0 else {throw Problem("下载文件为空或不是普通文件。")}
        let maxBytes=["pdf","epub"].contains(ext) ? limit:smallLimit
        guard Int64(size)<=maxBytes else {throw Problem("这份文件超过了 \(maxBytes/1048576) MB 的导入上限。")}
        let handle=try FileHandle(forReadingFrom:url)
        defer {try? handle.close()}
        let header=try handle.read(upToCount:65536) ?? Data()
        let valid:Bool
        switch ext {
        case "pdf":
            valid=String(decoding:header.prefix(8),as:UTF8.self).range(of:#"^%PDF-[12]\.\d$"#,options:.regularExpression) != nil
        case "doc": valid=header.starts(with:[0xd0,0xcf,0x11,0xe0,0xa1,0xb1,0x1a,0xe1]) || header.starts(with:Data(#"{\rtf"#.utf8))
        case "rtf": valid=header.starts(with:Data(#"{\rtf"#.utf8))
        case "epub","docx","odt":
            guard header.starts(with:[0x50,0x4b,0x03,0x04]) else {throw Problem("压缩文档格式不正确。请检查下载链接。")}
            valid=try package(handle,size:size,ext:ext)
        default: valid=plain(header,partial:header.count<size)
        }
        guard valid else {throw Problem("未识别出对应格式的书籍。下载内容可能是验证页、错误页或损坏的文件。")}
    }
}
