import Foundation
import zlib

// EPUB archives stay in memory. Only package metadata and reading-order text
// are opened. No entry is written to disk or used to resolve a file/URL.
private struct EPUBArchive {
    private struct Entry {
        let start, compressed, plain, method, crc: Int
    }
    private var entries=[String:Entry]()
    private let bytes:Data
    private var remaining=64*1024*1024
    private static let broken=Problem("EPUB 文件不完整或结构不受支持，请检查原文件。")
    private static let tooLarge=Problem("EPUB 正文过大或压缩数据异常，请尝试分卷导入。")
    static let locked=Problem("这本 EPUB 含有加密内容，请选择无 DRM 的版本。")
    private static func word(_ d:Data,_ p:Int)->Int {Int(d[p]) | Int(d[p+1]) << 8}
    private static func long(_ d:Data,_ p:Int)->Int {word(d,p) | word(d,p+2)<<16}
    func has(_ path:String)->Bool {entries[path] != nil}

    init(_ file:URL) throws {
        let meta=try file.resourceValues(forKeys:[.fileSizeKey,.isRegularFileKey])
        guard file.isFileURL,meta.isRegularFile==true,(meta.fileSize ?? 0)<=512*1024*1024 else {throw Self.tooLarge}
        let d=try Data(contentsOf:file,options:.mappedIfSafe)
        bytes=d
        guard d.count>=22, d.count<=512*1024*1024 else {throw Self.broken}
        var pos=d.count-22
        let extent=max(0,pos-65535)
        while pos>=extent {
            if Self.long(d,pos)==0x06054b50 && pos+22+Self.word(d,pos+20)==d.count {break}
            pos-=1
        }
        guard pos>=extent,Self.long(d,pos+4)==0 else {throw Self.broken}
        let count=Self.word(d,pos+10)
        guard count>0,count<=20000,Self.word(d,pos+8)==count else {throw Self.tooLarge}
        var central=Self.long(d,pos+16)
        guard central+Self.long(d,pos+12)==pos, pos-central<=12*1024*1024 else {throw Self.broken}
        let fileEnd=central
        for _ in 0..<count {
            guard central+46<=pos, Self.long(d,central)==0x02014b50 else {throw Self.broken}
            let flags=Self.word(d,central+8),method=Self.word(d,central+10)
            guard flags & 0x41 == 0 else {throw Self.locked}
            let c=Self.long(d,central+20),s=Self.long(d,central+24),crc=Self.long(d,central+16)
            let n=Self.word(d,central+28),a=central+46
            let next=a+n+Self.word(d,central+30)+Self.word(d,central+32)
            guard next<=pos,n>0,n<=2048,
                  let name=String(data:d[a..<(a+n)],encoding:.utf8),
                  !name.hasPrefix("/"),!name.contains("\\"),!name.contains(":"),
                  !name.contains("\0"),!name.split(separator:"/").contains(".."),
                  entries[name]==nil else {throw Self.broken}
            let offset=Self.long(d,central+42)
            guard offset+30<=fileEnd, Self.long(d,offset)==0x04034b50,
                  Self.word(d,offset+6)&0x41 == 0,Self.word(d,offset+8)==method,
                  Self.word(d,offset+26)==n else {throw Self.broken}
            let start=offset+30+n+Self.word(d,offset+28)
            guard start+c<=fileEnd,d[(offset+30)..<(offset+30+n)].elementsEqual(d[a..<(a+n)]) else {throw Self.broken}
            entries[name]=Entry(start:start,compressed:c,plain:s,method:method,crc:crc)
            central=next
        }
        guard central==pos,has("META-INF/container.xml") else {throw Self.broken}
        if has("META-INF/rights.xml") {throw Self.locked}
    }

