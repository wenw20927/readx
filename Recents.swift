import Foundation
import AppKit
import ApplicationServices

typealias Dict = [String:Any]

func jsonObject(_ file:URL) -> Dict? {
    guard let data = try? Data(contentsOf:file) else {return nil}
    return try? JSONSerialization.jsonObject(with:data) as? Dict
}
func saveJSON(_ obj:Any,_ url:URL) throws {
    let data = try JSONSerialization.data(withJSONObject:obj, options:[.withoutEscapingSlashes])
    try data.write(to:url,options:.atomic)
    try? FileManager.default.setAttributes([.posixPermissions:0o600],ofItemAtPath:url.path)
}

enum Sidebar {
    static func safeTitle(_ title:String) -> Bool {
        guard !title.isEmpty,title.count<=55,!title.unicodeScalars.contains(where:{CharacterSet.controlCharacters.contains($0) || CharacterSet.newlines.contains($0)}) else {return false}
        return title.range(of:#"(?i)密码|密碼|口令|秘钥|密钥|验证码|驗證碼|身份[證证]|银行卡|助记词|私钥|password|passphrase|passwd|secret|auth[_ -]?token|access[_ -]?token|api[_ -]?key|bearer\s|sk-[a-zA-Z0-9_-]{10,}|https?://\S+[?&]"#, options:.regularExpression)==nil
    }
    static func requestAccess(){
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String:true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)
    }

