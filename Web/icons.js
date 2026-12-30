(() => {
  const shape = {
    computer:'<path d="M3 15.9V6.6a2.3 2.3 0 0 1 2.3-2.3h13.4A2.3 2.3 0 0 1 21 6.6v9.3M2 16h20v1.8a2.1 2.1 0 0 1-2.1 2.1H4.1A2.1 2.1 0 0 1 2 17.8Z"/>',
    newFolder:'<path d="M3 7a3 3 0 0 1 3-3h2.7c1.7 0 2.1 1.9 4.5 1.9H18a3 3 0 0 1 3 3V17a3 3 0 0 1-3 3H6a3 3 0 0 1-3-3Z M3.3 11h17.4"/>',
    lightning:'<path fill="currentColor" stroke="none" d="M12.9 2.5a1.75 1.75 0 0 1 3.1 1.4l-.8 4.3h4.5c1.5 0 2.2 1.8 1.4 2.9L11 21.6a1.8 1.8 0 0 1-3.1-1.5l.9-4.2H4.3a1.8 1.8 0 0 1-1.4-2.8Z"/>',
    sidebar: '<rect x="3" y="4" width="18" height="16" rx="3.5"/><path d="M9 4v16"/>',
    panel: '<rect x="3" y="4" width="18" height="16" rx="3.5"/><path d="M17 8v8"/>',
    back: '<path d="m15 6-6 6 6 6"/>',
    forward: '<path d="m9 6 6 6-6 6"/>',
    chevronDown: '<path d="m6 9 6 6 6-6" stroke-width="1.7"/>',
    chevronUp: '<path d="m6 15 6-6 6 6" stroke-width="1.7"/>',
    filter: '<path d="M3 6h18M6 12h12M9 18h6"/>',
    search: '<circle cx="10.9" cy="10.9" r="7.2"/><path d="m16.2 16.2 4.4 4.4"/>',
    new: '<path d="M10.5 3.8H8.9c-1.9 0-2.8 0-3.5.4-.6.3-1.1.8-1.4 1.4-.3.7-.3 1.6-.3 3.5v5.8c0 1.9 0 2.8.3 3.5.3.6.8 1.1 1.4 1.4.7.4 1.6.4 3.5.4h5.8c1.9 0 2.8 0 3.5-.4.6-.3 1.1-.8 1.4-1.4.3-.7.3-1.6.3-3.5V14M10 11l7.1-7.1a2.25 2.25 0 0 1 3.2 3.2l-7.1 7.1c-.5.5-1 .7-1.7.8l-2.6.4.4-2.7c.1-.7.3-1.2.7-1.7Z"/>',
    dot: '<path d="M6 5a3.7 3.7 0 0 1 5.8-1.8c3.2-1.1 6.2.5 6.8 3.4a3.8 3.8 0 0 1 2.1 4.6 4.3 4.3 0 0 1-2.9 6.4 5.3 5.3 0 0 1-8.1 2.8c-3.8.7-6.5-1.4-6-4.8a3.3 3.3 0 0 1-.4-4.8C2 8.2 3.2 5.9 6 5Z" transform="rotate(-13 12 12)"/><path d="M6.7 11.4q1-1.8 2.9-.8m3.3-.7q1-1.8 2.8-.7"/>',
    space: '<path d="m9 5 .4-1.1c.6-1 1.4-1.2 3.1-1.1l5.5.5c2 .2 2.5 1.3 2.4 3l-.7 6.9c-.1 1.3-.6 2.1-1.3 2.4"/><path d="m6.2 6.8 5-.5c1-.1 1.7.2 2.5.8l2.5 2.1c.7.6.9 1.4 1 2.2l.5 6c.1 2-1.2 2.9-2.9 3l-7.1.7c-1.9.2-3-.8-3.2-2.8l-.8-8.6c-.1-1.7.8-2.7 2.5-2.9Zm5.5-.1.2 1.9c.2 1.8 1 2.3 2.5 2.1l2-.2"/>',
    review: '<circle cx="6.5" cy="6" r="2.2"/><circle cx="6.5" cy="18" r="2.2"/><circle cx="18" cy="18" r="2.2"/><path d="M6.5 8.5v7M18 12V9.5A3.5 3.5 0 0 0 14.5 6h-2.2m2-2.1L12.2 6l2.1 2.1"/>',
    plugins: '<path d="M17 19.4C11.1 23.3 3 19.4 3 12a9 9 0 0 1 18-.2c.1 3.4-2.3 5.5-5.1 3.5"/><path d="M10.5 7.9c2.1 0 3.9 1 5 2.6 1 1.6 1 3.1 0 4.4-1 1.4-2.7 1.7-4.2 1-1.2-.5-2.1-1.5-2.8-2.9L14 7.9m-5.5 5.2-1-1.2"/>',
    more: '<circle cx="6.8" cy="6.8" r="3.1"/><circle cx="17.2" cy="6.8" r="3.1"/><circle cx="6.8" cy="17.2" r="3.1"/><circle cx="17.2" cy="17.2" r="3.1"/>',
    share: '<path d="M12 12V4m-4.3 4.1L12 3.8l4.3 4.3M4 13.5V16c0 2.8 1.3 4 4 4h8c2.7 0 4-1.2 4-4v-2.5"/>',
    toc: '<circle cx="6" cy="7" r="3"/><circle cx="6" cy="17" r="3"/><path d="M13 7h8M13 17h8"/>',
    plus: '<path d="M5 12h14M12 5v14" stroke-width="1.85"/>',
    mic: '<rect x="8" y="2" width="8" height="12.5" rx="4"/><path d="M4.5 13.2c.5 3 3.4 5.2 7.5 5.2s7-2.2 7.5-5.2M12 19v3"/>',
    wave: '<path d="M4.5 9v6m5-11v16m5-13v10m5-7v4" stroke-width="2.2"/>',
    down: '<path d="M12 4v16M5 13l7 7 7-7" stroke-width="1.65"/>',
    arrowUp: '<path d="M12 20V4m-7 7 7-7 7 7" stroke-width="1.85"/>',
    close: '<path d="m6 6 12 12M18 6 6 18"/>',
    check: '<path d="m5 12 4.5 4.5 9.5-10"/>',
    file: '<path d="M14 2.8H7a2.4 2.4 0 0 0-2.4 2.4v13.6A2.4 2.4 0 0 0 7 21.2h10a2.4 2.4 0 0 0 2.4-2.4V8.3ZM14 3v4a1.4 1.4 0 0 0 1.4 1.4h4M8.5 12.5h7m-7 4h5"/>',
    folder: '<path d="M3 7a3 3 0 0 1 3-3h3a2 2 0 0 1 1.5.7l1.7 2H18a3 3 0 0 1 3 3V17a3 3 0 0 1-3 3H6a3 3 0 0 1-3-3Z"/>',
    book: '<path d="M18.5 3h-11a3 3 0 0 0-3 3v12a3 3 0 0 0 3 3h11m0-18v14h-11a3 3 0 0 0-3 3m13-3v4M8.5 7h6"/>',
    link: '<path d="m10 8 3-3a4.3 4.3 0 1 1 6 6l-3 3m-2 2-3 3a4.3 4.3 0 1 1-6-6l3-3m.4 5.6 7.2-7.2"/>',
    copy: '<rect x="8.2" y="8.2" width="12.5" height="12.5" rx="3"/><path d="M15.8 5.5A3 3 0 0 0 13 3.2H6.2a3 3 0 0 0-3 3V13a3 3 0 0 0 2.3 2.8"/>',
    trash: '<path d="M3 6.2h18m-11.8 0V5a2 2 0 0 1 2-2h1.6a2 2 0 0 1 2 2v1.2m-9 .3.9 12.1A2.6 2.6 0 0 0 9.3 21h5.4a2.6 2.6 0 0 0 2.6-2.4l.9-12.1M10 10v7m4-7v7"/>',
    pin: '<path d="M14.5 3 21 9.5m-1.5-1.3-4.3 5.3.5 4.3-9.5-9.5 4.3.5 5.3-4.3M10.6 13.4 3 21"/>',
    ellipsis: '<g stroke="none" fill="currentColor"><circle cx="5" cy="12" r="1.6"/><circle cx="12" cy="12" r="1.6"/><circle cx="19" cy="12" r="1.6"/></g>',
    globe: '<circle cx="12" cy="12" r="9"/><ellipse cx="12" cy="12" rx="4" ry="9"/><path d="M3 12h18"/>',
    external: '<path d="M11 4H7a3 3 0 0 0-3 3v10a3 3 0 0 0 3 3h10a3 3 0 0 0 3-3v-4M14 4h6v6m0-6L10 14" stroke-width="1.8"/>',
    return: '<path d="M20 5v7a2 2 0 0 1-2 2H4m5-5-5 5 5 5"/>',
    bookmark: '<path d="M5.5 5.5a3 3 0 0 1 3-3h7a3 3 0 0 1 3 3v15.8L12 16.7l-6.5 4.6Z"/>',
    upload: '<path d="M12 16V3m-5 5 5-5 5 5M4 16v2a2.5 2.5 0 0 0 2.5 2.5h11A2.5 2.5 0 0 0 20 18v-2"/>',
    status: '<circle cx="12" cy="12" r="11.1" stroke="#696969" stroke-width="1.8"/><rect x="8.5" y="8.5" width="7" height="7" rx="1.4" fill="#ccc" stroke="none" transform="rotate(45 12 12)"/>',
    settings: '<path fill-rule="evenodd" fill="#a0a0a2" stroke="none" d="M5.2 4.5c1.7-4.3 6.4-5.6 10.5-2.6 4.3-.2 7.1 3 6.8 7.1 3.1 3.9 1.3 9-3.3 10.2-1.7 4.9-6.6 6.2-10.4 3.1-5.1-.1-7.3-3.8-6.7-7.3C-1.7 10.7.2 5.9 5.2 4.5Zm6.1 3.8c-2.1-.7-3.8.8-3.1 3l1.8 5.1c.5 1.4 2.4 1.7 3.2.3l.9-2.3 2.3-.9c1.6-.8 1.6-2.9-.2-3.5Z"/>'
  }
  Object.assign(shape, { chevronLeft:shape.back, chevronRight:shape.forward, arrowDown:shape.down,
    list:shape.toc, edit:shape.new, document:shape.file, import:shape.upload, add:shape.plus,
    submit:shape.wave, home:shape.chevronDown, model:shape.chevronDown, profile:shape.settings })
  window.icon = (name,size=16) => {
    size = +size || 16
    const inner = Object.prototype.hasOwnProperty.call(shape,name) ? shape[name] : shape.ellipsis
    return '<svg aria-hidden="true" width="'+size+'" height="'+size+'" viewBox="0 0 24 24" stroke-width="1.55" stroke="currentColor" fill="none" stroke-linecap="round" stroke-linejoin="round">'+inner+'</svg>'
  }
  document.querySelectorAll('[data-icon]').forEach(el=>{
    el.innerHTML = window.icon(el.dataset.icon,el.dataset.size)
    if(el.title && !el.hasAttribute('aria-label')) el.setAttribute('aria-label',el.title)
  })
})()
