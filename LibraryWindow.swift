import AppKit
import WebKit

// The remote session has no access to the reader's WKScriptMessageHandler,
// local files, cookie store, or readx state. Never evaluate scripts in it.
final class LibraryWindow:NSObject,WKNavigationDelegate,WKDownloadDelegate {
    enum Result {case closed, choose, book(URL,URL)}
    static let start=URL(string:"https://zlib.ch/")!
    let sheet:NSWindow, page:WKWebView, demo:Bool
    private weak var parent:NSWindow?
    private let done:(Result)->Void
    private let address=NSTextField(labelWithString:"")
    private let hint=NSTextField(wrappingLabelWithString:"")
    private let bar=NSProgressIndicator()
    private let backButton=NSButton(), forwardButton=NSButton()
    private var stopButton:NSButton!
    private var current:WKDownload?
    private var file:URL?, folder:URL?, tick:Timer?
    private var navigationCode=0
    private var trusted=Set(["zlib.ch"])
    private var closed=false
    private var observing:NSKeyValueObservation?
    private var starting:URL { Self.start }
    init(parent:NSWindow,demo:Bool,done:@escaping(Result)->Void) {
        self.parent=parent;self.demo=demo;self.done=done
        let w=min(1050,parent.frame.width-32), h=min(745,parent.frame.height-38)
        sheet=NSWindow(contentRect:NSRect(x:0,y:0,width:w,height:h),styleMask:[.titled],backing:.buffered,defer:false)
        sheet.isReleasedWhenClosed=false
        sheet.title=demo ? "体验样书下载  ·  readx":"在线找书  ·  临时会话"
        let config=WKWebViewConfiguration()
        config.websiteDataStore = .nonPersistent()
        config.preferences.javaScriptCanOpenWindowsAutomatically=false
        config.preferences.isFraudulentWebsiteWarningEnabled=true
        page=WKWebView(frame:NSRect(x:0,y:58,width:w,height:h-105),configuration:config)
        super.init()
        page.navigationDelegate=self
        page.allowsBackForwardNavigationGestures=true
        let view=sheet.contentView!
        view.addSubview(page)
        func button(_ label:String,_ left:CGFloat,_ bottom:CGFloat,_ width:CGFloat,_ action:Selector,_ item:NSButton=NSButton())->NSButton {
            item.title=label;item.target=self;item.action=action;item.bezelStyle = .rounded
            item.frame=NSRect(x:left,y:bottom,width:width,height:30)
            view.addSubview(item);return item
        }
        if !demo {
            _=button("‹",9,h-39,38,#selector(back),backButton)
            _=button("›",48,h-39,38,#selector(forward),forwardButton)
            backButton.isEnabled=false;forwardButton.isEnabled=false
            backButton.toolTip="后退";forwardButton.toolTip="前进"
            _=button("刷新",90,h-39,60,#selector(refresh))
        }
        address.frame=NSRect(x:demo ? 18:159,y:h-33,width:w-(demo ? 152:274),height:19)
        address.font = .systemFont(ofSize:13,weight:.medium)
        address.lineBreakMode = .byTruncatingMiddle;address.maximumNumberOfLines=1
        address.stringValue=demo ? "本地演示 · 无需登录":"zlib.ch"
        address.isSelectable=true
        view.addSubview(address)
        let quit=button(demo ? "返回":"结束会话",w-103,h-39,92,#selector(close))
        quit.keyEquivalent="\u{1b}"
        hint.frame=NSRect(x:17,y:8,width:w-(demo ? 35:269),height:39)
        hint.font = .systemFont(ofSize:12);hint.textColor = .secondaryLabelColor
        hint.maximumNumberOfLines=2;hint.lineBreakMode = .byWordWrapping
        view.addSubview(hint)
        if !demo {
            _=button("浏览器打开",w-245,14,103,#selector(external))
            _=button("导入已下载文件…",w-139,14,129,#selector(choose))
        }
        stopButton=button("取消下载",w-112,14,100,#selector(stop))
        stopButton.isHidden=true
        bar.frame=NSRect(x:0,y:54,width:w,height:5)
        bar.style = .bar;bar.controlSize = .small;bar.isIndeterminate=false
        bar.minValue=0;bar.maxValue=1;bar.isHidden=true;view.addSubview(bar)
        observing=page.observe(\.url,options:[.new]){[weak self] _,_ in
            DispatchQueue.main.async {self?.updateAddress()}
        }
    }
    func show(){
        guard let parent else {return}
        parent.beginSheet(sheet)
        if demo {
            guard let url=Bundle.main.url(forResource:"Sample",withExtension:"html"),
                  let html=try? String(contentsOf:url,encoding:.utf8) else {message("未找到样书页面。");return}
            page.loadHTMLString(html,baseURL:nil)
            return
        }
        message("正在打开第三方网站。请在登录前核对上方域名。")
        page.load(URLRequest(url:starting,cachePolicy:.reloadIgnoringLocalCacheData,timeoutInterval:30))
    }
    private func updateAddress(){
        backButton.isEnabled=page.canGoBack;forwardButton.isEnabled=page.canGoForward
        if !demo,let host=page.url?.host?.lowercased(){address.stringValue=host}
    }
    private func message(_ text:String,_ issue:Bool=false){
        hint.textColor = issue ? .systemRed:.secondaryLabelColor
        hint.stringValue=text;hint.toolTip=text
    }
    @objc private func back(){if current==nil {page.goBack()}}
    @objc private func forward(){if current==nil {page.goForward()}}
    @objc private func refresh(){
        guard current==nil else {return}
        if let url=page.url,allowed(url){page.reload()} else {page.load(URLRequest(url:starting))}
    }
    @objc private func external(){NSWorkspace.shared.open(starting)}
    @objc private func choose(){if current==nil {end(.choose)}}
    @objc func close(){end(.closed)}
    @objc private func stop(){cancelTransfer();message("下载已取消。")}
    private func end(_ result:Result) {
        guard !closed else {return}
        closed=true
        cancelTransfer();observing=nil;page.navigationDelegate=nil;page.stopLoading()
        parent?.endSheet(sheet);done(result)
    }
    private func allowed(_ url:URL)->Bool {
        return !demo && url.scheme?.lowercased()=="https" && url.user==nil && url.password==nil &&
            (url.port==nil || url.port==443) && url.host?.isEmpty==false
    }
    private func confirm(title:String,detail:String,action:String,_ reply:@escaping(Bool)->Void){
        guard !closed,sheet.attachedSheet==nil else {reply(false);return}
        let alert=NSAlert()
        alert.messageText=title;alert.informativeText=detail
        alert.addButton(withTitle:action)
        alert.addButton(withTitle:"取消").keyEquivalent="\u{1b}"
        alert.beginSheetModal(for:sheet){[weak self] choice in
            reply(choice == .alertFirstButtonReturn && self?.closed==false)
        }
    }
    private func approve(_ url:URL,_ reply:@escaping(Bool)->Void){
        guard allowed(url),let host=url.host?.lowercased() else {reply(false);return}
        if trusted.contains(host){reply(true);return}
        confirm(title:"是否打开新的域名？",detail:"网页将转到 "+host+"。readx 无法核实网站归属。请自行确认域名后再登录，切勿在陌生页面复用密码。",action:"继续访问"){[weak self] yes in
            if yes {self?.trusted.insert(host)}
            else {self?.message("已取消跳转。可以结束会话或使用浏览器。")}
            reply(yes)
        }
    }
    // All requests remain in WebKit. No forwarding of cookies, tokens, or form fields.
    func webView(_ web:WKWebView,decidePolicyFor action:WKNavigationAction,decisionHandler:@escaping(WKNavigationActionPolicy)->Void){
        guard let u=action.request.url,!closed else {decisionHandler(.cancel);return}
        if u.absoluteString=="about:blank"{decisionHandler(.allow);return}
        if u.scheme=="blob",action.shouldPerformDownload {
            decisionHandler(current==nil ? .download:.cancel);return
        }
        guard allowed(u) else {decisionHandler(.cancel);return}
        if action.targetFrame?.isMainFrame==false && !action.shouldPerformDownload {decisionHandler(.allow);return}
        approve(u){[weak self] yes in
            guard let self,yes,!self.closed else {decisionHandler(.cancel);return}
            if action.shouldPerformDownload {decisionHandler(self.current==nil ? .download:.cancel);return}
            if action.targetFrame==nil {
                decisionHandler(.cancel)
                if self.current==nil {web.load(action.request)}
            } else {decisionHandler(.allow)}
        }
    }
    func webView(_ web:WKWebView,decidePolicyFor response:WKNavigationResponse,decisionHandler:@escaping(WKNavigationResponsePolicy)->Void){
        let r=response.response
        guard let url=r.url,!closed else {decisionHandler(.cancel);return}
        if demo && url.absoluteString=="about:blank"{decisionHandler(.allow);return}
        guard allowed(url) else {decisionHandler(.cancel);return}
        let http=r as? HTTPURLResponse
        let mime=r.mimeType?.lowercased() ?? ""
        let code=http?.statusCode ?? 200
        let attachment=http?.value(forHTTPHeaderField:"Content-Disposition")?.lowercased().contains("attachment")==true
        let shouldDownload=attachment || BookDownload.handles(mime:mime) || !response.canShowMIMEType ||
            (mime=="text/plain" && ["txt","md","markdown"].contains(url.pathExtension.lowercased()))
        if !response.isForMainFrame && !attachment {decisionHandler(.allow);return}
        if shouldDownload {
            guard (200..<300).contains(code),current==nil else {decisionHandler(.cancel);return}
            decisionHandler(.download);return
        }
        navigationCode=code
        approve(url){ok in decisionHandler(ok ? .allow:.cancel)}
    }
    func webView(_ webView:WKWebView,didFinish navigation:WKNavigation!){
        updateAddress()
        if current != nil {return}
        if demo {message("样书仅在本机处理，下载后将自动打开正文。");return}
        if navigationCode>=400 {message("网站返回 HTTP "+String(navigationCode)+"。请按页面提示完成验证，或使用浏览器打开后导入文件。");return}
        message("请核对上方域名，在网站内登录、搜索，选择你有权下载的书。关闭窗口后结束登录。")
    }
    private func failure(_ error:Error) {
        let e=error as NSError
        if closed || e.code==NSURLErrorCancelled || (e.domain=="WebKitErrorDomain" && e.code==102) || current != nil{return}
        message("网页暂时无法打开。可刷新，或点「浏览器打开」后导入已下载的文件。",true)
    }
    func webView(_ webView:WKWebView,didFailProvisionalNavigation navigation:WKNavigation!,withError error:Error){failure(error)}
    func webView(_ webView:WKWebView,didFail navigation:WKNavigation!,withError error:Error){failure(error)}
    func webViewWebContentProcessDidTerminate(_ webView:WKWebView){
        cancelTransfer();message("网页已停止响应。请关闭后重新打开。",true)
    }
    func webView(_ webView:WKWebView,navigationAction:WKNavigationAction,didBecome download:WKDownload){attach(download)}
    func webView(_ webView:WKWebView,navigationResponse:WKNavigationResponse,didBecome download:WKDownload){attach(download)}
    private func attach(_ d:WKDownload){
        guard !closed,current==nil else {d.cancel(nil);return}
        current=d;d.delegate=self
        message("正在获取文件信息…")
    }
    func download(_ download:WKDownload,willPerformHTTPRedirection response:HTTPURLResponse,newRequest request:URLRequest,decisionHandler:@escaping(WKDownload.RedirectPolicy)->Void) {
        guard current===download,let url=request.url else {decisionHandler(.cancel);return}
        approve(url){ok in decisionHandler(ok ? .allow:.cancel)}
    }
    func download(_ download:WKDownload,decideDestinationUsing response:URLResponse,suggestedFilename:String,completionHandler:@escaping(URL?)->Void){
        guard current===download,!closed else {completionHandler(nil);return}
        do {
            guard let url=response.url,allowed(url) || url.scheme=="blob" else {throw Problem("已拒绝不支持的下载地址。")}
            if let http=response as? HTTPURLResponse,!(200..<300).contains(http.statusCode) {throw Problem("网站未返回有效的书籍文件。")}
            let filename=try BookDownload.filename(suggested:suggestedFilename,mime:response.mimeType)
            let capacity=min(BookDownload.limit,["epub","pdf"].contains((filename as NSString).pathExtension.lowercased()) ? BookDownload.limit:60*1024*1024)
            let expected=response.expectedContentLength
            guard expected<=capacity else {throw Problem("文件过大。PDF 和 EPUB 最大 300 MB，其他文件最大 60 MB。")}
            let take: (Bool)->Void = {[weak self,weak download] ok in
                guard let self,let download, self.current===download,!self.closed else {completionHandler(nil);return}
                guard ok else {completionHandler(nil);self.reset();self.message("已取消下载。");return}
                do {
                    let fm=FileManager.default
                    let dir=fm.temporaryDirectory.appendingPathComponent("readx-book-"+UUID().uuidString,isDirectory:true)
                    try fm.createDirectory(at:dir,withIntermediateDirectories:false,attributes:[.posixPermissions:0o700])
                    let target=dir.appendingPathComponent(filename)
                    self.folder=dir;self.file=target
                    self.bar.isHidden=false
                    self.stopButton.isHidden=false
                    self.stopButton.frame.origin.x=self.sheet.contentView!.bounds.width-(self.demo ? 112:351)
                    self.hint.frame.size.width=self.sheet.contentView!.bounds.width-(self.demo ? 134:370)
                    self.message("正在下载 "+filename)
                    self.tick=Timer.scheduledTimer(withTimeInterval:0.15,repeats:true){[weak self] _ in self?.updateProgress(maximum:capacity)}
                    completionHandler(target)
                } catch {completionHandler(nil);self.reset();self.message("无法创建临时文件，请检查本机剩余空间。",true)}
            }
            if demo {take(true);return}
            let host=url.host ?? page.url?.host ?? "当前网页"
            let size=expected>0 ? ByteCountFormatter.string(fromByteCount:expected,countStyle:.file):"大小未知"
            confirm(title:"下载并加入项目？",detail:filename+"  ·  "+size+"\n来源  "+host+"\n\n仅导入你有权下载的内容。提取正文后会清理临时文件并结束本次网页会话。",action:"下载并导入",take)
        } catch {
            completionHandler(nil);reset();message(error.localizedDescription,true)
        }
    }
    private func updateProgress(maximum:Int64){
        guard let d=current else {return}
        let p=d.progress
        if p.completedUnitCount>maximum || p.totalUnitCount>maximum {cancelTransfer();message("文件超过导入上限。",true);return}
        bar.doubleValue=p.fractionCompleted
        let progress=p.totalUnitCount>0 ? "\(Int(100*p.fractionCompleted))%":ByteCountFormatter.string(fromByteCount:max(0,p.completedUnitCount),countStyle:.file)
        message("下载中  "+progress)
    }
    func downloadDidFinish(_ download:WKDownload){
        guard current===download,let file,let folder else {return}
        do {
            try BookDownload.validate(file)
            self.folder=nil;self.file=nil;self.current=nil
            end(.book(file,folder))
        } catch {reset();message(error.localizedDescription,true)}
    }
    func download(_ download:WKDownload,didFailWithError error:Error,resumeData:Data?){
        guard current===download else {return}
        reset();message("下载未完成。请检查网络和网站登录状态，或在浏览器中下载后导入。",true)
    }
    private func cancelTransfer(){
        let d=current;d?.delegate=nil;d?.cancel(nil);reset()
    }
    private func reset(){
        tick?.invalidate();tick=nil
        current=nil;bar.isHidden=true;bar.doubleValue=0;stopButton.isHidden=true
        hint.frame.size.width=sheet.contentView!.bounds.width-(demo ? 35:269)
        if let folder {try? FileManager.default.removeItem(at:folder)}
        folder=nil;file=nil
    }
}
