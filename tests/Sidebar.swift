// Entirely synthetic AX tree. Never calls visibleTitles(), AXIsProcessTrusted()
// or any platform app/permission operation.
import Foundation
final class Node: Sidebar.Item {
    static func ==(lhs:Node,rhs:Node)->Bool { lhs===rhs }
    var frame:CGRect?
    var fields:[String:Any]
    var items:[Node]
    var children:[Node] {items}
    var onRead:((String)->Void)?
    var reads:[String]=[]
    func value(_ key:String)->Any? {reads.append(key);onRead?(key);return fields[key]}
    var privateRead:Bool {reads.contains(where:{["AXTitle","AXDescription","AXValue","AXURL"].contains($0)})}
    init(_ role:String,_ x:Int,_ y:Int,_ w:Int,_ h:Int,_ title:String?=nil,_ children:[Node]=[],sub:String?=nil,url:String?=nil) {
        fields=["AXRole":role]
        fields["AXSubrole"]=sub
        fields["AXURL"]=url
        fields[role=="AXStaticText" ? "AXValue":"AXTitle"]=title
        frame=CGRect(x:x,y:y,width:w,height:h)
        items=children
    }
}

func testSidebar() {
    func window(_ nodes:[Node])->Node {Node("AXWindow",0,0,1200,800,nil,nodes)}
    func text(_ s:String,_ y:Int,_ x:Int=16)->Node {Node("AXStaticText",x,y,195,22,s)}
    func desktop(_ children:[Node])->Node {window([Node("AXGroup",0,0,258,800,nil,children)])}
    func rows(_ n:Node,_ mode:String="desktop")->[String] {Sidebar.scan(n,mode:mode).0}
    let first=text("第一条",260),second=text("第二条",310)
    let hidden=text("旧窗口",295);hidden.fields["AXHidden"]=true
    let blocked=text("登录表单",365)
    let form=Node("AXTextField",5,332,245,70,"表单内容",[blocked])
    let main=text("聊天内文",500),mainGroup=Node("AXGroup",0,0,258,750,nil,[main],sub:"AXLandmarkMain")
    let login=Node("AXButton",20,180,180,30,"Log in")
    let body=text("正文",360,320)
    let root=desktop([second,first,text("最近",225),text("第一条",259),text("更多",420),text("不应出现",462),text("密码提示",340),text("用户账户",777),hidden,form,mainGroup,body])
    check("desktop titles safely sorted",rows(root)==["第一条","第二条"])
    check("desktop hidden, main, form and body untouched",![hidden,blocked,form,main,body].contains(where:{$0.privateRead}))
    check("signed out even with stale titles",rows(desktop([login,text("Recents",205),first])).isEmpty)
    check("collapsed column",rows(window([Node("AXGroup",0,0,70,720,nil,[text("最近",200),first])])).isEmpty)
    check("full pane never treated as sidebar",rows(window([Node("AXGroup",0,0,1200,750,nil,[text("最近",200),first])])).isEmpty)
    check("no fallback to embedded old window",rows(window([root])).isEmpty)
    check("empty section",rows(desktop([text("Recents",220)])).isEmpty)
    for h in ["最近", "最近任務", "最近對話", "最近使用","Recent chats", "Recents", "Recent tasks", "最近のチャット", "최근 대화", "Conversaciones recientes","Conversations récentes","Letzte Chats"] {
        check(h,rows(desktop([text(h,210),first,second]))==["第一条","第二条"])
    }
    root.fields["AXMinimized"]=true
    check("minimized",rows(root).isEmpty)
    root.fields["AXMinimized"]=nil
    root.fields["AXVisible"]=false
    check("hidden",rows(root).isEmpty)
    let base="https://chatgpt.com"
    let uuid="00000000-0000-4000-8000-000000000001"
    let path="/c/"+uuid
    func link(_ s:String,_ y:Int,_ url:String)->Node {Node("AXLink",18,y,202,28,s,[],url:url)}
    func nav(_ kids:[Node])->Node {Node("AXGroup",0,100,248,670,nil,kids,sub:"AXLandmarkNavigation")}
    func page(_ nodes:[Node],_ u:String?=base)->Node {Node("AXWebArea",0,80,1200,720,nil,nodes,url:u)}
    let wrong=link("错误域名",260,"https://elsewhere.invalid"+path)
    let notNav=link("不在导航中",290,base+path)
    let notMain=link("正文里的聊天链接",320,base+path)
    let mainWrapper=Node("AXGroup",0,90,250,670,nil,[nav([notMain])],sub:"AXLandmarkMain")
    let operation=Node("AXButton",23,159,180,30,"Open conversation options")
    let webField=Node("AXTextArea",8,330,200,65,"正文输入框")
    let address=Node("AXTextField",7,5,700,36,"地址栏")
    let addressBar=Node("AXToolbar",0,0,1200,78,"地址栏面板",[address])
    let offscreen=link("滚出视口",900,base+path)
    let valid=link("上次对话",245,base+path+"?model=example")
    let top=link("本次对话",190,"/g/g-abc/c/"+uuid)
    let child=link("",410,path)
    child.items=[Node("AXButton",20,410,25,22,"更多操作"),text("子标题",415,24)]
    let section=nav([valid,operation,webField,top,link("本次对话",220,path),child,wrong,offscreen,link("API key",330,path),link("非对话",369,"/settings"),link("操作按钮",455,"/c/new")])
    let visible=page([section,notNav,mainWrapper])
    let old=page([nav([link("前一标签",250,path)])]);old.fields["AXVisible"]=false
    let browser=window([addressBar,old,visible])
    for mode in ["chrome","safari"] {
        check("browser "+mode,rows(browser,mode)==["本次对话","上次对话","子标题"])
        check("ambiguous pages",rows(window([visible,page([section])]),mode).isEmpty)
        check("no current document",rows(window([old]),mode).isEmpty)
        check("missing AXURL",rows(window([page([section],nil)]),mode).isEmpty)
        check("visible logged out",rows(window([page([section],base+"/auth/login")]),mode).isEmpty)
        check("missing nav",rows(window([page([notNav])]),mode).isEmpty)
    }
    check("no hidden, body, form or button reads",![old,offscreen,address,addressBar,operation,webField,notMain,notNav,child.items[0]].contains(where:{$0.privateRead}))
    check("disallowed link queried only for URL",!wrong.reads.contains("AXTitle"))
    for u in ["http://chatgpt.com","https://chatgpt.com.evil.invalid","https://chatgpt.com@other.invalid","https://someone@chatgpt.com","https://chatgpt.com:8443","https://www.chatgpt.com","https://chat.openai.com","file:///chatgpt.com","https://evil.invalid/?target=https://chatgpt.com","https://chatgpt.com/auth/login","https://chatgpt.com/signup","https://chatgpt.com/verify"] {
        let forbidden=link("不可见",180,path)
        check("reject "+u,rows(window([page([nav([forbidden])],u)]),"chrome").isEmpty && forbidden.reads.isEmpty)
    }
    for p in ["/share/"+uuid, "/c", "/c/not-a-uuid", "/c/"+uuid+"/edit","/settings/c/"+uuid, "/g/c/"+uuid, "/c//"+uuid, "/c/"+uuid+"/other"] {
        check("reject malformed link "+p,!Sidebar.chatLink(URL(string:base+p)!))
    }
    for p in [path, "/g/g-sample/c/"+uuid, "/g/g-project/project/c/"+uuid, path+"/",path+"?model=example"] {
        check("allow "+p,Sidebar.chatLink(URL(string:base+p)!))
    }
    let replacement=page([nav([link("新窗口",225,path)])])
    let switching=window([visible])
    valid.onRead={key in if key=="AXTitle" {switching.items=[replacement]}}
    check("discard scan after tab replacement",rows(switching,"chrome").isEmpty)
    valid.onRead=nil
    check("new browser snapshot",rows(switching,"chrome")==["新窗口"])
    replacement.fields["AXURL"]=base+"/logout"
    check("no previous state after logout",rows(switching,"chrome").isEmpty)
}
