// Local text extraction. Returned strings are text, never HTML.
(function (host) {
  "use strict";
  const numerals = "0-9０-９〇零一二两兩三四五六七八九十百千万萬廿卅壹贰貳叁參肆伍陆陸柒捌玖拾佰仟";
  const units = "章回节節卷部篇集辑輯幕折季册冊讲講";
  const numbered = new RegExp("^(?:正文\\s*)?第\\s*([" + numerals + "]{1,18})\\s*([" + units + "])");
  const supplemental = /^(?:序言|序章|序幕|序曲|前言|前記|前记|楔子|引子|引言|尾声|尾聲|后记|後記|终章|終章|大结局|大結局|尾篇|序|跋|附录|附錄|番外(?:篇)?[一二三四五六七八九十百0-9]*|目\s*[录錄])(?:$|[\s：:·—、（(])/;
  const english = /^(?:(?:chapter|book|part|volume|section)\s+(?:\d+|[ivxlcdm]+|one|two|three|four|five|six|seven|eight|nine|ten)|prologue|epilogue|preface|contents|introduction|appendix)\b/i;
  const tocLeader = /(?:[.·．⋯…]{2,}|[ \t　]{3,})\s*\d+\s*$/;
  const endSentence = /[。.!?？！…；;：:．][”’"'」』】）》)\]]*$/;
  const divider = /^(?:[-_]{3,}|\*(?:\s*\*){2,}|—{3,}|·(?:\s*·){2,})$/;

  function clean(s) {
    return String(s ?? "").replace(/[\u0000-\u0008\u000b\u000c\u000e-\u001f\u00ad\u200b\u2060\ufeff]/g, "")
      .replace(/\r\n?|\u2028|\u2029/g, "\n").replace(/\u00a0/g, " ");
  }
  const oneLine = s => clean(s).replace(/\s+/g, " ").trim();
  function isHeading(s) {
    if (!s || s.length > 92 || tocLeader.test(s)) return false;
    const title = s.replace(/^[【〔\[《]\s*/, "").replace(/\s*[】〕\]》]$/, "");
    const num = numbered.exec(title);
    if (num && /[\s：:·—、-]/.test(title[num[0].length] || "")) return true;
    return !/[。！？!?；;]$/.test(s) && (!!num || supplemental.test(title) || english.test(title));
  }

  // Long runs of extracted text stay scrollable and keep their punctuation.
  function add(blocks, text, force) {
    let s = text.trim();
    if (force === "hr" || divider.test(s)) {
      if (blocks.length && blocks[blocks.length - 1].type !== "hr") blocks.push({type:"hr", text:""});
      return;
    }
    if (!s) return;
    const md = /^#{1,6}[ \t]+(.+)$/.exec(s);
    if (md) s = md[1].trim();
    if (s.length <= 180 && (md || force === "h2" || isHeading(s) || /^\d{2,4}[ 　]+\D.{0,28}$/.test(s) && !/[。！？]$/.test(s))) {
      blocks.push({type:"h2", text:s});
      return;
    }
    let first = 0;
    while (s.length - first > 850) {
      let end = first + 740;
      while (end > first + 310 && !/[。！？.!?…；;]/.test(s[end - 1])) --end;
      if (end <= first + 310) {
        end = first + 740;
        while (end > first + 440 && !/[，,、\s]/.test(s[end - 1])) --end;
        if (end <= first + 440) end = first + 740;
      }
      if (/[\ud800-\udbff]/.test(s[end - 1])) ++end;
      while (end < s.length && /[”’"'」』】）》)\]]/.test(s[end])) ++end;
      const text = s.slice(first,end).trim();
      if (text) blocks.push({type:"p",text});
      first = end;
    }
    const last = s.slice(first).trim();
    if (last) blocks.push({type:"p",text:last});
  }

  function pageNumber(s) {
    return /^(?:(?:第\s*)?\d{1,6}\s*页(?:\s*共\s*\d+\s*页)?|(?:page\s*)?\d{1,6}\s*(?:\/|of)\s*\d{1,6}|page\s*\d{1,6}|[—–\-~·•|]+\s*\d{1,6}\s*[—–\-~·•|]+)$/i.test(s)
      || (/^\d{1,4}$/.test(s) && !/^(?:19|20)\d{2}$/.test(s));
  }
  function marginal(s) {
    const t = s.trim();
    if (t.length > 76 || endSentence.test(t) || tocLeader.test(t)) return "";
    return t.replace(/^(?:\d{1,5}\s+[|｜·•—–-]?\s*)|(?:\s+[|｜·•—–-]?\s*\d{1,5})$/g, "").trim();
  }
  function pdf(blocks, pages) {
    const counts = [new Map(),new Map()];
    const all = pages.map(raw => {
      const lines = clean(raw).replace(/^\s*\n|\s+$/g,"").split("\n");
      if (lines.length > 1 && pageNumber(lines[0].trim())) lines.shift();
      if (lines.length > 1 && pageNumber(lines[lines.length-1].trim())) lines.pop();
      if (lines.length >= 2) {
        [lines[0],lines[lines.length-1]].forEach((s,i) => {
          const key = marginal(s);
          if (key) counts[i].set(key, (counts[i].get(key) || 0)+1);
        });
      }
      return lines;
    });
    const seen = new Set(), threshold = Math.max(3,Math.ceil(all.length * 0.32));
    let carry = "";
    const flush = () => { if (carry) add(blocks,carry); carry = ""; };
    for (const lines of all) {
      for (let j = 0; j < lines.length; j++) {
        let s = lines[j].trim();
        if (!s) { flush(); continue; }
        if (lines.length > 1 && (j === 0 || j === lines.length-1)) {
          const key = marginal(s);
          if (key && counts[j === 0 ? 0 : 1].get(key) >= threshold) {
            if (!isHeading(s) || seen.has(key)) continue;
            seen.add(key);
          }
        }
        if (lines.length === 1 && all.length > 1 && pageNumber(s)) continue;
        // OCR and PDF glyph spacing can introduce blanks inside Chinese words.
        if ((s.match(/[\p{Script=Han}，。；：“”！？、][\t ]+(?=[\p{Script=Han}，。；：“”！？、])/gu) || []).length >= 2) {
          s = s.replace(/([\p{Script=Han}，。；：“”！？、])[\t ]+(?=[\p{Script=Han}，。；：“”！？、])/gu, "$1");
        }
        if (isHeading(s) || divider.test(s) || tocLeader.test(s) || /^#{1,6}\s/.test(s)) {
          flush(); add(blocks,s); continue;
        }
        const start = /^(?:\u3000|\t| {2})/.test(lines[j]) || /^(?:[•●▪◆※]|\d+[、.]\s)/.test(s);
        if (start || endSentence.test(carry) || carry.length >= 820) flush();
        if (/[a-z]-$/i.test(carry) && /^[a-z]/.test(s)) carry = carry.slice(0,-1);
        else if (/[a-zA-Z0-9,;:”’)]$/.test(carry) && /^[a-zA-Z0-9“‘(]/.test(s)) carry += " ";
        carry += s;
      }
    }
    flush();
  }

  const wechatError = "微信未返回可读正文，可能需要验证或登录。请在浏览器打开原文，复制后选择「粘贴正文」。";
  const boundaries = new Set("ADDRESS ARTICLE ASIDE BLOCKQUOTE DD DIV DL DT FIGURE FIGCAPTION H1 H2 H3 H4 H5 H6 LI MAIN OL P PRE SECTION TABLE TR UL".split(" "));
  const hidden = "script,style,noscript,template,iframe,object,embed,svg,math,canvas,form,button,select,textarea,video,audio,nav,footer,head,title,meta,link,[hidden],[aria-hidden='true'],.rich_media_tool,.qr_code_pc_outer,.rich_media_meta_list,#js_pc_qr_code,#js_article_comment,.advertisement";
  function html(blocks, input, wechat) {
    // Parse only inside an inert template, never in a browsing context.
    // No markup or attributes from this fragment are mounted in the app.
    const doc = new DOMParser().parseFromString("<!doctype html><body></body>", "text/html");
    const tpl = doc.createElement("template");
    tpl.innerHTML = input;
    const fragment = tpl.content;
    const pick = selector => fragment.querySelector(selector);
    const titleNode = pick("#activity-name") || pick(".rich_media_title") || pick("h1");
    const title = oneLine(titleNode?.textContent) || oneLine(pick('meta[property="og:title"]')?.getAttribute("content")) || oneLine(pick("title")?.textContent);
    let root = pick("#js_content") || pick(".rich_media_content") || pick('[itemprop="articleBody"]') || pick(".article-content") || pick(".post-content") || pick("article");
    if (wechat && (!root || /^(?:环境异常|访问验证|安全验证|验证后继续访问|访问过于频繁|该内容已被删除)$/.test(title))) throw new Error(wechatError);
    root = root || pick("main") || fragment;
    let buffer = "", mode = "";
    const flush = () => {
      if (buffer) add(blocks,oneLine(buffer),mode);
      buffer = "";
    };
    // Explicit stack allows deeply nested section/span wrappers.
    const stack = [[root,false]];
    while (stack.length) {
      const [node,leaving] = stack.pop();
      if (node.nodeType === 3) {
        buffer += node.nodeValue.replace(/[\n\r\t]+/g," ");
        continue;
      }
      if (node.nodeType !== 1 && node !== root) continue;
      const name = node.tagName;
      const isHead = /^H[1-6]$/.test(name);
      const boundary = boundaries.has(name);
      if (leaving) {
        if (boundary) flush();
        if (isHead) mode = "";
        continue;
      }
      if (node !== root) {
        if (node.matches(hidden) || /(?:^|;)\s*display\s*:\s*none\b/i.test(node.getAttribute("style") || "")) continue;
        if (name === "BR" || name === "HR") {
          flush();
          if (name === "HR") add(blocks,"","hr");
          continue;
        }
        if (name === "TD" || name === "TH") buffer += " ";
        if (boundary) flush();
        if (isHead) mode = "h2";
      }
      if (boundary) stack.push([node,true]);
      for (let child = node.lastChild; child; child = child.previousSibling) stack.push([child,false]);
    }
    flush();
    if (wechat && (!blocks.length || (blocks.length <= 3 && /请完成验证|验证后继续访问|环境异常，?请|此内容因违规|该内容已被发布者删除/.test(blocks.map(b=>b.text).join(""))))) throw new Error(wechatError);
    return title;
  }

  function parse(payload = {}) {
    const blocks = [];
    let title = oneLine(payload.title);
    if (payload.kind === "pdf") pdf(blocks,Array.isArray(payload.pages) ? payload.pages : []);
    else if (payload.kind === "html" || payload.kind === "wechat") {
      title = html(blocks,String(payload.body || ""),payload.kind === "wechat") || title;
    } else {
      for (const line of clean(payload.body).split("\n")) add(blocks,line);
    }
    if (blocks[blocks.length-1]?.type === "hr") blocks.pop();
    if (!blocks.length) throw new Error("没有找到可读正文，请检查文件或直接粘贴文字。");
    return {title:Array.from((title || blocks[0].text).slice(0,300)).slice(0,title ? 150 : 24).join(""), blocks};
  }
  function chapters(blocks) {
    const list = [];
    for (let index = 0; index < blocks.length; index++) {
      const b = blocks[index];
      if (b.type === "h2" && b.text) list.push({index,title:b.text});
    }
    return list;
  }

  const nmap = {〇:0,零:0,一:1,二:2,两:2,兩:2,三:3,四:4,五:5,六:6,七:7,八:8,九:9,壹:1,贰:2,貳:2,叁:3,參:3,肆:4,伍:5,陆:6,陸:6,柒:7,捌:8,玖:9};
  const scales = {十:10,拾:10,百:100,佰:100,千:1000,仟:1000,万:10000,萬:10000};
  function number(token) {
    let result = 0, digit = 0;
    for (const c of token.normalize("NFKC").replace(/廿/g,"二十").replace(/卅/g,"三十")) {
      if (scales[c]) {
        if (scales[c] === 10000) result = (result + digit || 1)*10000;
        else result += (digit || 1)*scales[c];
        digit = 0;
      } else digit = digit*10 + (nmap[c] ?? Number(c));
    }
    return result + digit;
  }
  function escapeRE(s) { return s.replace(/[.*+?^{}$()|[\]\\]/g,"\\$&"); }
  function find(blocks,query,limit=100) {
    const q = String(query ?? "").trim();
    const hits = [];
    if (!q || q.length > 4096 || !(limit > 0)) return hits;
    const n = numbered.exec(q);
    const target = n ? number(n[1]) : null;
    const tail = n && q.slice(n[0].length).trim();
    const re = n ? new RegExp("第\\s*([" + numerals + "]{1,18})\\s*" + n[2] + (tail ? "[\\s：:·—、-]*" + escapeRE(tail) : ""), "giu")
      : new RegExp(escapeRE(q), "giu");
    // Use indices on the original strings, even for mixed English/CJK and emoji.
    for (const heading of [true,false]) {
      for (let index=0; index<blocks.length; index++) {
        const b = blocks[index];
        if ((b.type === "h2") !== heading || !b.text) continue;
        const seq = heading && b.text.match(/^(\d{1,4})(?:[ .　、:：]|$)/);
        if (seq && n && Number(seq[1]) === target && (!tail || b.text.includes(tail))) {
          hits.push({index,start:0,end:tail ? b.text.length : seq[1].length});
          if(hits.length >= limit) return hits;
          continue;
        }
        re.lastIndex = 0;
        let m;
        while ((m = re.exec(b.text))) {
          if (n && number(m[1]) !== target) continue;
          hits.push({index,start:m.index,end:m.index+m[0].length});
          if (hits.length >= limit) return hits;
        }
      }
    }
    return hits;
  }
  host.TextKit = Object.freeze({parse,chapters,find});
})(typeof window === "undefined" ? globalThis : window);
