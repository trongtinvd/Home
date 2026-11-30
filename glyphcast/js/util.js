const $=s=>document.querySelector(s);
const el=(t,cls,txt)=>{const e=document.createElement(t); if(cls)e.className=cls; if(txt!=null)e.textContent=txt; return e;};
const sleep=ms=>new Promise(r=>setTimeout(r,ms));
let speed=350;

