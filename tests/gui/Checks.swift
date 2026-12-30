import Foundation
import AppKit
import WebKit

extension Controller {
    @MainActor func snap(_ view:WKWebView,_ name:String) async throws {
        let img=try await view.takeSnapshot(configuration:nil)
        guard let tiff=img.tiffRepresentation,let rep=NSBitmapImageRep(data:tiff),
              let png=rep.representation(using:.png,properties:[:]) else {throw Problem("截图失败")}
        try png.write(to:data.appendingPathComponent(name+".png"))
    }
    func runChecks(){
        Task { @MainActor in
            func delay(_ seconds:Double) async {try? await Task.sleep(nanoseconds:UInt64(seconds*1e9))}
            @MainActor func js(_ script:String) async throws -> String {
                return try await withCheckedThrowingContinuation{ continuation in
                    web.callAsyncJavaScript(script,arguments:[:],in:nil,in:.page){result in
                        switch result {
                        case .success(let value):continuation.resume(returning:String(describing:value))
                        case .failure(let error):continuation.resume(throwing:error)
                        }
                    }
                }
            }
            @MainActor func test(_ name:String) async throws{
                let url=Bundle.main.resourceURL!.appendingPathComponent(name+".js")
                let result=try await js(String(contentsOf:url,encoding:.utf8))
                print(name,result)
            }
            do {
                await delay(0.85)
                try await snap(web,"home")
                try await test("privacy")
                try await test("disk")
                await delay(0.35)
                guard let settings=jsonObject(meta),
                      let raw=String(data:try Data(contentsOf:meta),encoding:.utf8),
                      !raw.contains("PRIVACY4821"),settings["live"]==nil,settings["task"]==nil,
                      settings["sync"] as? Bool==true else {throw Problem("标题写入了用户资料或连接设置丢失")}
                print("PASS: the selected task title was not persisted")
                _=try await js("""
                    receive('recent',{mode:'desktop',permission:true,live:[],status:'请展开侧栏'});
                    if($('taskTitle').textContent.includes('PRIVACY4821')) throw Error('title leak');
                    act('new');act('settings');
                    if(!$('syncCheck').checked)throw Error('switch');
                    $('syncCheck').click();$('syncCheck').click();
                    return true
                    """)
                await delay(0.35)
                try await snap(web,"permission")
                _=try await js("""
                    if($('permissionHelp').hidden||$('accessSettings').hidden||recentRows.length)throw Error('permission UI');
                    const old=$('recents').firstElementChild;
                    receive('recent',{mode:'desktop',permission:false,live:[]});
                    if(old!==$('recents').firstElementChild)throw Error('poll replaced focus target');
                    const btn=$('refreshTasks'),r=btn.getBoundingClientRect();
                    document.elementFromPoint(r.x+r.width/2,r.y+r.height/2).click();
                    if(!btn.disabled||!$('recentStatus').textContent.includes('检查'))throw Error('refresh did not start');
                    return true
                    """)
                await delay(0.35)
                _=try await js("""
                    if($('refreshTasks').disabled||$('toast').hidden||!$('toast').textContent.includes('未获得'))throw Error('silent permission failure');
                    receive('recent',{mode:'desktop',permission:true,live:['测试任务']});
                    if(!$('permissionHelp').hidden||!$('accessSettings').hidden||recentRows.length!==1)throw Error('permission recovery');
                    $('connectMode').value='safari';$('connectMode').dispatchEvent(new Event('change'));
                    if(S.mode!=='safari'||recentRows.length)throw Error('mode');
                    $('syncCheck').click();if(S.sync)throw Error('disconnect');
                    $('connectMode').value='desktop';$('connectMode').dispatchEvent(new Event('change'));
                    return true
                    """)
                await delay(0.3)
                try await snap(web,"connect")
                _=try await js("act('close');return true")
                for ext in ["epub","pdf"] {
                    let trigger = ext=="epub" ? "act('more');" : "openImport('library');"
                    _=try await js(trigger+"document.querySelector('[data-action=sampleSite]').click();return true")
                    await delay(0.65)
                    guard let lab=libraryWindow,lab.demo else {throw Problem("未打开内置样书")}
                    try await snap(lab.page,"preview")
                    _=try await lab.page.evaluateJavaScript("document.getElementById('"+ext+"').click();true")
                    for _ in 0..<40 {
                        await delay(0.1)
                        if self.libraryWindow==nil {break}
                    }
                    await delay(0.65)
                    let count = ext=="pdf" ? 3:2
                    guard self.libraryWindow==nil else {throw Problem("未完成内置样书下载")}
                    print("sample",ext,try await js("""
                        if(S.blank||job||pending||chapters.length!==\(count)||!TextKit.find(blocks,'白色钟楼').length)
                            throw Error('book import');
                        let r=$('plus').getBoundingClientRect();
                        document.elementFromPoint(r.x+r.width/2,r.y+r.height/2).click();
                        if(quickToc.hidden||quickToc.querySelectorAll('[data-action=quickChapter]').length!==\(count))
                            throw Error('directory');
                        return 'PASS'
                        """))
                    await delay(1.35)
                    try await snap(web,"reader-"+ext)
                    _=try await js("act('new');saveNow();return true")
                    await delay(0.3)
                }
                print("PASS: source change, disconnect, offline import, search, chapters")
                exit(0)
            } catch {
                print("FAILED",error.localizedDescription,(error as NSError).userInfo["WKJavaScriptExceptionMessage"] ?? "")
                exit(1)
            }
        }
    }
}
