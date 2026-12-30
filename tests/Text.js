globalThis.passed = [];
(function () {
    function expect(name, value) {
        if (!value) throw Error(name);
        passed.push(name);
    }
    const { parse, chapters, find } = TextKit;
    const fromBook = parse(book).blocks;
    const fromNotes = parse(notes).blocks;
    const fromPages = parse(pdf).blocks;
    expect("EPUB reading order", chapters(fromBook).map(c => c.title).join("/") === "第一章 雨夜/第二章 码头");
    expect("EPUB chapter search", find(fromBook, "第2章")[0].index === chapters(fromBook)[1].index);
    expect("EPUB body search", find(fromBook, "白色钟楼").length > 0);
    expect("PDF chapters", chapters(fromPages).length === 2);
    expect("Markdown heading", fromNotes[0].text === "第十二章 灯塔" && fromNotes[0].type === "h2");
    expect("Arabic search", find(fromNotes, "第12章")[0].index === 0);
    const hit = find(fromNotes,"LIGHT")[0];
    expect("UTF-16 indices after emoji", fromNotes[hit.index].text.slice(hit.start,hit.end) === "Light");
    const pages = [
        "短篇集\n第一章 初见\n他在秋天的早晨走\n1",
        "短篇集\n出家门。\n“下雨了。”\n2",
        "短篇集\n第二章 雨夜\n街 角 亮 起 了 灯。\n3"
    ];
    const b = parse({kind:"pdf",pages}).blocks;
    expect("Remove running headers", find(b,"短篇集").length === 0);
    expect("Merge across pages", b[1].text === "他在秋天的早晨走出家门。");
    expect("CJK OCR spacing", find(b,"街角亮起了灯").length === 1);
    const sample = parse({kind:"plain",body:"预告第二章。\n第2章 归来\n⭐.*[]{}?\n03 冬夜\n尾声"}).blocks;
    expect("Search prioritizes headings", find(sample,"第二章",1)[0].index === 1);
    expect("Number-only headings", find(sample,"第三章")[0].index === 3);
    expect("Literal special characters", find(sample,".*[]{}?")[0].start === 1);
    expect("Empty query", !find(sample,"  ").length);
})();
