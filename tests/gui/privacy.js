// WKWebView.callAsyncJavaScript body, in the isolated, fresh-launch test build.
// No real sync request, account, file, app activation or system-settings action.
const passed=[];
const check=(label,ok)=>{if(!ok)throw new Error('FAIL '+label);passed.push(label)};
const same=(a,b)=>JSON.stringify(a)===JSON.stringify(b);
const labels=(root,action)=>Array.from(document.querySelectorAll('#'+root+' [data-action="'+action+'"] .label'),node=>node.textContent);
const taskRows=()=>labels('recents','task');
const searchRows=()=>labels('globalList','task');
const titles=()=>recentRows.map(r=>typeof r==='string'?r:r.title);
const checkTasks=(label,wanted,search=false)=>{
    check(label+' in memory',same(titles(),wanted));
    check(label+' in sidebar',same(taskRows(),wanted));
    if(search){
        check(label+' search still open',!veil.hidden&&!!$('globalSearch')&&!!$('globalList'));
        check(label+' in search',same(searchRows(),wanted));
    }
};
const send=(live,permission=true,mode='desktop')=>{
    window.receive('recent',{mode,live,permission,status:permission?'已连接':'权限已撤销'});
};
const mockBook={id:'42f5eac6-dc0b-4631-b953-a07563cc5d97',name:'合成用例读物',kind:'plain'};
const makeSaved=flags=>({books:[{...mockBook}],current:'demo',profile:'本机测试',task:'材料核对',
    hidden:[],positions:{},bookmarks:{},filter:'all',noSide:false,right:false,blank:false,...flags});
const shelfCheck=label=>{
    check(label+' saved project',S.books.length===1&&S.books[0].id===mockBook.id&&S.books[0].name===mockBook.name);
    check(label+' rendered project',same(labels('projectList','select'),[mockBook.name]));
    check(label+' unchanged reading view',S.current==='demo'&&current==='demo'&&!pending);
};
const titleA='模拟工作甲',titleB='模拟工作乙',titleC='模拟工作丙';
// Inspect saveNow's actual payload only if the WK message method can be
// safely shadowed. Never call the real native save from this UI-only test.
function inspectSave(){
    const handler=window.webkit?.messageHandlers?.desk;
    if(!handler)return 'disk test required';
    const desc=Object.getOwnPropertyDescriptor(handler,'postMessage');
    let captured,patched=false;
    function capture(message){if(message?.type==='save')captured=JSON.stringify(message.value)}
    try{
        try{
            Object.defineProperty(handler,'postMessage',{value:capture,configurable:true});
            patched=true;
        }catch(_){return 'disk test required'}
        if(window.webkit.messageHandlers.desk.postMessage!==capture)return 'disk test required';
        saveNow();
        if(!captured)return 'disk test required';
        return [titleA,titleB,titleC].some(s=>captured.includes(s))?'check saved task titles':'no task titles';
    }finally{
        if(patched){if(desc)Object.defineProperty(handler,'postMessage',desc);else delete handler.postMessage}
    }
}
check('fresh startup ready',initialized&&!pending&&!job);
check('fresh sync disabled',S.sync===false);
check('fresh source desktop',S.mode==='desktop');
const old={S,current,blocks,chapters,pending,lastBook,timeline,cursor,restoreNew,scroll:reader.scrollTop,
    recents:typeof recent!=='undefined'?recent:null,initial:typeof seed!=='undefined'?seed:null,
    rows:recentRows,closed:$('projectList').hidden};
const start=flags=>{
    closeAll();
    clearTimeout(saveTimer);
    // Start with the opposite in-memory values so a missing saved-state
    // assignment cannot pass merely because desktop is also the default.
    S={...old.S,...makeSaved({sync:!flags.sync,mode:'web'}),live:[],liveAt:0};
    timeline=[];cursor=-1;
    window.receive('init',{saved:makeSaved(flags),seed:{titles:[],excluded:[]}});
};
let serialization='disk test required';
try{
    start({sync:false,mode:'desktop'});
    check('saved off respected',S.sync===false&&S.mode==='desktop');
    send([titleA]);
    checkTasks('unsolicited update ignored',[]);
    shelfCheck('disabled');
    start({sync:true,mode:'desktop'});
    check('saved on respected',S.sync===true&&S.mode==='desktop');
    send([titleA]);
    checkTasks('first title',[titleA]);
    shelfModal(true);
    check('search includes shelf',same(labels('globalList','select'),[mockBook.name]));
    checkTasks('open search',[titleA],true);
    $('globalSearch').value='模拟工作';
    $('globalSearch').dispatchEvent(new Event('input',{bubbles:true}));
    send([titleB]);
    checkTasks('replacement',[titleB],true);
    check('preserves search term',$('globalSearch').value==='模拟工作');
    send([]);
    checkTasks('empty snapshot clears previous title',[],true);
    send([titleC]);
    checkTasks('snapshot recovers',[titleC],true);
    send(['模拟工作其他源'],true,'safari');
    checkTasks('other source ignored',[titleC],true);
    send([titleB,titleB,'模拟工作密码','模拟工作验证码','模拟工作 API key','模拟工作 Bearer test',
        '模拟工作银行卡','模拟工作 https://example.invalid/?q=test',titleA]);
    checkTasks('deduplicated filtered order',[titleB,titleA],true);
    shelfCheck('filtered');
    serialization=inspectSave();
    send([],false);
    checkTasks('permission revoked',[],true);
    send([titleC]);
    checkTasks('permission restored',[titleC],true);
    S.sync=false;
    renderRecent();
    send([titleA]);
    checkTasks('opt out prevents late update',[],true);
    shelfCheck('opt out');
    closeAll();
    start({sync:false,mode:'desktop'});
    checkTasks('restart with sync off',[]);
    shelfCheck('second init');
}finally{
    // All fixtures run synchronously. Pending debounced saves cannot escape.
    clearTimeout(saveTimer);closeAll();
    ({S,current,blocks,chapters,pending,lastBook,timeline,cursor,restoreNew}=old);
    if(typeof recent!=='undefined')recent=old.recents;
    if(typeof seed!=='undefined')seed=old.initial;
    recentRows=old.rows;
    layout();renderShelf();renderRecent();draw(S.positions[current]);
    reader.scrollTop=old.scroll;
    $('projectList').hidden=old.closed;
    setExpanded('projects',!old.closed);
    clearTimeout(saveTimer);
}
return [passed.length,'passed',serialization];
