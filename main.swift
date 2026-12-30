import AppKit
import WebKit
import UniformTypeIdentifiers

final class DeskWindow:NSWindow {
    override var canBecomeKey:Bool {true}
    override var canBecomeMain:Bool {true}
}

final class ContentView:NSView {
    var full = false
    override func layout(){
        super.layout()
        guard let win=window else {return}
        for (i,kind) in [NSWindow.ButtonType.closeButton,.miniaturizeButton,.zoomButton].enumerated(){
            if let b=win.standardWindowButton(kind), let owner=b.superview, !win.styleMask.contains(.fullScreen) {
                let center=owner.convert(NSPoint(x:22+23*i,y:Int(bounds.height)-22),from:self)
                let origin=NSPoint(x:round(center.x-b.frame.width/2),y:round(center.y-b.frame.height/2))
                if b.frame.origin != origin {b.setFrameOrigin(origin)}
            }
        }
    }
}
final class ResizeBar:NSView {
    override var mouseDownCanMoveWindow:Bool{true}
    override func mouseDown(with event:NSEvent){
        if event.clickCount==2 {window?.performZoom(self)} else {window?.performDrag(with:event)}
    }
}
// Finder provides a local URL on its dragging pasteboard. Consume that URL
// directly, without copying an entire PDF through the JavaScript process.
final class FileWebView:WKWebView {
    var dragState:((Bool)->Void)?
    var receiveFiles:(([URL])->Void)?
    private var draggingFiles=false
    private func fileURLs(_ sender:NSDraggingInfo)->[URL] {
        let items=sender.draggingPasteboard.readObjects(forClasses:[NSURL.self],options:[.urlReadingFileURLsOnly:true])
        return (items as? [URL] ?? []).filter{$0.isFileURL}
    }
    override func draggingEntered(_ sender:NSDraggingInfo)->NSDragOperation {
        draggingFiles = !fileURLs(sender).isEmpty
        guard draggingFiles else {return super.draggingEntered(sender)}
        dragState?(true);return .copy
    }
    override func draggingUpdated(_ sender:NSDraggingInfo)->NSDragOperation {
        draggingFiles ? .copy : super.draggingUpdated(sender)
    }
    override func draggingExited(_ sender:NSDraggingInfo?) {
        if draggingFiles {draggingFiles=false;dragState?(false)}
        else {super.draggingExited(sender)}
    }
    override func prepareForDragOperation(_ sender:NSDraggingInfo)->Bool {
        draggingFiles || super.prepareForDragOperation(sender)
    }
    override func performDragOperation(_ sender:NSDraggingInfo)->Bool {
        guard draggingFiles else {return super.performDragOperation(sender)}
        draggingFiles=false;dragState?(false)
        let files=fileURLs(sender)
        guard !files.isEmpty else {return false}
        receiveFiles?(files)
        return true
    }
}