    mutating func read(_ path:String,limit:Int=8*1024*1024)throws ->Data {
        guard let info=entries[path] else {throw Problem("EPUB 缺少目录或章节文件，请重新下载完整版本。")}
        let n=info.plain,m=info.compressed
        guard n<=limit,n<=remaining,m<=limit+65536,n<=max(1024*1024,m*400) else {throw Self.tooLarge}
        remaining-=n
        let input=bytes.subdata(in:info.start..<(info.start+m))
        var output:Data
        switch info.method {
        case 0:
            guard m==n else {throw Self.broken}
            output=input
        case 8:
            output=Data(count:n+1)
            var stream=z_stream()
            guard inflateInit2_(&stream,-MAX_WBITS,ZLIB_VERSION,Int32(MemoryLayout<z_stream>.size))==Z_OK else {throw Self.broken}
            defer {inflateEnd(&stream)}
            let valid=input.withUnsafeBytes { (src:UnsafeRawBufferPointer) -> Bool in
                output.withUnsafeMutableBytes { (dest:UnsafeMutableRawBufferPointer) -> Bool in
                    stream.next_in=UnsafeMutablePointer(mutating:src.bindMemory(to:Bytef.self).baseAddress)
                    stream.avail_in=uInt(m)
                    stream.next_out=dest.bindMemory(to:Bytef.self).baseAddress
                    stream.avail_out=uInt(n+1)
                    return inflate(&stream,Z_FINISH)==Z_STREAM_END && stream.total_out==n && stream.total_in==m
                }
            }
            guard valid else {throw Self.broken}
            output.removeLast()
        default:throw Problem("这本 EPUB 使用了不支持的压缩格式。")
        }
        let sum=output.withUnsafeBytes{(buf:UnsafeRawBufferPointer) in crc32(0,buf.bindMemory(to:Bytef.self).baseAddress,uInt(n))}
        guard sum==info.crc else {throw Self.broken}
        return output
    }
}

