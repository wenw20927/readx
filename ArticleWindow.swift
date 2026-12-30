import AppKit
import WebKit

// A visible, isolated browser for public WeChat pages that need user interaction.
// No application message handler, shared cookies, or file URL privileges.
final class ArticleWindow:NSObject,WKNavigationDelegate {
    let sheet:NSWindow
    let page:WKWebView
    let source:URL
    let finish:(Dict?)->Void
    let hint=NSTextField(labelWithString:"正在打开微信公众平台…")
    init(url:URL,parent:NSWindow,done:@escaping(Dict?)->Void){
        source=url;finish=done
        let size=CGSize(width:min(760,parent.frame.width-34),height:min(710,parent.frame.height-78))
        sheet=NSWindow(contentRect:NSRect(origin:.zero,size:size),styleMask:[.titled],backing:.buffered,defer:false)
        let cfg=WKWebViewConfiguration()
        cfg.websiteDataStore = .nonPersistent()
        cfg.preferences.javaScriptCanOpenWindowsAutomatically=false
        page=WKWebView(frame:NSRect(x:0,y:58,width:size.width,height:size.height-58),configuration:cfg)
        super.init()
        sheet.title="微信公众平台  ·  mp.weixin.qq.com"
        sheet.isReleasedWhenClosed=false
        let v=sheet.contentView!
        v.addSubview(page)
        page.navigationDelegate=self
        hint.frame=NSRect(x:18,y:11,width:size.width-298,height:36)
        hint.maximumNumberOfLines=2;hint.lineBreakMode = .byWordWrapping
        hint.font = .systemFont(ofSize:12)
        hint.textColor = .secondaryLabelColor
        v.addSubview(hint)
        for (title,x,w,action) in [("浏览器打开",276,100,#selector(external)),("取消",170,65,#selector(close)),("提取正文",103,89,#selector(extract))] {
            let b=NSButton(title:title,target:self,action:action)
            b.frame=NSRect(x:size.width-CGFloat(x),y:13,width:CGFloat(w),height:32)
            b.bezelStyle = .rounded
            if title=="提取正文" {b.keyEquivalent="\r"}
            if title=="取消" {b.keyEquivalent="\u{1b}"}
            v.addSubview(b)
        }
        parent.beginSheet(sheet)
        page.load(URLRequest(url:url,cachePolicy:.reloadIgnoringLocalCacheData,timeoutInterval:25))
    }
    func webView(_ webView:WKWebView,decidePolicyFor action:WKNavigationAction,decisionHandler:@escaping(WKNavigationActionPolicy)->Void){
        let url=action.request.url
        let remote=url?.scheme=="https" && url?.user==nil && url?.password==nil && (url?.port==nil || url?.port==443)
        let allowed=remote && (action.targetFrame?.isMainFrame==false || url?.host?.lowercased()=="mp.weixin.qq.com")
        if !allowed && action.targetFrame?.isMainFrame==true {hint.stringValue="仅支持微信公众平台文章，可在浏览器打开后复制正文。"}
        decisionHandler(allowed ? .allow:.cancel)
    }
    func webView(_ webView:WKWebView,didFinish navigation:WKNavigation!) {
        hint.stringValue="如需验证，请在上方网页完成。看到文章后点击「提取正文」。"
    }
    func webView(_ webView:WKWebView,didFailProvisionalNavigation navigation:WKNavigation!,withError error:Error){
        hint.stringValue="网页无法打开，可在浏览器打开原文后复制粘贴。"
    }
    @objc func external(){NSWorkspace.shared.open(source)}
    @objc func close(){end(nil)}
    func end(_ payload:Dict?){
        guard let parent=sheet.sheetParent else {return}
        page.stopLoading();page.navigationDelegate=nil
        parent.endSheet(sheet);finish(payload)
    }
    @objc func extract(){
        guard Article.valid(page.url) else {hint.stringValue="请等到微信文章显示后再提取，也可以复制并粘贴正文。";return}
        let script="""
          const el=document.querySelector('#js_content,.rich_media_content,[itemprop="articleBody"],article');
          const h=document.querySelector('#activity-name,.rich_media_title,h1');
          if(!el||!el.innerText.trim())return {};
          return {title:(h?.innerText||document.title||'').trim().slice(0,150),body:el.innerText};
          """
        page.callAsyncJavaScript(script,arguments:[:],in:nil,in:.defaultClient){[weak self] result in
            guard let self else {return}
            guard Article.valid(self.page.url), case .success(let value)=result, let json=value as? Dict,let body=json["body"] as? String,!body.isEmpty else {
                self.hint.stringValue="没有读到正文。请确认文章已显示，或复制后改用「粘贴正文」。";return
            }
            self.end(["kind":"plain","title":json["title"] as? String ?? "微信文章","body":body])
        }
    }
}