// WebKit can also deliver a File object, for example when dragging from
// another web view. Receive bounded chunks and discard unfinished transfers.
final class FileTransfer {
    let id:String,dir:URL,url:URL
    private let handle:FileHandle
    private var handedOff=false
    init(_ id:String,name:String)throws {
        guard UUID(uuidString:id) != nil,!name.isEmpty,!name.contains("/"),name != ".",name != ".." else {throw Problem("无效的文件名。")}
        self.id=id
        dir=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString,isDirectory:true)
        url=dir.appendingPathComponent(name)
        try FileManager.default.createDirectory(at:dir,withIntermediateDirectories:false,attributes:[.posixPermissions:0o700])
        do {
            try Data().write(to:url,options:.withoutOverwriting)
            handle=try FileHandle(forWritingTo:url)
        } catch {try? FileManager.default.removeItem(at:dir);throw error}
    }
    func append(_ data:Data,last:Bool)throws {
        try handle.write(contentsOf:data)
        if last {try handle.close();handedOff=true}
    }
    deinit {
        if !handedOff {try? handle.close();try? FileManager.default.removeItem(at:dir)}
    }
}
final class Token {
    var cancelled:Bool{lock.lock();defer{lock.unlock()};return didCancel}
    private var didCancel=false
    private let lock=NSLock()
    func cancel(){lock.lock();didCancel=true;lock.unlock()}
}
final class Controller:NSObject,NSApplicationDelegate,NSWindowDelegate,WKScriptMessageHandler,WKNavigationDelegate {
    var win:DeskWindow!
    var web:WKWebView!
    var data:URL!
    var loaded=false, sidebarOn=false, syncing=false, refreshPending=false, suspended=false
    var mode="desktop"
    var generation:UInt=0
    var timer:Timer?
    var libraryWindow:LibraryWindow?
    var token=Token()
    var transfer:FileTransfer?
    var article:Article?
    var preview:ArticleWindow?
    var meta:URL {data.appendingPathComponent("library.json")}
    var books:URL {data.appendingPathComponent("Text",isDirectory:true)}
    func applicationDidFinishLaunching(_ notification:Notification){
        let fm=FileManager.default
        #if CHECK
        data=URL(fileURLWithPath:CommandLine.arguments[1],isDirectory:true)
        #else
        data=fm.urls(for:.applicationSupportDirectory,in:.userDomainMask)[0].appendingPathComponent("TextDesk",isDirectory:true)
        #endif
        do {
            try fm.createDirectory(at:books,withIntermediateDirectories:true,attributes:[.posixPermissions:0o700])
        } catch {NSAlert(error:error).runModal()}
        menus()
        let area=NSScreen.main?.visibleFrame ?? CGRect(x:0,y:0,width:1280,height:850)
        var size=NSSize(width:min(1212,area.width-16),height:min(803,area.height-16))
        #if CHECK
        size=NSSize(width:1212,height:803)
        #endif
        win=DeskWindow(contentRect:NSRect(origin:.zero,size:size),styleMask:[.titled,.closable,.miniaturizable,.resizable,.fullSizeContentView],backing:.buffered,defer:false)
        win.title="readx"
        win.titlebarAppearsTransparent=true
        win.titleVisibility = .hidden
        win.titlebarSeparatorStyle = .none
        win.isReleasedWhenClosed=false
        win.isMovableByWindowBackground=false
        win.isOpaque=true
        win.backgroundColor=NSColor(calibratedWhite:0.972,alpha:1)
        win.appearance=NSAppearance(named:.aqua)
        win.minSize=NSSize(width:690,height:460)
        win.delegate=self
        let content=ContentView(frame:NSRect(origin:.zero,size:size))
        win.contentView=content
        let config=WKWebViewConfiguration()
        config.websiteDataStore = .nonPersistent()
        config.userContentController.add(self,name:"desk")
        let display=FileWebView(frame:content.bounds,configuration:config)
        web=display
        display.dragState={[weak self] on in self?.send("dragState",on)}
        display.receiveFiles={[weak self] urls in
            guard let self,self.loaded else {return}
            guard urls.count==1,let url=urls.first else {self.send("toast","请一次拖入一个文件");return}
            self.web.callAsyncJavaScript("return !job",arguments:[:],in:nil,in:.page){result in
                if case .success(let ok)=result, ok as? Bool == true {
                    self.send("fileDrop",true);self.read(url)
                } else {self.send("toast","请等当前文件导入完成")}
            }
        }
        web.autoresizingMask=[.width,.height]
        web.navigationDelegate=self
        web.allowsBackForwardNavigationGestures=false
        web.allowsMagnification=false
        web.underPageBackgroundColor = .white
        content.addSubview(web)
        display.registerForDraggedTypes([.fileURL])
        let drag=ResizeBar(frame:NSRect(x:0,y:size.height-8,width:size.width,height:8))
        drag.autoresizingMask=[.width,.minYMargin]
        content.addSubview(drag)
        win.center()
        #if !CHECK
        win.setFrameAutosaveName("DeskFrame1")
        #endif
        let root=Bundle.main.resourceURL!.appendingPathComponent("Web")
        web.loadFileURL(root.appendingPathComponent("index.html"),allowingReadAccessTo:root)
        #if CHECK
        win.orderBack(nil)
        #else
        win.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps:true)
        #endif
        content.needsLayout=true
        win.makeFirstResponder(web)
        watchSession()
    }
    func applicationDidBecomeActive(_ notification:Notification){update(force:true)}
    func applicationShouldHandleReopen(_ sender:NSApplication,hasVisibleWindows flag:Bool)->Bool{
        if win?.isMiniaturized==true {win.deminiaturize(nil)}
        win?.makeKeyAndOrderFront(nil)
        update(force:true)
        return true
    }
    func windowDidResize(_ notification:Notification) {win?.contentView?.needsLayout=true}
    func windowDidBecomeKey(_ notification:Notification){win?.contentView?.needsLayout=true}
    func windowDidEnterFullScreen(_ notification:Notification){send("fullscreen",true)}
    func windowDidExitFullScreen(_ notification:Notification){send("fullscreen",false);win.contentView?.needsLayout=true}
    func windowShouldClose(_ sender:NSWindow)->Bool {
        if loaded {
            web.evaluateJavaScript("window.saveNow?.()"){[weak self] _,_ in self?.win.orderOut(nil);NSApp.terminate(nil)}
            return false
        }
        return true
    }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender:NSApplication)->Bool {true}
    func applicationShouldTerminate(_ sender:NSApplication)->NSApplication.TerminateReply {
        libraryWindow?.close()
        if loaded {
            loaded=false
            web.evaluateJavaScript("window.saveNow?.()"){_,_ in sender.reply(toApplicationShouldTerminate:true)}
            return .terminateLater
        }
        return .terminateNow
    }
    func webViewWebContentProcessDidTerminate(_ webView:WKWebView){transfer=nil;loaded=false;generation &+= 1;timer?.invalidate();web.reload()}
    func webView(_ webView:WKWebView,decidePolicyFor action:WKNavigationAction,decisionHandler:@escaping(WKNavigationActionPolicy)->Void){
        let ok=action.request.url?.isFileURL==true && action.request.url?.lastPathComponent=="index.html" && action.targetFrame?.isMainFrame==true
        decisionHandler(ok ? .allow:.cancel)
    }
    func menus(){
        let bar=NSMenu()
        func menu(_ t:String)->NSMenu {
            let m=NSMenu(title:t); let a=NSMenuItem();a.submenu=m;bar.addItem(a);return m
        }
        func item(_ m:NSMenu,_ title:String,_ key:String,_ action:String,_ mods:NSEvent.ModifierFlags = .command){
            let a=m.addItem(withTitle:title,action:#selector(command(_:)),keyEquivalent:key)
            a.target=self;a.representedObject=action;a.keyEquivalentModifierMask=mods
        }
        let a=menu("readx")
        a.addItem(withTitle:"关于 readx",action:#selector(NSApplication.orderFrontStandardAboutPanel(_:)),keyEquivalent:"")
        item(a,"设置…",",","settings")
        a.addItem(.separator())
        a.addItem(withTitle:"隐藏 readx",action:#selector(NSApplication.hide(_:)),keyEquivalent:"h")
        a.addItem(withTitle:"退出 readx",action:#selector(NSApplication.terminate(_:)),keyEquivalent:"q")
        let f=menu("文件")
        item(a,"连接我的 ChatGPT…","","settings")
        item(f,"新聊天","n","new")
        item(f,"在线找书…","l","librarySite")
        item(f,"体验样书下载…","","sampleSite")
        item(f,"打开文件…","o","choose")
        item(f,"添加项目…","i","add")
        f.addItem(.separator())
        f.addItem(withTitle:"关闭窗口",action:#selector(NSWindow.performClose(_:)),keyEquivalent:"w")
        let e=menu("编辑")
        for (t,sel,key) in [("撤销","undo:","z"),("重做","redo:","Z"),("剪切","cut:","x"),("拷贝","copy:","c"),("粘贴","paste:","v"),("全选","selectAll:","a")] {
            e.addItem(withTitle:t,action:Selector(sel),keyEquivalent:key)
        }
        e.addItem(.separator())
        item(e,"查找…","f","find");item(e,"搜索项目…","k","search")
        let v=menu("显示")
        item(v,"切换边栏","s","sidebar",[.command,.shift])
        item(v,"目录","l","panel",[.command,.shift])
        item(v,"返回","[","back");item(v,"前进","]","forward")
        item(v,"切换视图","/","cover",[.command,.shift])
        item(v,"增大字号","=","larger");item(v,"减小字号","-","smaller");item(v,"实际大小","0","reset")
        let w=menu("窗口")
        w.addItem(withTitle:"最小化",action:#selector(NSWindow.performMiniaturize(_:)),keyEquivalent:"m")
        w.addItem(withTitle:"缩放",action:#selector(NSWindow.performZoom(_:)),keyEquivalent:"")
        NSApp.windowsMenu=w
        let h=menu("帮助");item(h,"快捷键与使用说明","/","help")
        NSApp.mainMenu=bar
    }
    @objc func command(_ item:NSMenuItem){if let action=item.representedObject as? String {send("action",action)}}
    func send(_ kind:String,_ payload:Any){
        guard web != nil else {return}
        web.callAsyncJavaScript("window.receive(kind, payload); return true",arguments:["kind":kind,"payload":payload],in:nil,in:.page){ result in
            if case let .failure(err)=result {NSLog("Desk UI: %@",err.localizedDescription)}
        }
    }
    func showLibrary(demo:Bool) {
        guard libraryWindow==nil,win.attachedSheet==nil else {return}
        libraryWindow=LibraryWindow(parent:win,demo:demo){[weak self] output in
            guard let self else {return}
            self.libraryWindow=nil
            switch output {
            case .closed: break
            case .choose: self.send("action","choose")
            case .book(let url,let dir):
                self.send("siteFile",true)
                self.read(url,temporary:dir)
            }
        }
        libraryWindow?.show()
    }
    func file(_ id:String) -> URL? {
        guard UUID(uuidString:id) != nil else {return nil}
        return books.appendingPathComponent(id+".json")
    }
    func userContentController(_ userContentController:WKUserContentController,didReceive message:WKScriptMessage){
        guard message.frameInfo.isMainFrame,let body=message.body as? Dict,let kind=body["type"] as? String else {return}
        let id=body["id"] as? String ?? ""
        do {
            switch kind {
            case "ready":
                beginSession()
                #if CHECK
                runChecks()
                #endif
            case "librarySite","sampleSite":
                showLibrary(demo:kind=="sampleSite")
            case "save":
                if let value=body["value"] as? Dict {try saveJSON(Self.persisted(value),meta)}
            case "store":
                guard let file=file(id),let value=body["value"] as? Dict else {return}
                try saveJSON(value,file)
                send("stored",id)
            case "load":
                guard let f=file(id),let val=jsonObject(f) else {throw Problem("未找到这份正文，请重新导入。")}
                send("book",["id":id,"value":val] as Dict)
            case "remove":
                if let f=file(id),FileManager.default.fileExists(atPath:f.path){try FileManager.default.removeItem(at:f)}
                send("removed",id)
            case "choose":
                let p=NSOpenPanel()
                p.title="添加项目"
                p.prompt="导入"
                p.allowedContentTypes=Importer.supportedExtensions.compactMap{UTType(filenameExtension:$0)}
                p.allowsMultipleSelection=false
                p.canChooseDirectories=false
                p.beginSheetModal(for:win){ if $0 == .OK,let url=p.url {self.read(url)} }
            case "dropPart":
                guard let name=body["name"] as? String,let encoded=body["base64"] as? String,
                      let bytes=Data(base64Encoded:encoded),!bytes.isEmpty else {throw Problem("文件无法读取，请按 ⌘O 选择。")}
                if body["first"] as? Bool==true {transfer=try FileTransfer(id,name:name)}
                guard let part=transfer,part.id==id else {return}
                let last=body["last"] as? Bool==true
                try part.append(bytes,last:last)
                if last {transfer=nil;read(part.url,temporary:part.dir)}
                else {send("dropNext",id)}
            case "cancel":
                transfer=nil;token.cancel();article?.cancel();article=nil
            case "wechat","browse","preview":
                guard let value=body["url"] as? String,let url=Article.address(value) else {throw Problem("请粘贴以 mp.weixin.qq.com/s 开头的公众号文章链接。")}
                if kind=="browse" {NSWorkspace.shared.open(url);return}
                if kind=="preview" {
                    if preview==nil {
                        preview=ArticleWindow(url:url,parent:win){[weak self] data in
                            self?.preview=nil
                            if let data {self?.send("raw",data)}
                        }
                    }
                    return
                }
                token.cancel();let t=Token();token=t
                send("busy","正在读取公众号文章…")
                article=Article(url){result in DispatchQueue.main.async {
                    if t.cancelled {return}
                    switch result {
                    case .success(let html): self.send("raw",["kind":"wechat","body":html,"title":""])
                    case .failure(let error): self.send("error",error.localizedDescription)
                    }
                    self.article=nil
                }}
            case "copy":
                if let value=body["value"] as? String {NSPasteboard.general.clearContents();NSPasteboard.general.setString(value,forType:.string)}
            case "dictate":
                if !NSApp.sendAction(Selector(("startDictation:")),to:nil,from:web) {send("toast","光标已定位，按 Mac 的听写键即可输入")}
            case "drag":
                if let event=NSApp.currentEvent,event.type == .leftMouseDown {win.performDrag(with:event)}
            case "zoom":win.performZoom(nil)
            case "sync":
                let nextMode=body["mode"] as? String ?? ""
                guard Self.modes.contains(nextMode) else {return}
                let wasOn=sidebarOn
                mode=nextMode
                sidebarOn=body["on"] as? Bool ?? false
                if !wasOn {requestIfNeeded()}
                update(force:true)
            case "refresh":update(force:true)
            case "accessSettings":
                #if !CHECK
                guard sidebarOn else {return}
                if AXIsProcessTrusted() {
                    send("toast","已获得辅助功能权限，正在刷新…")
                    update(force:true)
                } else if !NSWorkspace.shared.open(URL(string:"x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!) {
                    send("toast","请手动打开「系统设置 → 隐私与安全性 → 辅助功能」。")
                }
                #endif
            case "revealApp":
                #if !CHECK
                guard sidebarOn else {return}
                NSWorkspace.shared.activateFileViewerSelecting([Bundle.main.bundleURL])
                #endif
            case "launchClient":openReal()
            case "open":openReal(focusOnly:true)
            default:break
            }
        } catch {if kind=="dropPart" {transfer=nil};send("error",error.localizedDescription)}
    }
    func read(_ url:URL,temporary:URL?=nil){
        token.cancel()
        let t=Token();token=t
        send("busy","正在读取文件…")
        DispatchQueue.global(qos:.userInitiated).async {
            defer { if let temporary {try? FileManager.default.removeItem(at:temporary)} }
            do {
                let payload=try Importer.read(url,progress:{msg in DispatchQueue.main.async{if !t.cancelled {self.send("busy",msg)}}},cancelled:{t.cancelled})
                DispatchQueue.main.async{if !t.cancelled {self.send("raw",payload)}}
            } catch {DispatchQueue.main.async{if !t.cancelled {self.send("error",error.localizedDescription)}}}
        }
    }
}
let app=NSApplication.shared
let controller=Controller()
app.delegate=controller
#if CHECK
app.setActivationPolicy(.accessory)
#else
app.setActivationPolicy(.regular)
#endif
app.run()