enum Epub {
    private static let invalid=Problem("无法读取 EPUB 的目录或章节，请检查文件是否完整。")
    // Resolve href inside the ZIP namespace only. Relative .. may go up within
    // the archive (a standard OPF arrangement), never above its root.
    private static func resolve(_ ref:String,from base:String="")throws->String {
        let clean=ref.prefix(while:{$0 != "#" && $0 != "?"})
        guard ref.utf8.count<=2048,let name=String(clean).removingPercentEncoding,
              !name.isEmpty,!name.hasPrefix("/"),!name.contains("\\"),!name.contains(":"),!name.contains("\0") else {throw invalid}
        var parts=base.split(separator:"/").dropLast().map(String.init)
        for step in name.split(separator:"/") {
            if step=="." {continue}
            if step==".." {
                guard !parts.isEmpty else {throw invalid}
                parts.removeLast()
            } else {parts.append(String(step))}
        }
        return parts.joined(separator:"/")
    }
    private static func root(_ data:Data,html:Bool=false)throws ->XMLElement {
        let utf16=data.starts(with:[0xFE,0xFF]) || data.starts(with:[0xFF,0xFE])
        guard let string=String(data:data,encoding:utf16 ? .utf16:.utf8),
              !string.contains("\0"),
              string.range(of:#"(?i)<!\s*(?:ENTITY|DOCTYPE[^>]*\[)"#,options:.regularExpression)==nil else {throw invalid}
        // No external subset, processing instructions, or stylesheet loading.
        let safe=string.replacingOccurrences(of:#"(?i)<!DOCTYPE[^>]*>|<\?[^>]*\?>"#,with:"",options:.regularExpression)
        let options:XMLNode.Options=[.nodeLoadExternalEntitiesNever]
        if let root=try? XMLDocument(xmlString:safe,options:options).rootElement() {return root}
        if html,let root=try? XMLDocument(xmlString:"<meta charset=\"utf-8\">"+safe,options:[.nodeLoadExternalEntitiesNever,.documentTidyHTML]).rootElement(){return root}
        throw invalid
    }
    private static func tag(_ e:XMLElement)->String { (e.localName ?? e.name ?? "").lowercased() }
    private static func attr(_ e:XMLElement,_ key:String)->String {e.attribute(forName:key)?.stringValue ?? ""}
    private static func children(_ e:XMLElement,_ key:String)->[XMLElement] {
        (e.children ?? []).compactMap{$0 as? XMLElement}.filter{tag($0)==key}
    }

    private static let ignored:Set<String>=["script","style","iframe","frame","img","svg","math","head","title","link","meta","object","embed","form","input","audio","video","canvas","noscript","nav","template","rt","rp"]
    private static let paragraphs:Set<String>=["p","div","section","article","li","blockquote","pre","address","header","footer","main","figure","figcaption","tr","td","th","dt","dd","br","hr"]
    private static let headings:Set<String>=["h1","h2","h3","h4","h5","h6"]
    private static func extract(_ data:Data)throws->String {
        let doc=try root(data,html:true)
        guard let body=children(doc,"body").first ?? (tag(doc)=="body" ? doc:nil) else {throw invalid}
        var line="",output="",nodes=0
        func flush(_ heading:Bool) {
            let text=line.trimmingCharacters(in:.whitespacesAndNewlines)
            line=""
            guard !text.isEmpty else {return}
            if heading && text.utf16.count<=180 {output.append("## ")}
            output.append(text)
            output.append("\n")
        }
        func visit(_ node:XMLNode,_ depth:Int,_ inHeading:Bool)throws {
            nodes+=1
            guard depth<=128,nodes<=250000 else {throw invalid}
            if node.kind == .text {
                if let s=node.stringValue {line.append(s.replacingOccurrences(of:#"[\r\n\t ]+"#,with:" ",options:.regularExpression))}
                return
            }
            guard let e=node as? XMLElement else {return}
            let name=tag(e)
            if ignored.contains(name) || e.attribute(forName:"hidden") != nil || attr(e,"aria-hidden")=="true" {return}
            let style=attr(e,"style").lowercased().replacingOccurrences(of:" ",with:"")
            if style.contains("display:none") || style.contains("visibility:hidden") {return}
            let heading=headings.contains(name) || attr(e,"role")=="heading"
            let block=paragraphs.contains(name) || heading
            if block {flush(inHeading)}
            for child in e.children ?? [] {try visit(child,depth+1,inHeading || heading)}
            if block {flush(inHeading || heading)}
        }
        try visit(body,0,false)
        flush(false)
        return output
    }

    static func read(_ file:URL,progress:(String)->Void,cancelled:()->Bool)throws ->Dict {
        if cancelled(){throw Problem("已取消导入")}
        var zip=try EPUBArchive(file)
        // Do not attempt decryption. Encrypted chapters are never opened.
        if zip.has("META-INF/encryption.xml") {
            let encryption=try root(zip.read("META-INF/encryption.xml",limit:512*1024))
            let refs=try encryption.nodes(forXPath:".//*[local-name()='CipherReference']")
            let fonts:Set<String>=["otf","ttf","woff","woff2"]
            guard !refs.isEmpty,refs.allSatisfy({n in
                guard let e=n as? XMLElement else {return false}
                return fonts.contains((attr(e,"URI") as NSString).pathExtension.lowercased())
            }) else {throw EPUBArchive.locked}
        }
        let container=try root(zip.read("META-INF/container.xml",limit:512*1024))
        guard let files=children(container,"rootfiles").first,
              let primary=children(files,"rootfile").first else {throw invalid}
        let path=try resolve(attr(primary,"full-path"))
        let opf=try root(zip.read(path,limit:4*1024*1024))
        guard tag(opf)=="package",let manifest=children(opf,"manifest").first,let spine=children(opf,"spine").first else {throw invalid}
        let title=children(opf,"metadata").first.flatMap{children($0,"title").first?.stringValue}?.trimmingCharacters(in:.whitespacesAndNewlines)
        var hrefs=[String:String](),skip=Set<String>()
        for item in children(manifest,"item") {
            let id=attr(item,"id")
            if attr(item,"properties").split(separator:" ").contains("nav") || !["application/xhtml+xml","text/html","application/x-dtbook+xml"].contains(attr(item,"media-type").lowercased()) {skip.insert(id)}
            else {hrefs[id]=attr(item,"href")}
        }
        let refs=children(spine,"itemref")
        guard !refs.isEmpty,refs.count<=15000 else {throw invalid}
        var body="",seen=Set<String>()
        for (i,ref) in refs.enumerated() {
            if cancelled(){throw Problem("已取消导入")}
            let id=attr(ref,"idref")
            if attr(ref,"linear").lowercased()=="no" || skip.contains(id) {continue}
            guard let href=hrefs[id] else {throw invalid}
            let chapter=try resolve(href,from:path)
            if !seen.insert(chapter).inserted {continue}
            if i<2 || i%20==0 {progress("正在读取 EPUB 章节  \(i+1) / \(refs.count)")}
            let next=try autoreleasepool{try extract(zip.read(chapter))}
            body.append(next)
        }
        guard !body.isEmpty else {throw Problem("这本 EPUB 中没有可读正文，可能是纯图片版。")}
        let name=title.flatMap{$0.isEmpty ? nil:String($0.prefix(150))} ?? file.deletingPathExtension().lastPathComponent
        return ["kind":"plain","title":name,"body":body]
    }
}
