// Use in a dedicated disposable app-data directory. The parent test runner
// inspects the actual persisted files after saving and termination.
const fakeTitle='临时标题甲PRIVACY4821',another='临时标题乙PRIVACY4821';
const check=(ok,label)=>{if(!ok)throw new Error('FAIL disk '+label)};
check(initialized&&!pending&&!job,'ready');
window.receive('init',{saved:{
    sync:true,mode:'desktop',current:'demo',books:[],positions:{},bookmarks:{},hidden:[],filter:'all',
    task:'常规文稿',profile:'本机测试',blank:false,right:false,noSide:false
},seed:{titles:[],excluded:[]}});
window.receive('recent',{mode:'desktop',live:[fakeTitle,another],permission:true,status:'已连接'});
const row=[...document.querySelectorAll('#recents [data-action="task"]')].find(r=>r.querySelector('.label')?.textContent===fakeTitle);
const more=row?.querySelector('[data-action="taskMore"]');
check(!!more,'synthetic task row');
more.click();
const useTitle=document.querySelector('[data-action="useTitle"]');
check(!!useTitle,'use title menu');
useTitle.click();
check($('taskTitle').textContent===fakeTitle,'title selected for this session');
saveNow();
return ['saved','check disk for PRIVACY4821'];
