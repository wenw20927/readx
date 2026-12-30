"use strict";
const $ = id=>document.getElementById(id);
const bridge = (type, args={})=>window.webkit.messageHandlers.desk.postMessage({type,...args});
const esc = s=>String(s??'').replace(/[&<>"']/g,c=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c]));
const add = (parent,tag,id,classes='')=>{const el=document.createElement(tag);if(id)el.id=id;el.className=classes;parent.append(el);return el};
const body=document.body, reader=$('reader'), article=$('article'), query=$('query'), newQuery=$('newQuery');
const sourceButton=document.querySelector('#newSources > button[data-action="choose"]');
sourceButton.dataset.action='sourceMenu';
sourceButton.setAttribute('aria-controls','popover');
sourceButton.title='选择文件来源';
const libraryEntry=['librarySite','Z-Library…','book'];
const panel=add(body,'aside','tocPanel'), results=add($('composer'),'section','matches');
const quickToc=add($('composer'),'section','quickToc');
quickToc.hidden=true;
quickToc.setAttribute('aria-label','目录');
const veil=add(body,'div','veil'), dialog=add(veil,'section','dialog'), pop=add(body,'div','popover'), alertBox=add(body,'div','toast'), dropZone=add(body,'div','dropzone');
for(const e of [veil,panel,pop,results,alertBox,dropZone])e.hidden=true;
dialog.setAttribute('role','dialog');dialog.setAttribute('aria-modal','true');alertBox.setAttribute('role','status');
dropZone.innerHTML=icon('upload',24)+'<b>松开以添加到项目</b>';
const DEMO = [
    {type:'h2',text:'整理资料'},
    {type:'p',text:'在「新聊天」中拖入一份文档，或点「在线找书」选择来源。导入完成后，可以在「项目」中再次打开。'},
    {type:'p',text:'点击输入框旁边的「＋」查看目录。输入章节名或关键词，就能找到对应段落。'},
    {type:'h2',text:'连接最近任务'},
    {type:'p',text:'在左下角的设置中选择你正在使用的 ChatGPT 窗口。开启同步并授予权限后，「最近」会显示这个窗口侧栏中的任务标题。'}
];
const defaultTask='整理资料';
let S={books:[],current:'demo',positions:{},font:14,task:defaultTask,profile:'本机用户',sync:false,mode:'desktop',right:false,noSide:false,bookmarks:{},blank:false};
let initialized=false, restoreNew=false, recent={live:[]}, recentRows=[], blocks=DEMO, chapters=[], current='demo', pending='', importing=null;
let searchTimer,saveTimer,toastTimer,resultsList=[],activeHit=0,dialogType='',importMode='file',draft={url:'',body:'',name:''},bookAction='',timeline=[],cursor=-1, lastBook='demo',mask=null;
let scrollFrame=0, chunks=[], marking=null, inRender=false, job=false;
const titleOf = id=>S.books.find(b=>b.id===id)?.name||defaultTask;
const picture = (n,size=16)=>icon(n,size);
const button = (action,label,ico='',cls='',extra='')=>`<button class="${cls}" data-action="${action}" ${extra}>${ico?picture(ico):''}<span>${esc(label)}</span></button>`;
const closeButton=()=>button('close','','close','mini','aria-label="关闭"');
const setExpanded=(id,b)=>$(id).setAttribute('aria-expanded',String(b));
function toast(msg,ms=2300){clearTimeout(toastTimer);alertBox.textContent=msg;alertBox.hidden=false;toastTimer=setTimeout(()=>alertBox.hidden=true,ms)}
function saveSoon(){clearTimeout(saveTimer);saveTimer=setTimeout(saveNow,220)}
function saveNow(){
    if(!initialized)return;
    clearTimeout(saveTimer);
    remember();
    const value={prefsVersion:1};
    for(const key of ['books','current','positions','font','bookmarks','right','noSide','blank','profile','mode','sync'])value[key]=S[key];
    if(mask)Object.assign(value,{blank:mask.blank,right:mask.right,noSide:mask.noSide});
    bridge("save",{value});
}
function remember(){
    if(!initialized||pending||!chunks.length||!blocks.length||S.blank||inRender||mask||!reader.clientHeight)return;
    const y=reader.scrollTop;
    if(y<=1){S.positions[current]={start:true,index:0};return}
    let item=findOnPage();
    if(!item)return;
    const b=item.getBoundingClientRect();
    S.positions[current]={index:+item.dataset.i,y:Math.round(b.top),end:y>=reader.scrollHeight-reader.clientHeight-2};
}
function findOnPage(){
    const pick=chunks.find(ch=>ch.el.getBoundingClientRect().bottom>62);
    if(!pick)return article.querySelector('[data-i]:last-child');
    return Array.from(pick.el.children).find(el=>el.getBoundingClientRect().bottom>62)||pick.el.lastElementChild;
}
function fontChanged(){
    document.documentElement.style.setProperty('--font-size',S.font+'px');
}
function mountChunk(ch,mark=null){
    if(ch.live&&!mark)return;
    const frag=document.createDocumentFragment();
    for(let i=ch.start;i<ch.end;i++){
        const b=blocks[i],node=document.createElement(['h2','hr'].includes(b.type)?b.type:'p');
        node.dataset.i=i;
        if(b.type==='note')node.classList.add('note');
        if(mark?.index===i){
            node.append(document.createTextNode(b.text.slice(0,mark.start)));
            const hi=add(node,'mark');hi.textContent=b.text.slice(mark.start,mark.end);
            node.append(document.createTextNode(b.text.slice(mark.end)));
        }else if(b.type!=='hr')node.textContent=b.text;
        frag.append(node)
    }
    ch.el.style.height='';ch.el.replaceChildren(frag);ch.live=true;
}
function fillNearby(){
    if(chunks.length<2 || S.blank || !reader.clientHeight)return;
    const height=reader.clientHeight;
    let anchor=null,offset=0,near=[];
    for(const ch of chunks){
        const r=ch.el.getBoundingClientRect();
        if(!anchor&&r.bottom>0){anchor=ch.el;offset=r.top}
        if(r.bottom>-1500&&r.top<height+1500)near.push(ch);
        else if(ch.live && chunks.length>38 && (r.bottom < -6500 || r.top>height+6500) && !ch.el.contains(document.getSelection().anchorNode)){
            ch.el.style.height=r.height+'px';ch.el.replaceChildren();ch.live=false;
        }
    }
    for(const ch of near)mountChunk(ch);
    if(anchor){const dy=anchor.getBoundingClientRect().top-offset;if(Math.abs(dy)>0.5)reader.scrollTop+=dy}
}
function chunkFor(i){return chunks.find(ch=>i>=ch.start&&i<ch.end)}
function draw(pos){
    inRender=true;article.replaceChildren();chunks=[];marking=null;
    const q=add(article,'div','','question');
    q.textContent=current==='demo'?'如何整理资料和连接最近任务？':'帮我整理一下这份材料，按原文顺序展示。';
    const width=article.clientWidth||736;
    const frag=document.createDocumentFragment();
    for(let i=0;i<blocks.length;){
        let j=i, lines=0, count=0;
        while(j<blocks.length && j-i<90 && count<9500){
            const len=blocks[j].text.length;
            count+=len;lines+=Math.max(1,Math.ceil(len*S.font/width));j++;
        }
        const ch={el:add(frag,'div','','chunk'),start:i,end:j,live:false};
        const at=pos?.index||0;
        if(blocks.length<1600 || i===0 || (at>=i-90 && at<=j+90))mountChunk(ch);
        else ch.el.style.height=(lines*S.font*1.625+(j-i)*S.font)+'px';
        chunks.push(ch);i=j;
    }
    article.append(frag);reader.scrollTop=0;
    if(pos&&!pos.start){jump(pos.index,null,pos.y??82);if(pos.end)reader.scrollTop=reader.scrollHeight}
    fillNearby();inRender=false;updateDown();syncPanel();
}
function highlightClear(){
    if(marking){const m=article.querySelector('mark');if(m)m.replaceWith(m.textContent);marking=null}
}
function jump(i,hit=null,y=82){
    if(S.blank)return;
    highlightClear();
    const ch=chunkFor(i);if(!ch)return;
    mountChunk(ch,hit);
    const item=ch.el.children[i-ch.start];
    if(!item)return;
    if(hit)marking=hit;
    const target=item.querySelector('mark')||item;
    reader.scrollTop+=target.getBoundingClientRect().top-y;
    fillNearby();
    reader.scrollTop+=target.getBoundingClientRect().top-y;
    updateDown();
    if(!inRender){remember();syncPanel();saveSoon()}
}
function updateDown(){
    $('down').hidden=S.blank||reader.scrollHeight-reader.clientHeight-reader.scrollTop<40;
}
reader.addEventListener('scroll',()=>{
    if(!scrollFrame)scrollFrame=requestAnimationFrame(()=>{
        scrollFrame=0;if(inRender||mask||S.blank)return;
        fillNearby();updateDown();saveSoon();currentChapter()
    });
},{passive:true});
function page(direction){
    if(!S.blank){query.blur();reader.focus({preventScroll:true});reader.scrollBy({top:direction*Math.max(110,reader.clientHeight-160),behavior:"instant"})}
}
function go(id='demo',history=true,where=null){
    if(id!=='demo'&&!S.books.some(b=>b.id===id))return;
    remember();resetQuery();closeAll();mask=null;
    if(history && timeline[cursor]!==id){timeline.splice(cursor+1);timeline.push(id);cursor=timeline.length-1}
    pending=id;
    if(id==='demo')showText(id,DEMO,where);
    else if(id===current && blocks.length)showText(id,blocks,where);
    else {bridge('load',{id})}
}
function showText(id,list,where){
    if(id!==pending)return;
    current=id;pending='';S.current=id;S.blank=false;blocks=list;lastBook=id;
    chapters=TextKit.chapters(blocks);body.classList.remove('blank');
    layout();draw(where||S.positions[id]);renderShelf();renderRecent();saveSoon();
    if(restoreNew){restoreNew=false;newChat()}
}
function newChat(){
    if(!S.blank)remember();
    if(pending)restoreNew=true;
    closeAll();resetQuery();S.blank=true;mask=null;alertBox.hidden=true;
    $('projectList').hidden=true;setExpanded('projects',false);
    layout();renderShelf();renderRecent();newQuery.focus({preventScroll:true});saveSoon()
}
function resizeNewQuery(){
    newQuery.style.height='44px';
    if(newQuery.value)newQuery.style.height=Math.max(44,newQuery.scrollHeight)+'px'
}
newQuery.addEventListener('input',resizeNewQuery);
newQuery.addEventListener('keydown',e=>{
    if(e.key==='Enter'&&!e.shiftKey&&!e.isComposing&&e.keyCode!==229){e.preventDefault();act('newSubmit')}
});
function submitDocument(){
    const text=newQuery.value.trim();
    if(!text){newQuery.focus();bridge('dictate');return}
    if(isLink(text)){draft.url=text;openImport('wechat')}
    else {draft.body=text;openImport('plain')}
}
function layout(){
    body.classList.toggle('noSide',S.noSide);
    body.classList.toggle('blank',S.blank);
    body.classList.toggle('hasPanel',S.right&&!S.blank);
    panel.hidden=!S.right||S.blank;
    $('taskTitle').textContent=S.blank?'新聊天':taskTitle();
    $('avatarName').textContent=S.profile;
    $('avatar').textContent=S.profile==='本机用户'?'我':S.profile.split(/\s+/g).map(t=>t[0]).join('').slice(0,2).toUpperCase();
    $('back').disabled=cursor<=0&&!S.blank&&!mask;
    $('forward').disabled=cursor>=timeline.length-1;
    $('query').placeholder='和 readx 一起工作';
    $('reader').setAttribute('tabindex','-1');
    $('reader').style.outline='none';
    $('down').title='向下翻页';
    const nav=document.querySelector('[data-action="new"]');nav.classList.toggle('active',S.blank);
    fontChanged();updateDown();
}
function switchCover(){
    if(S.blank&&!mask){go(lastBook,false);return}
    if(mask){
        closeAll();resetQuery();const before=mask;mask=null;S.blank=before.blank;
        $('projectList').hidden=before.closed;setExpanded('projects',!before.closed);
        S.right=before.right;S.noSide=before.noSide;layout();renderRecent();
        reader.scrollTop=before.y;syncPanel();updateDown();return
    }
    remember();closeAll();resetQuery();highlightClear();alertBox.hidden=true;
    mask={y:reader.scrollTop,closed:$('projectList').hidden,blank:S.blank,right:S.right,noSide:S.noSide};
    S.blank=true;S.right=false;$('projectList').hidden=true;setExpanded('projects',false);
    newQuery.value='';resizeNewQuery();layout();renderRecent();newQuery.focus({preventScroll:true})
}
function historyStep(dir){
    if(mask){switchCover();return}
    if(S.blank&&dir<0){go(lastBook,false);return}
    if(timeline[cursor+dir]){cursor+=dir;go(timeline[cursor],false)}
}
function row(title,mode,id,active=false,ico='',more=true){
    return `<div class="row${active?' active':''}" role="button" tabindex="0" data-action="${mode}" data-id="${esc(id)}">${ico?picture(ico):''}<span class="label">${esc(title)}</span>${more?`<button class="rowMore" aria-label="更多" data-action="${mode}More" data-id="${esc(id)}">${picture('ellipsis')}</button>`:''}</div>`
}
function renderShelf(){
    $('projectList').innerHTML=S.books.map(b=>row(b.name,'select',b.id,current===b.id&&!S.blank,'folder')).join('')+button('add',S.books.length?'添加项目':'新建项目','plus','row shelfAdd');
}
function safeTitle(s){
    return typeof s==='string'&&s.length<=55&&!/密码|密碼|口令|秘钥|密钥|验证码|驗證碼|身份[證证]|银行卡|助记词|私钥|password|passphrase|passwd|secret|auth[_ -]?token|access[_ -]?token|api[_ -]?key|bearer\s|sk-[a-zA-Z0-9_-]{10,}|https?:\/\/\S+[?&]/i.test(s)
}
const sources={desktop:'ChatGPT 桌面端',safari:'Safari',chrome:'Chrome'};
let hiddenTasks=new Set(),displayTask='',expiry=0,recentMarkup='',refreshTimer=0;
function taskTitle(){return displayTask||S.task||defaultTask}
function forgetRecent(){
    clearTimeout(expiry);
    recent=refreshTimer&&recent.permission===false?{permission:false,live:[]}:{live:[]};
    hiddenTasks.clear();displayTask='';chosenTask=null;
    if(pop.querySelector('[data-action="taskOpen"]')){pop.hidden=true;pop.replaceChildren()}
    renderRecent();syncStatus()
}
function renderRecent(){
    const active=S.sync&&recent.permission===true&&recent.mode===S.mode;
    const order=active?recent.live:[];
    if(!active){hiddenTasks.clear();displayTask='';chosenTask=null}
    recentRows=order.filter(t=>!hiddenTasks.has(t)).map(t=>({title:t}));
    if(displayTask&&!recentRows.some(r=>r.title===displayTask))displayTask='';
    if(chosenTask&&!recentRows.some(r=>r.title===chosenTask.title)){
        chosenTask=null;pop.hidden=true;pop.replaceChildren()
    }
    $('taskTitle').textContent=S.blank?'新聊天':taskTitle();
    const fallback=!S.sync?'连接我的 ChatGPT':recent.permission===false?'授权同步任务':recent.status?'查看连接状态':'正在连接…';
    const html=recentRows.map((r,i)=>row(r.title,'task',i,r.title===taskTitle()&&!S.blank)).join('')||button('settings',fallback,'status','row');
    // WebKit normalizes SVG and whitespace in innerHTML. Comparing the serialized
    // DOM would replace the focused button on every poll, even for the same list.
    if(recentMarkup!==html){$('recents').innerHTML=html;recentMarkup=html}
    if(dialogType==='shelf'&&$('globalSearch'))$('globalSearch').dispatchEvent(new Event('input'))
}
function syncStatus(){
    if(!$('recentStatus'))return;
    const name=sources[S.mode],blocked=S.sync&&recent.permission===false;
    const setText=(id,text)=>{if($(id).textContent!==text)$(id).textContent=text};
    setText('sourceHint','需要 macOS 辅助功能权限。'+(S.mode==='desktop'?'请在 ChatGPT 当前窗口展开「最近」。':'请在 '+name+' 当前标签页打开 chatgpt.com 并展开侧栏。')+'只同步可见标题，不保存标题或登录信息。');
    setText('recentStatus',!S.sync?'请先开启同步。开启后每次启动自动刷新。':
        refreshTimer?'正在检查权限和当前侧栏…':
        recent.timedOut?recent.status:
        blocked?'尚未授权。请在「辅助功能」中允许 readx。':
        recent.live.length?'已连接 '+name+' · '+recent.live.length+' 个标题 · '+new Date(recent.at).toLocaleTimeString('zh-CN',{hour12:false}):
        recent.status||'正在读取当前侧栏…');
    $('accessSettings').hidden=$('permissionHelp').hidden=!blocked;
    $('refreshTasks').disabled=!S.sync||!!refreshTimer;
    setText('refreshTasks',refreshTimer?'检查中…':blocked?'重新检测':'刷新');
    setText('launchClient',S.mode==='desktop'?'打开 ChatGPT':'在 '+name+' 中打开')
}
function cancelRefresh(){
    clearTimeout(refreshTimer);refreshTimer=0
}
function refreshTasks(){
    if(!S.sync){settings();return}
    if(refreshTimer)return;
    refreshTimer=setTimeout(()=>{
        // Drop any old titles but keep the settings link if the last check was denied.
        forgetRecent();refreshTimer=0;
        const status='本次检查超时，请重试。';
        recent.status=status;recent.timedOut=true;renderRecent();syncStatus();toast(status)
    },8000);
    syncStatus();
    bridge('refresh')
}
function updateRecent(p){
    if(!S.sync){forgetRecent();return}
    if(p.mode!==S.mode)return;
    const live=p.permission===true&&Array.isArray(p.live)?[...new Set(p.live
        .filter(t=>safeTitle(t)&&!/[\r\n\u0000-\u001f\u202a-\u202e\u2066-\u2069]/.test(t))
        .map(t=>t.trim()).filter(Boolean))].slice(0,32):[];
    if(!live.length||!live.some(t=>recent.live.includes(t)))hiddenTasks.clear();
    recent={mode:p.mode,permission:p.permission===true,status:p.status||'请展开侧栏的「最近」。',live,at:Date.now()};
    clearTimeout(expiry);
    if(live.length)expiry=setTimeout(forgetRecent,10000);
    if(refreshTimer){
        cancelRefresh();
        toast(!recent.permission?'已重新检测，当前 readx 仍未获得辅助功能权限。':
            live.length?'已同步 '+live.length+' 个最近任务。':recent.status,3200)
    }
    renderRecent();syncStatus()
}
function changeSource(){
    cancelRefresh();
    S.sync=$('syncCheck').checked;S.mode=$('connectMode').value;
    forgetRecent();bridge('sync',{mode:S.mode,on:S.sync});saveNow()
}
function syncPanel(){
    if(panel.hidden||S.blank)return;
    const bookmarks=S.bookmarks[current]||[];
    const items=chapters.length?chapters:[{index:0,title:'正文'}];
    panel.innerHTML=`<div class="panelHead">目录${button('panel','','close','mini')}</div>
    <div class="panelScroll">${items.map(c=>button('chapter',c.title,'','entry',`data-index="${c.index}"`)).join('')}
    <div class="groupLabel">书签</div>${button('bookmark','添加当前位置','plus','entry')}
    ${bookmarks.map(i=>`<div class="bookmarkLine">${button('chapter',blocks[i]?.text.slice(0,30)||'段落 '+(i+1),'','entry',`data-index="${i}"`)}${button('unmark','','close','mini',`data-index="${i}"`)}</div>`).join('')}</div>`;
    currentChapter()
}
function currentChapter(){
    if(panel.hidden||S.blank)return;
    const index=+(findOnPage()?.dataset.i||0);
    let cur=null;
    panel.querySelectorAll('.panelScroll > .entry[data-index]').forEach(b=>{b.classList.remove('picked');if(+b.dataset.index<=index)cur=b});
    cur?.classList.add('picked')
}
function hideQuickToc(focus=false){
    if(quickToc.hidden)return;
    quickToc.hidden=true;
    setExpanded('plus',false);
    if(focus)$('plus').focus({preventScroll:true});
}
function toggleQuickToc(){
    if(!quickToc.hidden){hideQuickToc(true);return}
    if(pending)return;
    clearTimeout(searchTimer);searchTimer=0;
    closeAll();query.blur();quickToc.replaceChildren();
    const where=S.blank ? (S.positions[current]?.index||0) : +(findOnPage()?.dataset.i||0);
    const items=chapters.length?chapters:[{index:0,title:'正文开头'}];
    const selected=items.findLast(c=>c.index<=where)||items[0];
    const head=add(quickToc,'div','','quickHead');
    head.innerHTML='<strong>目录</strong>'+button('quickToc','','close','mini','aria-label="关闭目录"');
    const menu=add(quickToc,'div','quickItems');
    menu.setAttribute('role','menu');menu.setAttribute('aria-label','章节');
    menu.innerHTML=items.map(c=>{
        const picked=c===selected;
        return `<button role="menuitemradio" aria-checked="${picked}" tabindex="${picked?0:-1}" class="entry${picked?' picked':''}" data-action="quickChapter" data-index="${c.index}" title="${esc(c.title)}"><span>${esc(c.title)}</span>${picked?picture('check',15):''}</button>`
    }).join('');
    quickToc.hidden=false;setExpanded('plus',true);
    const chosen=menu.querySelector('.picked');
    menu.scrollTop=chosen.offsetTop-(menu.clientHeight-chosen.offsetHeight)/2;
    chosen.focus({preventScroll:true});
}
function quickJump(index){
    hideQuickToc();resetQuery();
    if(mask)switchCover();
    if(S.blank){S.blank=false;layout();draw(S.positions[current]);renderRecent()}
    jump(index);reader.focus({preventScroll:true})
}
function markPosition(){
    const i=+(findOnPage()?.dataset.i||0);
    let list=S.bookmarks[current] ||= [];
    if(!list.includes(i)){list.push(i);list.sort((a,b)=>a-b);toast('已添加书签')}
    else toast('当前位置已有书签');
    syncPanel();saveSoon()
}

function resetQuery(){
    clearTimeout(searchTimer);query.value='';results.hidden=true;resultsList=[];query.blur()
}
function snippet(hit){
    const t=blocks[hit.index].text,from=Math.max(0,hit.start-18),end=hit.end+50;
    return (from?'…':'')+esc(t.slice(from,hit.start))+'<mark>'+esc(t.slice(hit.start,hit.end))+'</mark>'+esc(t.slice(hit.end,end))+(t.length>end?'…':'')
}
function search(){
    clearTimeout(searchTimer);
    hideQuickToc();
    const val=query.value.trim();
    if(!val){results.hidden=true;resultsList=[];highlightClear();return}
    const hits=TextKit.find(blocks,val,120);
    activeHit=0;resultsList=hits;
    const url=isLink(val);
    if(url)resultsList=[{url:val}];
    const header=url?'添加项目':hits.length?`${hits.length}${hits.length>=120?'+':''} 处匹配`:'没有找到匹配的章节或正文';
    results.innerHTML=`<div class="matchInfo">${header}<span>↑ ↓ 选择　↵ 跳转　esc 关闭</span></div><div id="matchScroll">${resultsList.map((h,i)=>`<button data-action="hit" data-index="${i}" class="hit${i===0?' chosen':''}">${picture(h.url?'link':blocks[h.index].type==='h2'?'list':'search',15)}<span>${h.url?'导入这篇微信公众号文章':snippet(h)}</span></button>`).join('')}</div>`;
    results.hidden=false
}
function isLink(val){return /^https?:\/\/mp\.weixin\.qq\.com\/(?:s(?:\/|\?)|mp\/appmsg)/i.test(val)}
function chooseHit(h){
    if(!h)return;
    if(h.url){const url=h.url;resetQuery();draft.url=url;openImport('wechat');return}
    resetQuery();if(mask)switchCover();if(S.blank){S.blank=false;layout();draw(S.positions[current])}
    jump(h.index,h,Math.min(155,Math.round(reader.clientHeight*.23)))
}
function submit(){
    if(!query.value.trim()){query.focus();bridge('dictate');return}
    if(results.hidden||searchTimer){clearTimeout(searchTimer);searchTimer=0;search()}
    chooseHit(resultsList[activeHit])
}
query.addEventListener('input',e=>{
    clearTimeout(searchTimer);searchTimer=setTimeout(()=>{searchTimer=0;search()},e.isComposing?260:65)
});
query.addEventListener('focus',()=>{if(query.value.trim())search()});
query.addEventListener('keydown',e=>{
    if(e.isComposing||e.keyCode===229)return;
    if(e.key==='Enter'){e.preventDefault();submit()}
    if(['ArrowDown','ArrowUp'].includes(e.key)&&resultsList.length&&!results.hidden){
        e.preventDefault();activeHit=(activeHit+(e.key==='ArrowUp'?-1:1)+resultsList.length)%resultsList.length;
        const items=results.querySelectorAll('.hit');
        items.forEach((b,i)=>b.classList.toggle('chosen',i===activeHit));items[activeHit].scrollIntoView({block:'nearest'})
    }
});
function closeAll(){
    hideQuickToc();
    pop.hidden=true;
    if(!job){veil.hidden=true;dialogType='';dialog.replaceChildren()}
    results.hidden=true;
}
function modal(name,title,content,wide=false){
    hideQuickToc();
    pop.hidden=true;results.hidden=true;veil.hidden=false;
    dialogType=name;dialog.className=wide?'wide':'';
    dialog.innerHTML=`<div class="modalHead"><h2>${esc(title)}</h2>${closeButton()}</div><div class="modalBody">${content}</div>`
}
function foot(ok,title,danger=false){
    return `<div class="modalFoot">${button('close','取消','','soft')+button(ok,title,'',danger?'solid destructive':'solid')}</div>`
}
function showMenu(el,items){
    if(!el)return;
    pop.innerHTML=items.map(m=>m==='-'?'<hr>':button(m[0],m[1],m[2]||'','entry '+(m[3]||''),m[4]||'')).join('');
    pop.hidden=false;
    const r=el.getBoundingClientRect();
    let x=r.left,y=r.bottom+6;
    if(r.top>innerHeight*.6 && r.top>pop.offsetHeight)y=r.top-6-pop.offsetHeight;
    if(x+pop.offsetWidth>innerWidth-10)x=r.right-pop.offsetWidth;
    pop.style.left=Math.max(8,x)+'px';pop.style.top=Math.max(8,Math.min(innerHeight-pop.offsetHeight-8,y))+'px';
}
function keepDraft(){
    if(dialogType!=='add')return;
    if($('url'))draft.url=$('url').value.trim();
    if($('pasteText'))draft.body=$('pasteText').value;
    if($('pasteTitle'))draft.name=$('pasteTitle').value.trim();
}
function openImport(tab='file',error=''){
    keepDraft();importMode=tab;
    const tabs=[['file','本地文件'],['wechat','公众号链接'],['library','在线找书'],['plain','粘贴正文']];
    const bar=`<div class="choice">${tabs.map(t=>button('tab',t[1],'',t[0]===tab?'on':'',`data-tab="${t[0]}"`)).join('')}</div>`;
    let content='';
    if(tab==='file')content=`<button data-action="choose" class="dropBtn">${picture('upload',21)}<b>选择文件或拖到窗口中</b><small>PDF、EPUB、Word、RTF、ODT、TXT、Markdown、HTML</small></button><p class="hint">文件在这台 Mac 上处理。扫描版 PDF 会自动识别文字。</p>`;
    if(tab==='library')content=`<section class="libraryInfo">
        <h3>${picture('book',19)}Z-Library</h3>
        <p>第三方网站可能跳转到其他域名。请核对地址，确认无误后在网页上登录并搜索图书。</p>
        <p>可导入你有权下载的 PDF、EPUB、Word 和 TXT 等文件。</p>
        <p class="hint">网页使用独立的临时会话，关闭窗口即清除会话。</p>
        <div class="modalFoot">${button('sampleSite','体验样书','','soft')+button('librarySite','打开 zlib.ch','external','solid')}</div>
    </section>`;
    if(tab==='wechat')content=`<label>文章链接<input class="field" id="url" type="url" placeholder="https://mp.weixin.qq.com/s/…" value="${esc(draft.url)}"></label><p class="hint">仅支持公开文章。需要验证时，可点「打开网页」手动提取，也可以切换到「粘贴正文」。</p><div class="modalFoot">${button('preview','打开网页','globe',error?'solid':'soft')+button('fetch',error?'重试':'导入文章','',error?'soft':'solid')}</div>`;
    if(tab==='plain')content=`<input class="field" id="pasteTitle" placeholder="项目名称（可选）" value="${esc(draft.name)}"><textarea spellcheck="false" class="field" id="pasteText" placeholder="在此粘贴正文，保留原有分段…">${esc(draft.body)}</textarea>${foot('parse','添加项目')}`;
    modal('add','添加项目',bar+(error?`<p class="error">${esc(error)}</p>`:'')+content);
    const input=$('url')||$('pasteText');input?.focus()
}
function busy(msg){
    job=true;
    if(dialogType==='busy'){$('busyLabel').textContent=msg;return}
    modal('busy','添加项目',`<div class="progress"><i></i><span id="busyLabel">${esc(msg)}</span></div><div class="modalFoot">${button('cancel','取消','','soft')}</div>`)
}
function stopJob(){
    if(job){transfer=null;bridge('cancel');job=false}
    closeAll()
}
function fail(msg,mode=importMode){
    const wasBusy=job;job=false;importing=null;transfer=null;
    if(wasBusy||dialogType==='add')openImport(mode,msg);
    else toast(msg,4000)
}
function parseRaw(payload){
    try {
        const value=TextKit.parse(payload);
        const id=crypto.randomUUID();
        importing={id,name:value.title,kind:payload.kind,blocks:value.blocks,ocr:payload.ocr,missed:payload.missed};
        bridge('store',{id,value:{blocks:value.blocks}})
    } catch(e) {fail(e.message,payload.kind==='wechat'?'wechat':payload.kind==='plain'?'plain':'file')}
}
function savedImport(id){
    if(importing?.id!==id)return;
    const {name,kind,blocks:list,ocr,missed}=importing;
    importing=null;draft={url:'',name:'',body:''};job=false;newQuery.value='';resizeNewQuery();
    S.books.unshift({name,kind,id});closeAll();remember();resetQuery();
    mask=null;pending=id;timeline.splice(cursor+1);timeline.push(id);cursor=timeline.length-1;
    $('projectList').hidden=true;setExpanded('projects',false);showText(id,list);
    saveNow();
    toast('已添加到项目'+(ocr?' · 已识别 '+ocr+' 页，文字可能有误':'')+(missed?' · '+missed+' 页未提取到文字':''),ocr||missed?4500:1800)
}
function editName(id){
    bookAction=id;
    modal('rename',id==='header'?'编辑任务标题':'重命名项目',`<input class="field" id="editName" maxlength="130" value="${esc(id==='header'?S.task:titleOf(id))}">${foot('renameSave','保存')}`);
    $('editName').select()
}
function shelfModal(searchMode=false){
    modal('shelf',searchMode?'搜索':'项目',`<input id="globalSearch" class="field" placeholder="搜索项目和最近任务" autocomplete="off"><div class="compactList" id="globalList"></div>`,true);
    const render=()=>{
        const value=$('globalSearch').value.trim().toLocaleLowerCase(),test=t=>t.toLocaleLowerCase().includes(value);
        const list=S.books.filter(b=>test(b.name)).map(b=>row(b.name,'select',b.id,b.id===current,'folder')).join('');
        const tasks=recentRows.map((r,i)=>test(r.title)?row(r.title,'task',i,false,'document',false):'').join('');
        $('globalList').innerHTML=`<div class="groupLabel">项目</div>${list}${button('add','添加项目','plus','row')}${!searchMode&&!value?'':`<div class="groupLabel">最近</div>${tasks||'<p class="hint">没有找到匹配的任务</p>'}`}`
    };
    render();$('globalSearch').addEventListener('input',render);$('globalSearch').focus()
}
function settings(){
    modal('settings','设置',`<label>显示名称<input class="field" id="profileField" maxlength="36" value="${esc(S.profile)}"></label>
    <div class="pref"><span>正文字号</span><div class="stepper">${button('smaller','−')}<span id="pt">${S.font}</span>${button('larger','＋')}</div></div>
<section class="connectBox" aria-labelledby="connectLabel">
  <label class="connectLine" for="syncCheck">
    <span id="connectLabel">同步我的最近任务</span>
    <input type="checkbox" role="switch" id="syncCheck" aria-describedby="sourceHint" ${S.sync?'checked':''}>
  </label>
  <label class="connectLine" for="connectMode">
    <span>连接来源</span>
    <span class="connectChoice">
      <select id="connectMode" aria-label="连接来源">
        <option value="desktop">ChatGPT 桌面端</option>
        <option value="safari">Safari 网页</option>
        <option value="chrome">Chrome 网页</option>
      </select>
      ${picture('chevronDown',13)}
    </span>
  </label>
  <p id="sourceHint">需在 macOS「辅助功能」中授权。请展开 ChatGPT 侧栏，仅读取当前可见的任务标题。</p>
  <p id="recentStatus" role="status" aria-live="polite"></p>
  <p id="permissionHelp" hidden>开关已经打开？在系统列表中选中旧的 readx，点「−」移除。<button type="button" data-action="revealApp">定位当前应用</button>，将选中的 readx 拖回权限列表并打开开关。返回后会自动检测。</p>
  <div class="connectActions">
    <button type="button" class="soft" data-action="accessSettings" id="accessSettings" hidden>打开辅助功能设置</button>
    <button type="button" class="soft" data-action="launchClient" id="launchClient">打开 ChatGPT</button>
    <button type="button" class="soft" data-action="refreshTasks" id="refreshTasks">刷新</button>
  </div>
</section>
    <div class="modalFoot">${button('help','快捷键','','soft')+button('done','完成','','solid')}</div>`);
    $('connectMode').value=S.mode;
    $('syncCheck').onchange=changeSource;
    $('connectMode').onchange=changeSource;
    syncStatus();
    $('profileField').oninput=()=>{S.profile=$('profileField').value.trim()||'本机用户';layout();saveSoon()}
}
function help(){
    const keys=[['在线找书','⌘ L'],['打开文件','⌘ O'],['导入链接或粘贴正文','⌘ I'],['搜索当前正文','⌘ F'],['搜索项目和最近任务','⌘ K'],['翻页','Space / ⇧ Space'],['显示或隐藏目录','⇧ ⌘ L'],['快速切到新聊天，再按返回','Esc'],['直接切换视图','⇧ ⌘ /'],['调整字号','⌘ + / −'],['收起或展开边栏','⇧ ⌘ S']];
    modal('help','使用说明',`<p class="hint">在「新聊天」里把 PDF 或文档拖到「随心输入」，也可以点「＋」选文件。阅读时点底部「＋」弹出目录，选择章节即可跳转。展开「项目」可添加文件。底部输入框可在本机查找章节和关键词。阅读位置会自动保存。</p>
    ${keys.map(([a,k])=>`<div class="shortcut"><span>${a}</span><kbd>${k}</kbd></div>`).join('')}
    <p class="hint">「最近」仅显示所选窗口中可见的标题，点击可切回对应应用。任务旁的「…」可临时更改显示标题。关闭连接后清空列表。</p>`)
}
function fontStep(n){
    remember();S.font=n===0?14:Math.min(22,Math.max(12,S.font+n));fontChanged();
    if($('pt'))$('pt').textContent=S.font;
    if(!S.blank)draw(S.positions[current]);saveSoon()
}
function navPanel(){
    if(S.blank){if(mask)switchCover();else go(current)}
    remember();S.right=!S.right;layout();draw(S.positions[current]);saveSoon()
}
function sideSwitch(){
    remember();S.noSide=!S.noSide;layout();if(!S.blank)draw(S.positions[current]);saveSoon()
}
function recentClick(r){
    if(!r)return;
    closeAll();bridge('open')
}
function copyText(){
    const sel=document.getSelection().toString();
    bridge('copy',{value:sel||blocks.map(b=>b.text).join('\n\n')});toast(sel?'已复制选中的文字':'已复制全文')
}

let chosenTask;
function act(a,el){
    if(!a)return;
    if(a!=='quickToc'&&a!=='quickChapter')hideQuickToc();
    const d=el?.dataset||{},id=d.id;
    if(job&&!['cancel','close','cover'].includes(a))return;
    if(!el)el=document.querySelector('[data-action="'+a+'"]');
    if(!pop.hidden)pop.hidden=true;
    if(a==='cover'&&job)stopJob();
    switch(a){
    case 'quickToc':toggleQuickToc();break;
    case 'quickChapter':quickJump(+d.index);break;
    case 'back':historyStep(-1);break;
    case 'forward':historyStep(1);break;
    case 'sidebar':sideSwitch();break;
    case 'projects':
        $('projectList').hidden=!$('projectList').hidden;setExpanded('projects',!$('projectList').hidden);
        if(!$('projectList').hidden)$('projectList').firstElementChild?.scrollIntoView({block:'nearest'});break;
    case 'recentToggle':$('recents').hidden=!$('recents').hidden;setExpanded('recentToggle',!$('recents').hidden);break;
    case 'add':openImport();break;
    case 'sourceMenu':showMenu(el,[['choose','本地文件…','computer'],libraryEntry]);break;
    case 'librarySite':case 'sampleSite':keepDraft();bridge(a);break;
    case 'choose':keepDraft();importMode='file';bridge('choose');break;
    case 'tab':openImport(d.tab);break;
    case 'parse':
        keepDraft();if(!draft.body.trim()){openImport('plain','请先粘贴正文。');break}
        parseRaw({kind:'plain',title:draft.name,body:draft.body});break;
    case 'fetch':case 'browse':case 'preview':keepDraft();bridge(a==='fetch'?'wechat':a,{url:draft.url});break;
    case 'close':case 'cancel':case 'done':keepDraft();stopJob();break;
    case 'submit':submit();break;
    case 'hit':chooseHit(resultsList[+d.index]);break;
    case 'mic':query.focus();bridge('dictate');break;
    case 'find':closeAll();if(S.blank)switchCover();query.focus();query.select();break;
    case 'newSubmit':submitDocument();break;
    case 'newMic':newQuery.focus();bridge('dictate');break;
    case 'accessSettings':case 'revealApp':case 'launchClient':bridge(a);break;
    case 'refreshTasks':case 'refresh':refreshTasks();break;
    case 'new':newChat();break;
    case 'cover':switchCover();break;
    case 'space':shelfModal(false);break;
    case 'search':shelfModal(true);break;
    case 'more':case 'home':{
        const items=[['app','打开 ChatGPT','globe'],['demo','使用入门','document'],'-',['settings','设置','settings'],['help','快捷键','list']];
        if(a==='more')items.splice(1,0,libraryEntry,['sampleSite','体验样书下载','book']);
        showMenu(el,items);break
    }
    case 'demo':go('demo');break;
    case 'dot':case 'review':case 'plugins':case 'app':closeAll();bridge('open');break;
    case 'select':$('projectList').hidden=true;setExpanded('projects',false);go(id);break;
    case 'selectMore':
        bookAction=id;
        showMenu(el,[['rename','重命名','edit'],['restart','从头阅读','return'],'-',['remove','从项目移除','trash','danger']]);break;
    case 'restart':go(bookAction,true,{start:true});break;
    case 'rename':editName(bookAction);break;
    case 'renameSave':{
        const name=$('editName').value.trim();if(!name)break;
        if(bookAction==='header'){displayTask='';S.task=name}
        else {const b=S.books.find(b=>b.id===bookAction);if(b)b.name=name}
        closeAll();layout();renderShelf();renderRecent();saveSoon();break
    }
    case 'remove':modal('delete','移除此项目？',`<p>会删除「${esc(titleOf(bookAction))}」的本地正文、书签和进度。原文件会保留。</p>${foot('delete','移除',true)}`);break;
    case 'delete':bridge('remove',{id:bookAction});break;
    case 'task':recentClick(recentRows[+id]);break;
    case 'taskMore':chosenTask=recentRows[+id];showMenu(el,[['useTitle','设为显示标题','pin'],['taskOpen','切回 ChatGPT','globe'],['hideTask','从列表隐藏','close']]);break;
    case 'taskOpen':recentClick(chosenTask);break;
    case 'hideTask':if(chosenTask){hiddenTasks.add(chosenTask.title);renderRecent()}break;
    case 'useTitle':if(chosenTask){displayTask=chosenTask.title;renderRecent()}break;
    case 'filter':showMenu(el,[['settings','连接设置','settings'],['refresh','立即刷新','return'],['restore','显示已隐藏任务','plus']]);break;
    case 'restore':hiddenTasks.clear();renderRecent();break;
    case 'share':showMenu(el,[['copy','拷贝选中内容或全文','copy'],['bookmark','添加书签','bookmark']]);break;
    case 'copy':copyText();break;
    case 'bookmark':if(!S.blank)markPosition();break;
    case 'unmark':S.bookmarks[current]=S.bookmarks[current].filter(x=>x!==+d.index);syncPanel();saveSoon();break;
    case 'chapter':jump(+d.index);break;
    case 'title':showMenu(el,[['titleEdit','编辑显示标题','edit'],['fromStart','回到开头','return'],['space','切换项目','folder']]);break;
    case 'titleEdit':editName('header');break;
    case 'fromStart':go(current,false,{start:true});break;
    case 'model':showMenu(el,[['larger','增大字号　⌘ +','plus'],['smaller','减小字号　⌘ −','filter'],['reset','默认字号　⌘ 0','return'],'-',['settings','设置','settings']]);break;
    case 'larger':case 'smaller':case 'reset':fontStep(a==='reset'?0:a==='larger'?1:-1);break;
    case 'toc':case 'panel':navPanel();break;
    case 'down':page(1);break;
    case 'profile':case 'status':case 'settings':settings();break;
    case 'help':help();break;
    }
}
document.addEventListener('click',e=>{
    if(!quickToc.hidden&&!quickToc.contains(e.target)&&!$('plus').contains(e.target))hideQuickToc();
    if(!pop.hidden&&!pop.contains(e.target))pop.hidden=true;
    if(!results.hidden&&!$('composer').contains(e.target)){results.hidden=true}
    if(e.target===veil&&!job){keepDraft();closeAll();return}
    const el=e.target.closest('[data-action]');
    if(el)act(el.dataset.action,el)
});
document.addEventListener('keydown',e=>{
    if(e.isComposing||e.keyCode===229)return;
    if(!quickToc.hidden){
        if(e.key==='Escape'){e.preventDefault();hideQuickToc(true);return}
        if(e.key==='Tab'){hideQuickToc(true);return}
        if(['ArrowUp','ArrowDown','Home','End','PageDown','PageUp'].includes(e.key)){
            e.preventDefault();
            const menu=$('quickItems'),items=Array.from(menu.children);
            const i=items.findIndex(b=>b.tabIndex===0),step=Math.max(1,Math.floor(menu.clientHeight/items[0].offsetHeight)-1);
            const delta={ArrowUp:-1,ArrowDown:1,Home:-items.length,End:items.length,PageDown:step,PageUp:-step};
            const target=items[Math.max(0,Math.min(items.length-1,i+delta[e.key]))];
            items[i].tabIndex=-1;target.tabIndex=0;target.focus({preventScroll:true});
            target.scrollIntoView({block:'nearest'});return
        }
    }
    if(e.key==='Escape'){
        e.preventDefault();
        if(job){stopJob();return}
        if(!pop.hidden){pop.hidden=true;return}
        if(!veil.hidden){act('close');return}
        if(!results.hidden||query.value){resetQuery();return}
        switchCover();return
    }
    if(!veil.hidden){
        if(e.key==='Enter' && e.target.tagName==='INPUT'){
            const a={editName:'renameSave',url:'fetch',profileField:'done'}[e.target.id];if(a)act(a);
        }
        return
    }
    if(e.altKey||e.ctrlKey||e.metaKey)return;
    if(e.target===query && !query.value && ['PageUp','PageDown',' '].includes(e.key))query.blur();
    if(document.activeElement.tagName==='INPUT'||e.target.tagName==='TEXTAREA')return;
    if(e.key==='Enter'&&e.target.matches('[role="button"]')){e.preventDefault();e.target.click();return}
    if(e.target.closest('button')&&['Enter',' '].includes(e.key))return;
    if(S.blank)return;
    if(e.key==='ArrowDown'||e.key==='ArrowUp'){e.preventDefault();reader.scrollBy(0,e.key==='ArrowDown'?46:-46)}
    if(e.key===' '||e.key==='PageDown'||e.key==='PageUp'){e.preventDefault();page(e.shiftKey||e.key==='PageUp'?-1:1)}
    if(e.key==='Home'||e.key==='End'){e.preventDefault();reader.scrollTop=e.key==='Home'?0:reader.scrollHeight}
    if(e.key==='+'||e.key==='-'){fontStep(e.key==='+'?1:-1)}
});
document.addEventListener('mousedown',e=>{
    const t=e.target;
    if(t.closest('button,input,textarea,[role="button"]'))return;
    if(e.clientY<44&&(t.closest('#main')||t.closest('.sideBarTop'))){if(e.detail===2)bridge('zoom');else bridge('drag')}
});
let dragDepth=0,transfer=null;
function dragState(on){
    on=on&&!job;
    body.classList.toggle('dragNew',on&&S.blank);
    dropZone.hidden=!on||S.blank;
    if(!on)dragDepth=0
}
function sendPart(id){
    const t=transfer;
    if(!t||t.id!==id||!job)return;
    const offset=t.offset,end=Math.min(t.file.size,offset+1024*1024);
    const fr=new FileReader();
    fr.onload=()=>{
        if(transfer!==t)return;
        t.offset=end;
        const last=end===t.file.size;
        if(last)transfer=null;
        bridge('dropPart',{id,name:t.file.name,base64:String(fr.result).split(',')[1],first:offset===0,last})
    };
    fr.onerror=()=>{if(transfer===t){bridge('cancel');fail('文件读取失败，请按 ⌘O 重新选择。')}};
    fr.readAsDataURL(t.file.slice(offset,end))
}
function dropFiles(files){
    if(job||!files?.length)return;
    if(files.length!==1){toast('请一次拖入一个文件');return}
    const file=files[0];
    if(!file.size){toast('文件为空或暂时无法读取');return}
    keepDraft();importMode='file';busy('正在读取文件…');
    transfer={id:crypto.randomUUID(),file,offset:0};
    sendPart(transfer.id)
}
const isFileDrag=e=>Array.from(e.dataTransfer?.types||[]).includes('Files')||e.dataTransfer?.files?.length;
document.addEventListener('dragenter',e=>{
    if(!isFileDrag(e))return;
    e.preventDefault();dragDepth++;dragState(true)
},true);
document.addEventListener('dragleave',()=>{if(--dragDepth<=0)dragState(false)},true);
document.addEventListener('dragover',e=>{
    if(!isFileDrag(e))return;
    e.preventDefault();e.dataTransfer.dropEffect=job?'none':'copy'
},true);
document.addEventListener('drop',e=>{
    dragState(false);
    if(!isFileDrag(e))return;
    e.preventDefault();e.stopPropagation();dropFiles(e.dataTransfer.files)
},true);
newQuery.addEventListener('paste',e=>{
    if(!e.clipboardData?.files?.length)return;
    e.preventDefault();dropFiles(e.clipboardData.files)
});
let resizeTimer;
window.addEventListener('resize',()=>{
    pop.hidden=true;clearTimeout(resizeTimer);
    resizeTimer=setTimeout(()=>{if(initialized&&!S.blank){fillNearby();updateDown();saveSoon()}},90)
});
window.receive=function(kind,payload){
    switch(kind){
    case 'init':{
        cancelRefresh();
        const saved=payload.saved||{};
        for(const key of ['books','current','positions','font','bookmarks','right','noSide','blank','profile'])if(saved[key]!=null)S[key]=saved[key];
        S.task=defaultTask;S.mode=Object.hasOwn(sources,saved.mode)?saved.mode:'desktop';S.sync=saved.sync===true;
        forgetRecent();
        const id=S.books.some(b=>b.id===S.current)?S.current:'demo';
        restoreNew=saved.blank===true;S.blank=false;initialized=true;layout();renderShelf();renderRecent();setExpanded('projects',false);setExpanded('recentToggle',true);
        go(id);if(!S.blank&&!restoreNew)query.focus({preventScroll:true});break
    }
    case 'book':showText(payload.id,payload.value.blocks);break;
    case 'stored':savedImport(payload);break;
    case 'clearRecent':forgetRecent();break;
    case 'recent':updateRecent(payload);break;
    case 'removed':{
        closeAll();const i=payload;
        S.books=S.books.filter(b=>b.id!==i);delete S.positions[i];delete S.bookmarks[i];
        timeline=timeline.filter(s=>s!==i);cursor=timeline.lastIndexOf(current);
        if(current===i){chunks=[];current='demo';S.current='demo';blocks=DEMO;go('demo')}
        renderShelf();saveNow();break
    }
    case 'action':act(payload);break;
    case 'fullscreen':body.classList.toggle('fullscreen',payload);break;
    case 'dragState':dragState(payload);break;
    case 'siteFile':case 'fileDrop':keepDraft();importMode='file';break;
    case 'dropNext':sendPart(payload);break;
    case 'busy':busy(payload);break;
    case 'raw':parseRaw(payload);break;
    case 'error':fail(payload);break;
    case 'toast':toast(payload);break;
    }
};
bridge('ready');