    // Inspect only the left navigation column. Avoid the conversation pane
    // and text inputs. No screen captures, keyboard events or chat message reads.
    static func attribute(_ el:AXUIElement,_ key:String)->CFTypeRef? {
        var result:CFTypeRef?
        guard AXUIElementCopyAttributeValue(el,key as CFString,&result) == .success else {return nil}
        return result
    }
    static func point(_ el:AXUIElement) -> CGPoint? {
        guard let a = attribute(el,"AXPosition"), CFGetTypeID(a) == AXValueGetTypeID() else {return nil}
        var p = CGPoint.zero
        guard AXValueGetValue(a as! AXValue,.cgPoint,&p) else {return nil}
        return p
    }
    static func size(_ el:AXUIElement) -> CGSize? {
        guard let a=attribute(el,"AXSize"), CFGetTypeID(a)==AXValueGetTypeID() else {return nil}
        var s=CGSize.zero
        guard AXValueGetValue(a as! AXValue,.cgSize,&s) else {return nil}
        return s
    }
    struct Label {
        let top:CGFloat
        let left:CGFloat
        let name:String
        let role:String
    }
    private static let headings:Set<String> = [
        "最近","近期","最近任务","最近任務","最近聊天","最近对话","最近對話","最近使用","近期聊天","最近的聊天","最近的对话","最近的對話","你的聊天","您的聊天",
        "recent","recents","recent chats","recent tasks","recent conversations","your chats","chat history",
        "最近のチャット","最近の会話","最近のタスク","최근","최근 대화","최근 채팅","최근 작업",
        "récents","récentes","discussions récentes","conversations récentes","zuletzt","zuletzt verwendet","letzte chats",
        "recientes","chats recientes","conversaciones recientes","recentes","conversas recentes","recenti","chat recenti"
    ]
    private static let ignored:Set<String> = [
        "...","…","新建","搜索","搜尋","筛选","篩選","展开","展開","收起","collapse","expand","search","filter","more options",
        "打开对话选项","開啟對話選項","open conversation options","conversation options","chat options","options","menu","更多操作"
    ]
    private static let stops:Set<String> = [
        "设置","設定","settings","个人资料","個人資料","我的账户","我的帳戶","显示更多","顯示更多","查看更多",
        "show more","more","更多","帮助","說明","幫助","归档","封存","archived","projects","项目","專案","置顶","置頂","pinned",
        "help","profile","my account","プロジェクト","ピン留め","もっと見る","설정","프로젝트","더 보기",
        "paramètres","projets","einstellungen","projekte","ajustes","proyectos","configurações","projetos","impostazioni","progetti"
    ]
    private static let signIn:Set<String> = [
        "登录","登入","登陆","注册","註冊","登录 chatgpt","登入 chatgpt","log in","sign in","log in to chatgpt","sign up","sign up for free",
        "ログイン","로그인","se connecter","anmelden","iniciar sesión","entrar","accedi"
    ]
    static func isHeading(_ value:String) -> Bool {
        let label=value.lowercased().replacingOccurrences(of:#"[\s⌄▾›▸>→△▽·]+$"#,with:"",options:.regularExpression)
        return headings.contains(label)
    }
    static func recentSection(_ rows:[Label]) -> [String] {
        let sorted=rows.sorted{$0.top<$1.top}
        guard !sorted.contains(where:{signIn.contains($0.name.lowercased())}),
              let start=sorted.firstIndex(where:{isHeading($0.name)}) else {return []}
        let h=sorted[start]
        var result=[String](),y=h.top
        for row in sorted.dropFirst(start+1) {
            if row.top-y<12 || row.left>h.left+55 || row.left<h.left-32 {continue}
            let lower=row.name.lowercased()
            if isHeading(lower) || ignored.contains(lower) {continue}
            if stops.contains(lower) || row.role=="AXHeading" {break}
            if safeTitle(row.name), !result.contains(row.name) {result.append(row.name)}
            y=row.top
            if result.count==32 {break}
        }
        return result
    }

    // Only geometry, roles and visibility are consulted during discovery.
    // Title and URL access is deferred until a permitted target is established.
    protocol Item:Equatable {
        var frame:CGRect? {get}
        var children:[Self] {get}
        func value(_ key:String)->Any?
    }
    private struct Native: Item {
        let ref:AXUIElement
        static func ==(a:Native,b:Native)->Bool {CFEqual(a.ref,b.ref)}
        var frame:CGRect? {
            guard let p=point(ref),let s=size(ref) else {return nil}
            return CGRect(origin:p,size:s)
        }
        var children:[Native] {
            let refs=(attribute(ref,"AXVisibleChildren") as? [AXUIElement]) ??
                (attribute(ref,"AXChildren") as? [AXUIElement]) ?? []
            return refs.prefix(180).map{Native(ref:$0)}
        }
        func value(_ key:String)->Any? {attribute(ref,key)}
    }
    private static let excludedRoles:Set<String> = [
        "AXTextField","AXTextArea","AXSecureTextField","AXSearchField","AXImage","AXToolbar","AXMenu","AXMenuBar","AXSheet",
        "AXDialog","AXComboBox","AXTable","AXScrollBar","AXForm","AXLandmarkMain","AXDocumentArticle","AXRadioButton",
        "AXPopUpButton","AXCheckBox","AXMenuButton","AXTab","AXDisclosureGroup","AXWindow","AXPopover","AXDrawer"
    ]
    private static let excludedSubroles:Set<String> = [
        "AXLandmarkMain","AXLandmarkSearch","AXLandmarkForm","AXSecureTextField","AXDocumentArticle","AXDialog",
        "AXSearchField","AXApplicationDialog","AXApplicationAlert","AXTabButton","AXForm","AXLandmarkBanner"
    ]
    private static let columnRoles:Set<String> = [
        "AXGroup","AXList","AXScrollArea","AXNavigation","AXOutline","AXSplitGroup","AXTabGroup","AXLandmarkNavigation","AXSection"
    ]
    private static let textRoles:Set<String> = [
        "AXStaticText","AXHeading","AXButton","AXLink","AXDisclosureTriangle","AXListItem","AXRow"
    ]
    private static func metadata<T:Item>(_ node:T) -> (String,String)? {
        guard let role=node.value("AXRole") as? String,!excludedRoles.contains(role) else {return nil}
        let sub=node.value("AXSubrole") as? String ?? ""
        guard !excludedSubroles.contains(sub),node.value("AXHidden") as? Bool != true,
              node.value("AXVisible") as? Bool != false else {return nil}
        return (role,sub)
    }
    private static func title<T:Item>(_ node:T, staticText:Bool) -> String? {
        for attr in (staticText ? ["AXValue","AXTitle"]:["AXTitle","AXDescription"]) {
            if let text=(node.value(attr) as? String)?.trimmingCharacters(in:.whitespacesAndNewlines),!text.isEmpty {
                return safeTitle(text) ? text:nil
            }
        }
        return nil
    }
    private static func limitColumn(_ r:CGRect)->CGFloat { min(450,r.width*0.58) }
    private static func desktop<T:Item>(_ window:T,_ bounds:CGRect) -> [String] {
        let maxWidth=limitColumn(bounds)
        var labels=[Label](),budget=840
        let expires=Date().addingTimeInterval(1.8)
        func visit(_ node:T,_ depth:Int,_ column:CGRect?) {
            guard depth<44,budget>0,Date()<expires else {return}
            budget-=1
            guard let (role,_)=metadata(node) else {return}
            let f=node.frame
            let x=(f?.minX ?? bounds.minX)-bounds.minX
            if x>maxWidth || (column==nil && x>=84) {return}
            let y=(f?.minY ?? bounds.minY)-bounds.minY
            if let f,!f.isEmpty,!f.intersects(column ?? bounds) {return}
            var verified=column
            if verified==nil,columnRoles.contains(role),let rect=f,x >= -5,x<84,rect.width>=132,
               x+rect.width<=maxWidth+4,rect.height>=min(145,bounds.height*0.38) {
                verified=rect.intersection(bounds)
            }
            if let col=verified,textRoles.contains(role),let rect=f,
               x>=0,x<=100,y>=33,y<bounds.height-43,rect.height>0,rect.height<=50,
               rect.width>0,rect.width<=maxWidth+6,col.insetBy(dx:-6,dy:0).contains(CGPoint(x:rect.midX,y:rect.midY)),
               let label=title(node,staticText:role=="AXStaticText") {
                labels.append(Label(top:y,left:x,name:label,role:role))
            }
            if role=="AXStaticText" || (verified==nil && textRoles.contains(role)) {return}
            for child in node.children {visit(child,depth+1,verified)}
        }
        for child in window.children {visit(child,0,nil)}
        return recentSection(labels)
    }

    static func officialPage(_ url:URL) -> Bool {
        guard let c=URLComponents(url:url,resolvingAgainstBaseURL:false),
              c.scheme?.lowercased()=="https",c.host?.lowercased()=="chatgpt.com",
              c.user==nil,c.password==nil,c.port==nil || c.port==443,
              c.percentEncodedHost?.lowercased()=="chatgpt.com" else {return false}
        let path=c.path.lowercased().split(separator:"/")
        return !path.contains(where:{["auth","login","logout","signup","sign-in","sign-up","verify","onboarding"].contains($0)})
    }
    static func chatLink(_ url:URL) -> Bool {
        guard officialPage(url),let path=URLComponents(url:url,resolvingAgainstBaseURL:false)?.percentEncodedPath,
              !path.contains("//"),!path.contains("%") else {return false}
        let parts=path.split(separator:"/")
        guard parts.count>=2,parts[parts.count-2]=="c",let id=parts.last,id.count==36,
              UUID(uuidString:String(id)) != nil else {return false}
        return parts.count==2 || (parts.count>=4 && parts.first=="g" && !parts.contains(".") && !parts.contains(".."))
    }
    private static func url<T:Item>(_ node:T,allowRelative:Bool=false) -> URL? {
        let raw=node.value("AXURL")
        guard let s=(raw as? URL)?.absoluteString ?? raw as? String else {return nil}
        if allowRelative,s.hasPrefix("/"),!s.hasPrefix("//") {return URL(string:"https://chatgpt.com"+s)}
        return URL(string:s)
    }
    private static func webArea<T:Item>(_ window:T,_ bounds:CGRect)->T? {
        var areas=[T](), budget=370
        let expires=Date().addingTimeInterval(1.0)
        func visit(_ node:T,_ depth:Int) {
            guard depth<30,budget>0,areas.count<2,Date()<expires else {return}
            budget-=1
            guard let (role,_)=metadata(node) else {return}
            if let r=node.frame,!r.isEmpty,!r.intersects(bounds) {return}
            if role=="AXWebArea" {
                if let frame=node.frame,frame.intersection(bounds).width>=bounds.width*0.45,
                   frame.intersection(bounds).height>=170 {areas.append(node)}
                return
            }
            guard columnRoles.contains(role) || ["AXBrowser","AXLayoutArea","AXUnknown"].contains(role) else {return}
            for child in node.children {visit(child,depth+1)}
        }
        for item in window.children {visit(item,0)}
        return areas.count==1 && budget>0 && Date()<expires ? areas.first:nil
    }
    private static func webLinks<T:Item>(_ area:T,_ viewport:CGRect) -> [String] {
        var budget=760, rows=[(CGFloat,String)]()
        let deadline=Date().addingTimeInterval(1.7)
        let width=limitColumn(viewport)
        // AXLink often carries a description. Some versions expose its visible
        // text only in a separate AXStaticText child. Never descend into actions.
        func childTitle(_ node:T,_ clip:CGRect,_ depth:Int)->String? {
            guard depth<7,budget>0,Date()<deadline else {return nil}
            for child in node.children {
                budget-=1
                guard let (role,_)=metadata(child),let r=child.frame,r.intersects(clip) else {continue}
                if role=="AXStaticText",let t=title(child,staticText:true) {return t}
                if role=="AXGroup",let t=childTitle(child,clip,depth+1) {return t}
            }
            return nil
        }
        func visit(_ node:T,_ depth:Int,_ nav:CGRect?) {
            guard depth<40,budget>0,Date()<deadline else {return}
            budget-=1
            guard let (role,sub)=metadata(node),role != "AXWebArea" else {return}
            let frame=node.frame
            if let r=frame,!r.isEmpty,(r.minX>viewport.minX+width || !r.intersects(nav ?? viewport)) {return}
            var verified=nav
            if verified==nil,["AXNavigation","AXLandmarkNavigation"].contains(role) || sub=="AXLandmarkNavigation" {
                guard let f=frame,f.width>=100,f.width<=width+10,f.height>=80,
                      f.minX-viewport.minX>=(-6),f.minX-viewport.minX<90 else {return}
                verified=f.intersection(viewport)
            }
            if role=="AXLink" {
                guard let column=verified,let f=frame,f.width>0,f.height>0,f.height<85,
                      column.contains(CGPoint(x:f.midX,y:f.midY)),let href=url(node,allowRelative:true),chatLink(href),
                      let label=childTitle(node,f.intersection(column),0) ?? title(node,staticText:false),
                      !ignored.contains(label.lowercased()),!signIn.contains(label.lowercased()) else {return}
                rows.append((f.minY,label))
                return
            }
            if textRoles.contains(role) && role != "AXListItem" && role != "AXRow" {return}
            for child in node.children {visit(child,depth+1,verified)}
        }
        for child in area.children {visit(child,0,nil)}
        var seen=Set<String>()
        return Array(rows.sorted{$0.0<$1.0}.map{$0.1}.filter{seen.insert($0).inserted}.prefix(32))
    }
    static func scan<T:Item>(_ window:T,mode:String) -> ([String],String) {
        let app=mode=="desktop" ? "ChatGPT":mode=="safari" ? "Safari":"Chrome"
        guard window.value("AXRole") as? String=="AXWindow",
              window.value("AXMinimized") as? Bool != true,window.value("AXHidden") as? Bool != true,
              window.value("AXVisible") as? Bool != false,
              let bounds=window.frame,bounds.width>490,bounds.height>240 else {return ([],"请展开 \(app) 的当前窗口")}
        let found:[String]
        if mode=="desktop" {
            found=desktop(window,bounds)
        } else if mode=="safari" || mode=="chrome" {
            guard let area=webArea(window,bounds),let frame=area.frame,let page=url(area),officialPage(page) else {
                return ([],"请在 \(app) 当前标签页打开 https://chatgpt.com 并登录")
            }
            found=webLinks(area,frame.intersection(bounds))
            guard let active=webArea(window,bounds),active==area,url(active)==page else {
                return ([],"页面已切换，等待重新读取")
            }
        } else {return ([],"请选择同步来源")}
        return found.isEmpty ? ([],"请登录并展开 \(app) 当前窗口中的聊天侧栏") :
            (found,"已从 \(app) 当前侧栏同步 \(found.count) 个标题")
    }
    private static func selected(_ app:AXUIElement)->AXUIElement? {
        for key in ["AXFocusedWindow","AXMainWindow"] {
            var obj:CFTypeRef?
            let code=AXUIElementCopyAttributeValue(app,key as CFString,&obj)
            if code == .success,let obj,CFGetTypeID(obj)==AXUIElementGetTypeID() {return (obj as! AXUIElement)}
            if code != .noValue && code != .attributeUnsupported {return nil}
        }
        return nil
    }
    static func visibleTitles(_ mode:String) -> ([String],String) {
        let ids:[String]
        switch mode {
        case "desktop": ids=["com.openai.codex","com.openai.chat"]
        case "safari": ids=["com.apple.Safari"]
        case "chrome": ids=["com.google.Chrome"]
        default:return ([],"请选择同步来源")
        }
        guard AXIsProcessTrusted() else {return ([],"请在系统设置的「辅助功能」中允许 readx")}
        let apps=ids.flatMap{NSRunningApplication.runningApplications(withBundleIdentifier:$0)}.filter{!$0.isTerminated}
        let appName=mode=="desktop" ? "ChatGPT":mode=="chrome" ? "Chrome":"Safari"
        guard !apps.isEmpty else {return ([],"请打开 \(appName)")}
        guard let running=apps.first(where:{$0.isActive}) ?? (apps.count==1 ? apps.first:nil),!running.isHidden else {
            return ([],"请切换到要同步的 \(appName) 窗口")
        }
        let source=AXUIElementCreateApplication(running.processIdentifier)
        AXUIElementSetMessagingTimeout(source,0.25)
        guard let window=selected(source) else {return ([],"请打开 \(appName) 的主窗口")}
        let result=scan(Native(ref:window),mode:mode)
        guard !running.isTerminated,!running.isHidden,let current=selected(source),CFEqual(current,window) else {
            return ([],"窗口已切换，等待重新读取")
        }
        return result
    }
}
