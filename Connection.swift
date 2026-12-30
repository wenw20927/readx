import AppKit
import WebKit

// A refresh only sees the chosen application's current sidebar. A changed
// source, user session, or foreground activation invalidates pending results.
extension Controller {
    static let modes:Set<String>=["desktop","safari","chrome"]
    static func persisted(_ input:Dict)->Dict {
        // Explicit allow-list. Never persist titles, a selected remote title,
        // UI snapshots, connected-account metadata, URLs or an old fallback list.
        let keys:Set<String>=["books","current","positions","font","bookmarks","right","noSide","blank","sync","mode","profile","prefsVersion"]
        var output=input.filter{keys.contains($0.key)}
        let legacy=(input["prefsVersion"] as? Int ?? 0)<1
        if legacy {output.removeValue(forKey:"profile")}
        output["prefsVersion"]=1
        if !modes.contains(input["mode"] as? String ?? "") {output["mode"]="desktop"}
        output["sync"]=input["sync"] as? Bool ?? false
        return output
    }
    var sourceIDs:[String] {
        switch mode {
        case "safari":return ["com.apple.Safari"]
        case "chrome":return ["com.google.Chrome"]
        default:return ["com.openai.codex","com.openai.chat"]
        }
    }
    func beginSession() {
        let initial=Self.persisted(jsonObject(meta) ?? [:])
        var saved=initial
        if saved["blank"]==nil {saved["blank"]=true}
        mode=saved["mode"] as? String ?? "desktop"
        sidebarOn=saved["sync"] as? Bool ?? false
        loaded=true
        generation &+= 1
        send("init",["saved":saved] as Dict)
        timer?.invalidate()
        #if !CHECK
        if sidebarOn && !AXIsProcessTrusted() && !UserDefaults.standard.bool(forKey:"readxRequestedAX.v3") {
            requestIfNeeded()
        }
        if sidebarOn && AXIsProcessTrusted() && mode=="desktop" &&
            sourceIDs.allSatisfy({NSRunningApplication.runningApplications(withBundleIdentifier:$0).isEmpty}) {
            openReal(activate:false)
        }
        timer=Timer.scheduledTimer(withTimeInterval:4,repeats:true){[weak self] _ in self?.update()}
        #endif
        update()
    }
    func requestIfNeeded(){
        #if !CHECK
        if sidebarOn && !AXIsProcessTrusted() {
            UserDefaults.standard.set(true,forKey:"readxRequestedAX.v3")
            Sidebar.requestAccess()
        }
        #endif
    }
    func watchSession() {
        #if !CHECK
        let nc=NSWorkspace.shared.notificationCenter
        for n in [NSWorkspace.sessionDidResignActiveNotification,NSWorkspace.willSleepNotification] {
            nc.addObserver(self,selector:#selector(suspendReads),name:n,object:nil)
        }
        for n in [NSWorkspace.sessionDidBecomeActiveNotification,NSWorkspace.didWakeNotification] {
            nc.addObserver(self,selector:#selector(resumeReads),name:n,object:nil)
        }
        for n in [NSWorkspace.didLaunchApplicationNotification, NSWorkspace.didTerminateApplicationNotification,NSWorkspace.didHideApplicationNotification] {
            nc.addObserver(self,selector:#selector(clientChanged(_:)),name:n,object:nil)
        }
        #endif
    }
    @objc func suspendReads(){suspended=true;invalidateSnapshot()}
    @objc func resumeReads(){suspended=false;update(force:true)}
    @objc func clientChanged(_ note:Notification){
        guard let app=note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
              let id=app.bundleIdentifier,sourceIDs.contains(id),sidebarOn else {return}
        invalidateSnapshot();update()
    }
    func invalidateSnapshot(){
        generation &+= 1
        if loaded {send("clearRecent",true)}
    }
    func update(force:Bool=false){
        guard loaded,!suspended else {return}
        if force {invalidateSnapshot()}
        guard sidebarOn else {return}
        if syncing {refreshPending=true;return}
        syncing=true
        let key=generation,source=mode
        DispatchQueue.global(qos:.utility).async {
            #if CHECK
            let permitted=false
            let result:([String],String)=([],"隔离测试")
            #else
            let result=Sidebar.visibleTitles(source)
            let permitted=AXIsProcessTrusted()
            #endif
            DispatchQueue.main.async {
                self.syncing=false
                let again=self.refreshPending
                self.refreshPending=false
                if self.loaded && !self.suspended && self.sidebarOn && source==self.mode && key==self.generation {
                    self.send("recent",["mode":source,"live":permitted ? result.0:[],"permission":permitted,"status":result.1] as Dict)
                }
                if again {self.update()}
            }
        }
    }
    func openReal(activate:Bool=true,focusOnly:Bool=false){
        #if !CHECK
        let ws=NSWorkspace.shared
        let existing=sourceIDs.flatMap{NSRunningApplication.runningApplications(withBundleIdentifier:$0)}.first
        if let existing,focusOnly {existing.activate();return}
        let appURL=existing?.bundleURL ?? sourceIDs.compactMap{ws.urlForApplication(withBundleIdentifier:$0)}.first
        guard let appURL else {
            if activate {send("toast","没有找到所选应用，请在连接设置中切换来源。")}
            return
        }
        let cfg=NSWorkspace.OpenConfiguration()
        cfg.activates=activate;cfg.createsNewApplicationInstance=false
        if mode=="desktop" {
            ws.openApplication(at:appURL,configuration:cfg){[weak self] _,error in
                DispatchQueue.main.async {
                    if error != nil {self?.send("toast","打开 ChatGPT 失败，请检查应用是否已安装。")}
                    self?.update(force:true)
                }
            }
        } else {
            ws.open([URL(string:"https://chatgpt.com/")!],withApplicationAt:appURL,configuration:cfg){[weak self] _, error in
                if error != nil {DispatchQueue.main.async {self?.send("toast","无法打开所选浏览器。")}}
            }
        }
        #endif
    }
}
