// ───── ブラウザの中の保存場所（IndexedDB） ─────
const db=new Promise((ok,ng)=>{const q=indexedDB.open('tejun-images',1);q.onupgradeneeded=()=>q.result.createObjectStore('img');q.onsuccess=()=>ok(q.result);q.onerror=()=>ng(q.error);});
db.catch(()=>{});
async function dbRun(mode,work){const d=await db;return new Promise((ok,ng)=>{const x=d.transaction('img',mode),r=work(x.objectStore('img'));x.oncomplete=()=>ok(r.result);x.onerror=x.onabort=()=>ng(x.error);});}
const dbGet=k=>dbRun('readonly',s=>s.get(k)),dbPut=(k,v)=>dbRun('readwrite',s=>s.put(v,k)),dbDelete=k=>dbRun('readwrite',s=>s.delete(k));
const startingWith=k=>IDBKeyRange.bound(k,k+'\uffff');

// ───── いま編集している手順書（target） ─────
// docId:手順書ごとの番号 / baseId:もとにした版の番号（保存のたびに変わる） / own:開いているこのファイル自身か / file:保存先
// slot:下書きの番号（タブごとに別） / base:保存済みの内容 / stored:下書きとしてブラウザに入れた画像
const PLACE=location.host+location.pathname,HERE=location.href.split('#')[0];
const newTarget=o=>({docId:newId(),baseId:null,own:false,file:null,slot:newId(),base:{text:null,marks:'{}',images:new Map()},stored:new Map(),hasDraft:false,...o});
const ownGroup=()=>APP.id+'-draft:'+(state?state.doc:'')+'@'+PLACE+'|',NEW_GROUP=APP.id+'-draft:new@'+PLACE+'|';
const draftKey=t=>(t.own?ownGroup():NEW_GROUP)+t.slot;
const fileKey=t=>t.own?'file:'+HERE:'file:'+draftKey(t);
let target=newTarget(state?{docId:state.doc,baseId:state.id,own:true,base:{text:state.text,marks:'{}',images:fileImages}}:{base:{text:SAMPLE,marks:'{}',images:new Map()}});
let ownBase=target.base; // このファイル自身に保存されている内容
let cur;                // いまの表示（render の結果）
let viewing=!!state;    // 保存した手順書は、見るだけの画面で開く
const markText=()=>{const o={};for(const k in marks)if(cur.refs.has(k))o[k]=marks[k];return JSON.stringify(o);};
function isChanged(){
  const b=target.base;if(src.value!==b.text||markText()!==b.marks)return true;
  for(const r of cur.refs)if(images.get(r)!==b.images.get(r))return true;
  return false;
}

// ───── 下書き ─────
// 文章と描き込みは localStorage、画像は IndexedDB。下書きはタブごとに分け、使っている間は鍵（navigator.locks）を持つ
const trouble={text:false,images:false};
function setTrouble(kind,on){
  trouble[kind]=on;
  $('warn').textContent=trouble.text?'下書きを保存できていません。「上書き保存」で残してください':trouble.images?'画像の下書きを保存できていません。「上書き保存」で残してください':'';
}
addEventListener('beforeunload',e=>{if((trouble.text||trouble.images)&&isChanged())e.preventDefault();});
const heldSlots=new Set();
function holdSlot(t){
  const key=draftKey(t);if(heldSlots.has(key)||!navigator.locks)return;
  heldSlots.add(key);navigator.locks.request(key,()=>new Promise(()=>{})).catch(()=>{});
}
async function slotsInUse(){try{return new Set((await navigator.locks.query()).held.map(l=>l.name));}catch(e){return new Set(heldSlots);}}
let imageQueue=Promise.resolve();
const queueImages=work=>{imageQueue=imageQueue.then(work).then(()=>setTrouble('images',false),()=>setTrouble('images',true));};
function saveDraft(){
  const t=target;
  if(!isChanged()){removeDraft(t);return;}
  if(!t.hasDraft&&!t.own&&t.file)queueImages(()=>dbPut(fileKey(t),t.file));
  t.hasDraft=true;
  try{localStorage.setItem(draftKey(t),JSON.stringify({text:src.value,marks:markText(),docId:t.docId,baseId:t.baseId,title:cur.title,time:Date.now()}));setTrouble('text',false);}catch(e){setTrouble('text',true);}
  // このファイル自身なら変えた画像だけ、別の手順書なら全部を入れる
  const want=[...images].filter(([k,m])=>!t.own||t.base.images.get(k)!==m);
  if(want.length===t.stored.size&&want.every(([k,m])=>t.stored.get(k)===m))return;
  queueImages(async()=>{
    const names=new Set(want.map(x=>x[0])),key=draftKey(t)+'|';
    for(const [k,m] of want)if(t.stored.get(k)!==m){await dbPut(key+k,imageBlob(m));t.stored.set(k,m);}
    for(const k of [...t.stored.keys()])if(!names.has(k)){await dbDelete(key+k);t.stored.delete(k);}
  });
}
function dropDraft(key){try{localStorage.removeItem(key);}catch(e){}queueImages(async()=>{await dbDelete(startingWith(key+'|'));await dbDelete('file:'+key);});}
function removeDraft(t){if(!t.hasDraft)return;t.hasDraft=false;setTrouble('text',false);dropDraft(draftKey(t));queueImages(async()=>t.stored.clear());}
// ほかのタブが使っていない下書き。新しい順
async function findDrafts(group){
  const used=await slotsInUse(),found=[];
  try{for(let i=0;i<localStorage.length;i++){const key=localStorage.key(i);if(key.startsWith(group)&&!used.has(key)&&!heldSlots.has(key))try{found.push({...JSON.parse(localStorage.getItem(key)),key,slot:key.slice(group.length),own:group!==NEW_GROUP});}catch(e){}}}catch(e){}
  return found.sort((a,b)=>b.time-a.time);
}
async function openDraft(d){
  const saved=new Map();
  try{
    const range=startingWith(d.key+'|'),[keys,blobs]=await Promise.all([dbRun('readonly',s=>s.getAllKeys(range)),dbRun('readonly',s=>s.getAll(range))]);
    keys.forEach((k,i)=>saved.set(k.slice(d.key.length+1),{blob:blobs[i]}));
  }catch(e){}
  const t=newTarget({docId:d.docId,baseId:d.baseId,own:d.own,slot:d.slot,stored:new Map(saved),hasDraft:true,...(d.own?{base:target.own?target.base:ownBase}:{})});
  try{t.file=await dbGet(fileKey(t))||null;}catch(e){}
  images=new Map([...(d.own?t.base.images:[]),...saved]);marks=bare(JSON.parse(d.marks));
  target=t;holdSlot(t);newStep();src.value=d.text;draw();newStep();
}
// 前の版のテンプレートが残した下書きを、いまの形に移す
async function importOldDraft(){
  for(const old of [APP.id+':'+location.pathname,APP.id])try{
    const text=localStorage.getItem(old);if(text===null)continue;
    let pictures=null;try{pictures=await dbGet(old);}catch(e){}
    if(text!==SAMPLE){
      const t=newTarget({}),key=draftKey(t);
      localStorage.setItem(key,JSON.stringify({text,marks:localStorage.getItem(old+':marks')||'{}',docId:t.docId,baseId:null,title:render(text).title,time:Date.now()}));
      for(const k in pictures||{}){const m=/^data:([^;,]+);base64,/.exec(pictures[k]);if(m)await dbPut(key+'|'+k,new Blob([decode64(pictures[k].slice(m[0].length))],{type:m[1]}));}
    }
    localStorage.removeItem(old);localStorage.removeItem(old+':marks');dbDelete(old).catch(()=>{});
  }catch(e){}
}
// 書きかけの一覧
const timeText=t=>new Date(t).toLocaleString('ja-JP',{month:'numeric',day:'numeric',hour:'2-digit',minute:'2-digit'});
async function showDrafts(note){
  const list=[...(state?await findDrafts(ownGroup()):[]),...await findDrafts(NEW_GROUP)];
  if(!list.length){say('書きかけはありません');return;}
  $('draftnote').textContent=note||'開く書きかけを選びます。';
  $('draftlist').replaceChildren(...list.map(d=>{
    const li=document.createElement('li'),p=document.createElement('p'),open=document.createElement('button'),del=document.createElement('button');
    const old=d.own&&state&&d.baseId!==state.id;
    p.innerHTML='<b>'+esc(d.title)+'</b><br>'+timeText(d.time)+'・'+d.text.length+'文字'+(old?'<br>ほかの人が保存する前の版に書いたもの':d.own?'':state?'<br>この画面で書いた別の'+APP.name:'');
    open.textContent='開く';open.className='main';open.onclick=async()=>{$('drafts').close();await openDraft(d);say('書きかけを開きました（「元に戻す」で前の文章に戻せます）'+(old?'。いまのファイルにはほかの人の変更が入っているので、上書きの前に確認が出ます':''));};
    del.textContent='消す';del.onclick=()=>{if(!confirm('「'+d.title+'」の書きかけを消しますか？'))return;dropDraft(d.key);li.remove();if(!$('draftlist').children.length)$('drafts').close();};
    li.append(p,open,del);return li;
  }));
  if(!$('drafts').open)$('drafts').showModal();
}
$('draftsx').onclick=()=>$('drafts').close();
$('opendraft').onclick=()=>showDrafts();

// ───── 元に戻す・やり直す ─────
// 1つの記録は {text,marks,images,target}。続けて入力していても、3秒ごとに区切る
const past=[],future=[];let last=null,lastEditAt=0,stepStartAt=0,composing=false,midInput=false; // midInput: 日本語の変換の途中
const newStep=()=>{lastEditAt=0;}; // 次の変更を、別の1回として記録する
function refresh(shown=render(src.value)){ // 目次ボタン・下書き・記録を更新
  cur=shown;
  const now={text:src.value,marks:markText(),images,target},t=Date.now();
  if(last&&(now.text!==last.text||now.marks!==last.marks||now.images!==last.images||now.target!==last.target)){
    if(!midInput&&(t-lastEditAt>1000||t-stepStartAt>3000||now.images!==last.images||now.target!==last.target)){past.push(last);if(past.length>300)past.shift();stepStartAt=t;}
    midInput=composing;lastEditAt=t;future.length=0;
  }
  last=now;document.title=cur.title;$('toc').setAttribute('aria-pressed',cur.toc);$('heads')?.setAttribute('aria-pressed',cur.heads);saveDraft();
}
function restore(from,to,done,none){
  if(viewing)return;
  if(!from.length){say(none);return;}
  to.push(last);const s=from.pop();
  src.value=s.text;marks=bare(JSON.parse(s.marks));images=s.images;target=s.target;last=s;typedInText=false;newStep();draw();say(done);
}
const undo=()=>restore(past,future,'1つ前に戻しました','これ以上は戻せません');
const redo=()=>restore(future,past,'1つ先に進めました','これ以上は進めません');
$('undo').onclick=undo;$('redo').onclick=redo;
let typedInText=false; // 左のテキスト欄に、ブラウザ側の「元に戻す」が使える入力があるか
document.addEventListener('keydown',e=>{
  if(!(e.ctrlKey||e.metaKey)||e.altKey)return;
  const k=e.key.toLowerCase(),dialog=document.querySelector('dialog[open]');
  if(k==='s'&&!e.shiftKey){ // ブラウザの「ページを保存」では編集した内容が入らないので、上書き保存にする
    e.preventDefault();if(dialog)return;
    if(viewing&&!isChanged())say('変更はありません（直すときは「編集する」を押します）');else overwrite();
    return;
  }
  if(dialog||viewing||e.target.closest&&e.target.closest('.ed')||e.target===src&&typedInText)return;
  if(k==='z'&&!e.shiftKey){e.preventDefault();undo();}else if(k==='y'||k==='z'){e.preventDefault();redo();}
});

// ───── 表示 ─────
// 表示を入れ替える。表示中の画像はそのまま使い回す
function paint(html){
  const t=document.createElement('template'),old=new Map(),key=i=>i.dataset.u+'\n'+(i.getAttribute('src')||'');t.innerHTML=html;
  out.querySelectorAll('.pic img').forEach(i=>{const k=key(i);if(!old.has(k))old.set(k,[]);old.get(k).push(i);});
  t.content.querySelectorAll('.pic img').forEach(i=>{const o=(old.get(key(i))||[]).shift();if(o){o.alt=i.alt;o.setAttribute('aria-label',i.getAttribute('aria-label'));i.replaceWith(o);}});
  out.replaceChildren(t.content);showWaiting();
}
// まだ変換していない画像を、見えているところから順に出す
let showing=false;
const waitingImages=()=>[...out.querySelectorAll('.pic img:not([src])')];
const reveal=i=>{const m=images.get(i.dataset.u);i.src=m?imageUrl(m):'#';};
async function showWaiting(){
  if(showing)return;showing=true;
  try{
    for(let list;(list=waitingImages()).length;await wait(0)){
      const until=performance.now()+12;
      const near=list.filter(i=>{const r=i.getBoundingClientRect();return r.bottom>-innerHeight&&r.top<innerHeight*2;});
      for(const i of near.length?near:list){reveal(i);if(performance.now()>until)break;}
    }
  }finally{showing=false;}
}
addEventListener('beforeprint',()=>waitingImages().forEach(reveal));
const side=$('side'),view=document.querySelector('.view');
const sideHtml=l=>l?'<b>目次</b><ul>'+l+'</ul>':'';
const markSide=sideNav(side,view,out);
function draw(){
  const shown=render(src.value,{edit:!viewing});
  if(viewing){cur=shown;document.title=cur.title;paint(cur.html);document.body.classList.toggle('hasside',!!cur.list);side.innerHTML=sideHtml(cur.list);markSide();}
  else{refresh(shown);paint(shown.html);}
}
function setMode(v){viewing=v;document.body.classList.toggle('viewing',v);$('edit').textContent=v?'編集する':'編集を終える';draw();}
let opened=!state; // 書きかけを確かめたか
$('edit').onclick=async()=>{
  say('');
  if(!viewing){setMode(true);if(isChanged())say(target.own||target.file?'まだ上書き保存していません':'ファイルに残すには「編集する」→「上書き保存」');return;}
  if(opened){setMode(false);return;}
  opened=true;
  const drafts=await findDrafts(ownGroup()),others=[...await slotsInUse()].some(k=>k.startsWith(ownGroup()));
  holdSlot(target);setMode(false);
  if(drafts.length===1&&drafts[0].baseId===state.id){await openDraft(drafts[0]);say('前の書きかけを開きました（「元に戻す」で保存済みの文章に戻せます）');}
  else if(drafts.length)await showDrafts(drafts.some(d=>d.baseId!==state.id)?'このファイルは、書きかけのあとに保存されています。書きかけを開くか、閉じていまのファイルの文章から編集します。':'書きかけが'+drafts.length+'つあります。');
  if(others)say('別のタブでも、この'+APP.name+'を編集しています');
};
src.addEventListener('compositionstart',()=>{composing=true;});out.addEventListener('compositionstart',()=>{composing=true;});
src.addEventListener('compositionend',()=>{composing=midInput=false;});out.addEventListener('compositionend',()=>{composing=midInput=false;});
src.oninput=()=>{typedInText=true;draw();};
// 出す・出さないは、先頭の「目次:」「手順チェック:」の行に書いておく
function setOption(name,on){
  const lines=src.value.split('\n'),v=name+': '+(on?'あり':'なし'),front=frontMatter(lines);
  if(front){const k=lines.findIndex((x,i)=>i>front.start&&i<front.end&&x.split(/[:：]/)[0].trim()===name&&/[:：]/.test(x));if(k>0)lines[k]=v;else lines.splice(front.end,0,v);}
  else lines.unshift('---',v,'---');
  newStep();setText(lines.join('\n'));say(name+(on?'を付けました':'を外しました'));
}
$('toc').onclick=()=>setOption('目次',!cur.toc);
function setText(t){src.value=t;typedInText=false;draw();}
// 左のテキスト欄を出す・隠す（次に開いたときも同じ状態にする）
function showText(on){document.querySelector('.work').classList.toggle('notext',!on);$('text').setAttribute('aria-pressed',on);}
$('text').onclick=()=>{const on=$('text').getAttribute('aria-pressed')!=='true';showText(on);try{localStorage.setItem(APP.id+'-textpane',on?'1':'0')}catch(e){}};
{let on=true;try{on=localStorage.getItem(APP.id+'-textpane')!=='0'}catch(e){}showText(on);}

// ───── 右側での編集を、左のテキストへ書き戻す ─────
let before='',dirty=false;
// 表示をテキストの書き方に戻す。太字とコードの中では、太字の記号を付けない
function toMarkdown(n,plain){
  if(n.nodeType===3)return n.data;
  if(n.nodeType!==1||/^(BR|BUTTON)$/.test(n.tagName))return '';
  if(n.dataset.md!==undefined)return n.dataset.md;
  const bold=/^(STRONG|B)$/.test(n.tagName),code=n.tagName==='CODE';
  const s=[...n.childNodes].map(c=>toMarkdown(c,plain||bold||code)).join('');
  if(!s)return '';
  if(bold)return plain||!s.trim()?s:'**'+s+'**';
  if(code)return '`'+s+'`';
  if(n.tagName==='A'&&!n.classList.contains('url'))return '['+s+']('+(n.dataset.u||n.getAttribute('href'))+')';
  return s;
}
const fieldText=el=>[...el.childNodes].map(n=>toMarkdown(n)).join('');
function replaceInText(line,col,len,s){const L=src.value.split('\n');L[line]=L[line].slice(0,col)+s+L[line].slice(col+len);const y=src.scrollTop;src.value=L.join('\n');src.scrollTop=y;typedInText=false;}
function writeBack(el){
  const {line,col,len,kind:name}=el.dataset,kind=KINDS[name];
  let s=(kind.raw?el.textContent:fieldText(el)).replace(/\n/g,' ').replace(/\u00a0/g,' ');
  if(kind.clean)s=kind.clean(s);
  replaceInText(+line,+col,+len,s);
  out.querySelectorAll('.ed[data-line="'+line+'"]').forEach(x=>{if(+x.dataset.col>+col)x.dataset.col=+x.dataset.col+s.length-len;});
  el.dataset.len=s.length;dirty=true;refresh();
}
const fieldOf=e=>e.target.closest&&e.target.closest('.ed');
out.addEventListener('focusin',e=>{const el=fieldOf(e);if(el){before=el.innerHTML;newStep();}});
out.addEventListener('input',e=>{
  const el=fieldOf(e);if(el)return writeBack(el);
  if(e.target.dataset.check){const l=+e.target.dataset.check;newStep();replaceInText(l,src.value.split('\n')[l].indexOf('[')+1,1,e.target.checked?'x':' ');refresh();}
  if(e.target.dataset.head){ // 冒頭のチェックリスト。見出しの行の先頭に [x] を付ける・外す
    const l=+e.target.dataset.head,m=src.value.split('\n')[l].match(/^(#+\s+)(\[[ xX]\]\s+)?/),old=(m[2]||'').length,mark=e.target.checked?'[x] ':'';
    newStep();replaceInText(l,m[1].length,old,mark);
    out.querySelectorAll('.ed[data-line="'+l+'"]').forEach(x=>{x.dataset.col=+x.dataset.col+mark.length-old;});
    refresh();
  }
});
out.addEventListener('focusout',e=>{
  const el=fieldOf(e);if(!el)return;
  if(KINDS[el.dataset.kind].required&&!fieldText(el).trim()){el.innerHTML=before;writeBack(el);}
  if(dirty&&!out.contains(e.relatedTarget)){dirty=false;paint(render(src.value,{edit:!viewing}).html);}
});
out.addEventListener('beforeinput',e=>{
  const el=fieldOf(e);if(!el)return;
  if(/^insert(Paragraph|LineBreak)$/.test(e.inputType)){e.preventDefault();el.blur();}
  else if(/^format(?!Bold)/.test(e.inputType)||/^(insertFromDrop|deleteByDrag)$/.test(e.inputType))e.preventDefault();
});
out.addEventListener('dragstart',e=>{if(!viewing)e.preventDefault();}); // 選んだ文字をドラッグしても動かない（消えない）ようにする
out.addEventListener('paste',e=>{if(fieldOf(e)){e.preventDefault();document.execCommand('insertText',false,e.clipboardData.getData('text/plain').replace(/\s*\n\s*/g,' ').trim());}});
out.addEventListener('click',e=>{if(fieldOf(e))e.preventDefault();});
// Ctrl + ↑↓ で前後の見出しへ、Esc で上のボタンへ
out.addEventListener('keydown',e=>{
  if(viewing||e.isComposing)return;
  if(e.key==='Escape'){e.preventDefault();$('edit').focus();return;}
  if(!e.ctrlKey||!/^Arrow(Up|Down)$/.test(e.key))return;
  e.preventDefault();
  const down=e.key==='ArrowDown',at=document.activeElement,heads=[...out.querySelectorAll('h1 .ed,h2 .ed,h3 .ed')];
  const next=down?heads.find(h=>at.compareDocumentPosition(h)&Node.DOCUMENT_POSITION_FOLLOWING):heads.reverse().find(h=>at.compareDocumentPosition(h)&Node.DOCUMENT_POSITION_PRECEDING);
  if(next){next.focus();next.scrollIntoView({block:'nearest'});}
});
// 外の画像は、押されてから読み込む
document.addEventListener('click',e=>{const b=e.target.closest&&e.target.closest('button.ext');if(!b)return;e.preventDefault();allowedOutside.add(b.dataset.u);draw();});
// 見つからない画像の案内。フォルダに入れて画面に戻ると出直す
out.addEventListener('error',e=>{if(e.target.tagName!=='IMG')return;let u=e.target.getAttribute('src');try{u=decodeURIComponent(u);}catch(x){}const d=document.createElement('span');d.className='noimg';d.textContent='画像が見つかりません: '+u.slice(0,200);e.target.replaceWith(d);},true);
window.addEventListener('focus',()=>{if(out.querySelector('.noimg')&&!document.activeElement.closest('.ed'))draw();});

// ───── 新しく作る・読み込む・画像を追加 ─────
// 別の手順書にする。前のファイルと下書きには、もう書き込まない
function detach(base,keepImages){
  target=newTarget({base});holdSlot(target);
  if(!keepImages){images=new Map();marks=bare();}
}
$('new').onclick=()=>{newStep();detach({text:SAMPLE,marks:'{}',images:new Map()});setText(SAMPLE);newStep();src.scrollTop=0;say('見本から始めます（「元に戻す」で前の文章に戻せます）');};
$('open').onclick=()=>$('fmd').click();
$('fmd').onchange=async e=>{
  const f=e.target.files[0];
  if(f){
    const t=await readText(f),next=render(t),same=next.titled&&cur.titled&&next.title===cur.title; // タイトルが同じなら、同じ手順書の文章を入れ直したとみなして画像を残す
    newStep();detach({text:null,marks:'{}',images:new Map()},same);setText(t);newStep();say(f.name+' を読み込みました');
  }
  e.target.value='';
};
$('img').onclick=()=>$('fimg').click();
$('fimg').onchange=async e=>{
  const files=[...e.target.files],renamed=[],t=target;e.target.value='';
  newStep();
  for(const [i,f] of files.entries()){
    say('画像を追加しています '+(i+1)+' / '+files.length);
    const m=await light(f);if(target!==t){say('画像の追加をやめました');return;}
    let name=f.name.replace(/[()\[\]\s]/g,'_'),fill=!images.has(name)&&cur.refs.has(name); // 文章に名前だけ書いてあった画像
    if(images.has(name)&&!await sameImage(images.get(name),m)){ // 同じ名前の別の画像は、番号を付けて両方残す
      const [,head,ext]=name.match(/^(.*?)(\.[^.]*)?$/);let n=2;while(images.has(head+'_'+n+(ext||''))||cur.refs.has(head+'_'+n+(ext||'')))n++;
      name=head+'_'+n+(ext||'');renamed.push(name);
    }
    if(!images.has(name))setImage(name,m);
    if(!fill)src.setRangeText('\n![]('+name+')\n',src.selectionEnd,src.selectionEnd,'end');
  }
  typedInText=false;draw();newStep();
  say(files.length?'画像を'+files.length+'枚追加しました'+(renamed.length?'（同じ名前の画像があるので '+renamed.join('、')+' にしました）':''):'');
};

// ───── 画像に描き込む画面 ─────
// job: いま描き込んでいる画像 {u:名前, img, w, h, a:[枠・矢印・文字・ぼかし], undo, sel:選んでいる番号, start:開いたときの a, drag, at:同じ画像の何番目か}
const paintDialog=$('paint'),paintCanvas=$('pcv'),paintSvg=$('psv'),paintBox=$('pbox');
let job=null,textInput=null;
const pen={t:'box',c:'#f03c00',s:2};
const sayPaint=t=>{$('pmsg').textContent=t;};
const penUnit=()=>Math.max(1,job.w/700),penSize=t=>+((t==='text'?[0,18,26,38]:[0,2.5,4,7])[pen.s]*penUnit()).toFixed(1);
const TIPS={sel:'動かしたい枠・矢印・文字を押して、ドラッグします',box:'囲みたいところをドラッグします',arrow:'矢印の根元から先に向かってドラッグします',text:'文字を置きたいところをクリックします',blur:'隠したいところをドラッグします（保存したあとは元に戻せません）'};
out.addEventListener('click',e=>{const b=e.target.closest&&e.target.closest('.mk');if(b)openPaint(b.dataset.u,b.parentNode.querySelector('img'));});
function openPaint(u,img){
  if(!img||!img.naturalWidth)return;
  const w=img.naturalWidth,h=img.naturalHeight,k=marks[u],a=k?JSON.parse(JSON.stringify(k.a)):[];
  if(k&&k.w!==w){const f=w/k.w,g=h/k.h;a.forEach(m=>{m.x*=f;m.y*=g;m.s*=f;if(m.t==='box'){m.w*=f;m.h*=g;}if(m.t==='arrow'){m.x2*=f;m.y2*=g;}});}
  job={u,img,w,h,a,undo:[],sel:-1,start:JSON.stringify(a),drag:null,at:[...out.querySelectorAll('.mk')].filter(b=>b.dataset.u===u).findIndex(b=>b.parentNode.contains(img))};
  paintCanvas.width=w;paintCanvas.height=h;paintSvg.setAttribute('viewBox','0 0 '+w+' '+h);
  if(!paintDialog.open)paintDialog.showModal();
  fitPaint();pickPen('t',a.length?'sel':'box');
}
function fitPaint(){if(!job)return;const r=$('pstage').getBoundingClientRect(),k=Math.min((r.width-32)/job.w,(r.height-32)/job.h,2);paintBox.style.width=job.w*k+'px';paintBox.style.height=job.h*k+'px';drawPaint();}
addEventListener('resize',fitPaint);
function pickPen(key,v){
  pen[key]=v;const m=job.a[job.sel];
  if(key==='t'){job.sel=-1;sayPaint(TIPS[v]);}
  else if(m&&m.t!=='blur'){keepStep();if(key==='c')m.c=v;else m.s=penSize(m.t);}
  drawPaint();
}
const keepStep=()=>{job.undo.push(JSON.stringify(job.a));};
// ぼかし。元の文字を読み取れないように、ごく粗い色だけを残して塗る
function drawBlur(){
  const g=paintCanvas.getContext('2d');g.imageSmoothingEnabled=true;g.imageSmoothingQuality='high';g.drawImage(job.img,0,0,job.w,job.h);
  for(const m of job.a)if(m.t==='blur'&&m.w>=1&&m.h>=1){
    const t=document.createElement('canvas');t.width=Math.max(1,Math.min(4,Math.floor(m.w/40)));t.height=Math.max(1,Math.min(3,Math.floor(m.h/40)));
    const q=t.getContext('2d');q.imageSmoothingQuality='high';q.fillStyle='#fff';q.fillRect(0,0,t.width,t.height);q.drawImage(job.img,m.x,m.y,m.w,m.h,0,0,t.width,t.height);
    g.fillStyle='#888';g.fillRect(m.x,m.y,m.w,m.h);g.drawImage(t,0,0,t.width,t.height,m.x,m.y,m.w,m.h);
  }
}
function drawPaint(){
  drawBlur();
  const z=job.w/(paintBox.clientWidth||job.w),hit=m=>{const a=' stroke="transparent" stroke-width="'+Math.max(+m.s||0,18*z)+'"';
    if(m.t==='box')return '<rect x="'+m.x+'" y="'+m.y+'" width="'+m.w+'" height="'+m.h+'" fill="none"'+a+' pointer-events="stroke"/>';
    if(m.t==='arrow')return '<path d="M'+m.x+' '+m.y+'L'+m.x2+' '+m.y2+'"'+a+' pointer-events="stroke"/>';
    if(m.t==='blur')return '<rect x="'+m.x+'" y="'+m.y+'" width="'+m.w+'" height="'+m.h+'" fill="transparent" stroke="#fff" stroke-width="'+1.5*z+'" stroke-dasharray="'+5*z+'" pointer-events="all"/>';
    return '';};
  const pts=m=>m.t==='arrow'?[['a',m.x,m.y],['b',m.x2,m.y2]]:m.t==='text'?[]:[['nw',m.x,m.y],['ne',m.x+m.w,m.y],['sw',m.x,m.y+m.h],['se',m.x+m.w,m.y+m.h]];
  paintSvg.innerHTML=job.a.map((m,i)=>'<g data-i="'+i+'"'+(i===job.sel?' class="on"':'')+'>'+hit(m)+shape(m)+'</g>').join('');
  const m=job.a[job.sel];
  if(m){
    let h='';
    if(m.t==='text'){const b=paintSvg.querySelector('g.on text').getBBox();h='<rect x="'+(b.x-4*z)+'" y="'+b.y+'" width="'+(b.width+8*z)+'" height="'+b.height+'" fill="none" stroke="#36588f" stroke-width="'+1.5*z+'" stroke-dasharray="'+4*z+'" pointer-events="none"/>';}
    paintSvg.insertAdjacentHTML('beforeend',h+pts(m).map(([k,x,y])=>'<circle data-h="'+k+'" cx="'+x+'" cy="'+y+'" r="'+7*z+'" fill="#fff" stroke="#36588f" stroke-width="'+2.5*z+'"/>').join(''));
  }
  paintSvg.classList.toggle('sel',pen.t==='sel');
  for(const [id,k] of [['ptool','t'],['pcol','c'],['psize','s']])$(id).querySelectorAll('button').forEach(b=>b.setAttribute('aria-pressed',b.dataset[k]===String(pen[k])));
  $('pundo').disabled=!job.undo.length;$('pdel').disabled=!m;$('pclear').disabled=$('pnext').disabled=!job.a.length;
}
$('ptool').onclick=e=>{const b=e.target.closest('button');if(b){endText();pickPen('t',b.dataset.t);}};
$('pcol').onclick=e=>{const b=e.target.closest('button');if(b)pickPen('c',b.dataset.c);};
$('psize').onclick=e=>{const b=e.target.closest('button');if(b)pickPen('s',+b.dataset.s);};
const pointerXY=e=>{const r=paintSvg.getBoundingClientRect(),f=(v,m)=>+Math.max(0,Math.min(m,v)).toFixed(1);return [f((e.clientX-r.left)/r.width*job.w,job.w),f((e.clientY-r.top)/r.height*job.h,job.h)];};
paintSvg.addEventListener('pointerdown',e=>{
  if(e.button||!job)return;e.preventDefault();
  if(textInput){endText();return;}
  const [x,y]=pointerXY(e),g=e.target.closest('[data-i]'),i=g?+g.dataset.i:-1,hd=e.target.dataset.h;
  if(hd)job.drag={k:'h',hd};
  else if(i>=0&&(pen.t==='sel'||i===job.sel)){job.sel=i;job.drag={k:'m'};}
  else if(pen.t==='sel'){job.sel=-1;drawPaint();return;}
  else if(pen.t==='text'){job.sel=-1;drawPaint();startText(x,y,-1);return;}
  else job.drag={k:'n'};
  Object.assign(job.drag,{x,y,was:JSON.stringify(job.a),o:job.a[job.sel]&&{...job.a[job.sel]}});
  paintSvg.setPointerCapture(e.pointerId);drawPaint();
});
paintSvg.addEventListener('pointermove',e=>{
  const d=job&&job.drag;if(!d)return;const [x,y]=pointerXY(e);
  if(d.k==='n'){
    if(!d.made){if(Math.hypot(x-d.x,y-d.y)<6*job.w/paintBox.clientWidth)return;d.made=true;job.sel=job.a.push({t:pen.t,x:d.x,y:d.y,c:pen.c,s:penSize(pen.t)})-1;}
    const m=job.a[job.sel];
    if(m.t==='arrow'){m.x2=x;m.y2=y;}else setRect(m,d.x,d.y,x,y);
  }else{
    const m=job.a[job.sel],o=d.o,R=v=>+v.toFixed(1);d.made=true;
    if(d.k==='m'){
      const dx=x-d.x,dy=y-d.y;
      if(m.t==='arrow'){m.x=R(o.x+dx);m.y=R(o.y+dy);m.x2=R(o.x2+dx);m.y2=R(o.y2+dy);}
      else{m.x=R(Math.max(0,Math.min(job.w-(o.w||0),o.x+dx)));m.y=R(Math.max(0,Math.min(job.h-(o.h||o.s||0),o.y+dy)));}
    }else if(m.t==='arrow'){if(d.hd==='a'){m.x=x;m.y=y;}else{m.x2=x;m.y2=y;}}
    else setRect(m,d.hd.includes('w')?o.x+o.w:o.x,d.hd.includes('n')?o.y+o.h:o.y,x,y);
  }
  drawPaint();
});
function setRect(m,x,y,x2,y2){const R=v=>+v.toFixed(1);m.x=R(Math.min(x,x2));m.y=R(Math.min(y,y2));m.w=R(Math.abs(x2-x));m.h=R(Math.abs(y2-y));}
const endDrag=()=>{const d=job&&job.drag;if(!d)return;job.drag=null;if(d.made&&d.was!==JSON.stringify(job.a))job.undo.push(d.was);drawPaint();};
paintSvg.addEventListener('pointerup',endDrag);paintSvg.addEventListener('pointercancel',endDrag);
paintSvg.addEventListener('dblclick',e=>{const g=e.target.closest('[data-i]'),i=g?+g.dataset.i:-1,m=job.a[i];if(m&&m.t==='text')startText(m.x,m.y,i);});
function startText(x,y,i){
  endText();
  const t=document.createElement('input');t.id='ptext';t.placeholder='文字を入れて Enter';t.value=i>=0?job.a[i].v:'';
  paintBox.append(t);const k=paintBox.clientWidth/job.w;t.style.left=Math.max(0,Math.min(x*k,paintBox.clientWidth-260))+'px';t.style.top=y*k+'px';
  textInput={t,x,y,i};
  t.onkeydown=e=>{e.stopPropagation();if(e.isComposing||e.keyCode===229)return;if(e.key==='Enter'){e.preventDefault();endText();}else if(e.key==='Escape'){e.preventDefault();t.value=i>=0?job.a[i].v:'';endText();}};
  setTimeout(()=>t.focus());
}
function endText(){
  if(!textInput)return;const {t,x,y,i}=textInput,v=t.value.trim();textInput=null;t.remove();
  if(i>=0){if(v&&v!==job.a[i].v){keepStep();job.a[i].v=v;}}
  else if(v){keepStep();job.sel=job.a.push({t:'text',x,y,v,c:pen.c,s:penSize('text')})-1;}
  drawPaint();
}
function undoPaint(){endText();if(job.undo.length){job.a=JSON.parse(job.undo.pop());job.sel=-1;drawPaint();}}
function deleteMark(){if(job.a[job.sel]){keepStep();job.a.splice(job.sel,1);job.sel=-1;drawPaint();}}
$('pundo').onclick=undoPaint;$('pdel').onclick=deleteMark;
$('pclear').onclick=()=>{endText();keepStep();job.a=[];job.sel=-1;drawPaint();};
$('pcancel').onclick=()=>paintDialog.close();
// キーボードで描き込む。真ん中に入れてから、矢印キーで動かす
const MARK_NAMES={box:'枠',arrow:'矢印',text:'文字',blur:'ぼかし'};
const sayMark=()=>{const m=job.a[job.sel];if(m)sayPaint(MARK_NAMES[m.t]+(m.t==='text'?'「'+m.v+'」':'')+' '+(job.sel+1)+' / '+job.a.length+'。矢印キーで動かします'+(m.t==='text'?'':'。Shift + 矢印キーで大きさを変えます'));};
$('padd').onclick=()=>{
  endText();const {w,h}=job,t=pen.t==='sel'?'box':pen.t;
  if(t==='text'){startText(w/2,h/2,-1);return;}
  keepStep();
  job.sel=job.a.push({t,c:pen.c,s:penSize(t),...(t==='arrow'?{x:w*.4,y:h*.6,x2:w*.5,y2:h*.5}:{x:w*.35,y:h*.4,w:w*.3,h:h*.2})})-1;
  drawPaint();sayMark();
};
$('pnext').onclick=()=>{endText();job.sel=(job.sel+1)%job.a.length;drawPaint();sayMark();};
function nudge(m,dx,dy,resize){
  const R=v=>+v.toFixed(1),clamp=(v,max)=>R(Math.max(0,Math.min(max,v)));
  if(resize){if(m.t==='arrow'){m.x2=clamp(m.x2+dx,job.w);m.y2=clamp(m.y2+dy,job.h);}else if(m.t!=='text'){m.w=R(Math.max(6,Math.min(job.w-m.x,m.w+dx)));m.h=R(Math.max(6,Math.min(job.h-m.y,m.h+dy)));}return;}
  if(m.t==='arrow'){m.x=R(m.x+dx);m.y=R(m.y+dy);m.x2=R(m.x2+dx);m.y2=R(m.y2+dy);}
  else{m.x=clamp(m.x+dx,job.w-(m.w||0));m.y=clamp(m.y+dy,job.h-(m.h||m.s||0));}
}
paintDialog.addEventListener('keydown',e=>{
  const arrow={ArrowLeft:[-1,0],ArrowRight:[1,0],ArrowUp:[0,-1],ArrowDown:[0,1]}[e.key],m=job&&job.a[job.sel];
  if(e.key==='Delete'||e.key==='Backspace'){e.preventDefault();deleteMark();}
  else if((e.ctrlKey||e.metaKey)&&e.key.toLowerCase()==='z'){e.preventDefault();undoPaint();}
  else if(arrow&&m&&!job.drag){e.preventDefault();const step=Math.max(1,job.w/100);if(!e.repeat)keepStep();nudge(m,arrow[0]*step,arrow[1]*step,e.shiftKey);drawPaint();}
});
paintDialog.addEventListener('cancel',e=>{if(e.target===paintDialog&&job&&job.start!==JSON.stringify(job.a)){e.preventDefault();job.sel=-1;drawPaint();sayPaint('描き込みを残すなら「完了」、捨てるなら「やめる」を押します');}});
paintDialog.addEventListener('close',()=>{job=null;if(textInput){textInput.t.remove();textInput=null;}paintSvg.innerHTML='';paintCanvas.width=paintCanvas.height=1;});
$('pdone').onclick=async()=>{
  endText();
  const {u:ref,w,h,a,at,start}=job,keep=a.filter(m=>m.t!=='blur');
  if(start===JSON.stringify(a)){paintDialog.close();return;}
  let burned=marks[ref]&&marks[ref].b||0,blurred=null; // b: ぼかしを画像に入れた回数
  if(keep.length<a.length){
    sayPaint('ぼかしを画像に入れています');$('pdone').disabled=$('pcancel').disabled=true;
    try{blurred=await light(await new Promise((ok,ng)=>paintCanvas.toBlob(x=>x?ok(x):ng(Error('empty')),'image/png')));burned++;}
    catch(e){sayPaint('images フォルダの画像にはぼかしを入れられません。同じ画像を「画像を追加」で入れると使えます');return;}
    finally{$('pdone').disabled=$('pcancel').disabled=false;}
  }
  newStep();
  if(blurred)setImage(ref,blurred);
  if(keep.length||burned)marks[ref]={w,h,a:keep,...(burned?{b:burned}:{})};else delete marks[ref];
  paintDialog.close();draw();newStep();
  const back=[...out.querySelectorAll('.mk')].filter(b=>b.dataset.u===ref)[Math.max(0,at)];if(back)back.focus({preventScroll:true});
  say('描き込みを入れました');
};

// ───── 保存 ─────
function download(name,body,type,note=''){const a=document.createElement('a');a.href=URL.createObjectURL(new Blob([body],{type}));a.download=name;a.click();setTimeout(()=>URL.revokeObjectURL(a.href),20000);say(name+' を保存しました'+note);}
const fileName=()=>cur.title.replace(/[\\/:*?"<>|]/g,'_');
const workName=()=>fileName()+'_編集用.html';
$('savemd').onclick=()=>download(fileName()+'.md',src.value,'text/markdown');

// images フォルダの画像。選んだフォルダと、軽くした結果を覚えておき、次の保存で使い回す
let folder=null; // {find:名前からファイルを探す関数, done:名前 → {size,time,image}}
let askFolder=false; // 「フォルダを選び直す」が押された
const without=new Set(); // 「このまま保存する」と答えた、見つからない画像
const FOLDER_KEY='images:'+HERE.replace(/[^\/]*$/,'');
// フォルダの中の1つ。大文字と小文字の違いは気にしない
async function childOf(dir,name,kind){
  const get=n=>kind==='directory'?dir.getDirectoryHandle(n):dir.getFileHandle(n);
  try{return await get(name);}catch(e){if(e.name!=='NotFoundError')throw e;}
  for await(const [n,h] of dir)if(h.kind===kind&&n.toLowerCase()===name.toLowerCase())return h;
  return null;
}
async function fileAt(dir,parts){
  try{
    for(const p of parts.slice(0,-1))if(!(dir=await childOf(dir,p,'directory')))return null;
    const h=await childOf(dir,parts.at(-1),'file');return h&&await h.getFile();
  }catch(e){return null;}
}
// 選んだのが images の1つ上、images そのもの、もっと上のどれでも見つける
async function findInDirectory(dir,ref){
  const parts=imgPath(ref).split('/').filter(Boolean),hit=await fileAt(dir,parts)||parts.length>1&&await fileAt(dir,parts.slice(1));
  if(hit)return hit;
  for await(const [,h] of dir)if(h.kind==='directory'){const f=await fileAt(h,parts);if(f)return f;}
  return null;
}
// フォルダを選ぶ画面がないブラウザ用。ファイルの一覧から探す
function findInList(files,ref){
  const path=imgPath(ref).toLowerCase(),tail=path.replace(/^[^\/]+\//,''),rel=x=>x.webkitRelativePath.toLowerCase();
  return files.find(x=>rel(x)===path||rel(x).endsWith('/'+path))||files.find(x=>rel(x).split('/').slice(1).join('/')===tail);
}
const pickList=()=>new Promise(ok=>{const i=$('fdir');i.onchange=()=>{const f=[...i.files];i.value='';ok(f);};i.oncancel=()=>ok(null);i.click();});
// 画像が入っているフォルダを選んでもらう。やめたら null、画像を入れずに保存するときは 'none'
async function chooseFolder(){
  let known=null;try{known=window.showDirectoryPicker&&await dbGet(FOLDER_KEY)||null;}catch(e){}
  const read={mode:'read'},use=dir=>({find:ref=>findInDirectory(dir,ref),done:new Map()});
  try{if(known&&!askFolder&&await known.queryPermission(read)==='granted')return use(known);}catch(e){known=null;}
  const how=await ask('文章で使っている画像を、保存するファイルの中に入れます。画像が入っているフォルダ（images）を選んでください。外部には送信しません。'+(window.showDirectoryPicker?'\n\nブラウザにファイルの表示の許可を聞かれたら、「許可」を押します。':''),[['やめる',null],['画像を入れずに保存する','none'],...(known?[['前と同じ「'+known.name+'」を使う','known',!askFolder]]:[]),['フォルダを選ぶ','pick',!known||askFolder]]);
  if(!how||how==='none')return how;
  if(how==='known')return await known.requestPermission(read)==='granted'?use(known):null;
  if(!window.showDirectoryPicker){const files=await pickList();return files&&{find:async ref=>findInList(files,ref),done:new Map()};}
  let start=known;try{start=start||await dbGet(DIR_KEY)||await dbGet('dir:last');}catch(e){}
  try{const dir=await showDirectoryPicker({...read,...(start?{startIn:start}:{})});dbPut(FOLDER_KEY,dir).catch(()=>{});return use(dir);}
  catch(e){if(e.name==='AbortError')return null;throw e;}
}
// 保存するファイルに入れる、images フォルダの画像を集める。やめたときは null。入れられなかった画像の名前は、結果の missing に入れる
async function folderImages(){
  const need=[...cur.refs].filter(r=>!images.has(r)&&!isOutside(r)&&safe(r)!=='#');
  while(true){
    const got=new Map(),missing=[];got.missing=missing;
    if(!need.length)return got;
    if(!folder){
      let f;try{f=await chooseFolder();}catch(e){say('フォルダを開けませんでした: '+e.message);return null;}
      if(!f){say('保存をやめました');return null;}
      if(f==='none'){missing.push(...need);return got;}
      folder=f;askFolder=false;
    }
    for(const [i,ref] of need.entries()){
      say('画像をファイルに入れる準備をしています '+(i+1)+' / '+need.length);
      try{
        const file=await folder.find(ref);let hit=folder.done.get(ref);
        if(!file)throw 0;
        await file.slice(0,1).arrayBuffer(); // 選んだあとに入れ替わって読めなくなったファイルは、見つからない扱いにする
        if(!hit||hit.size!==file.size||hit.time!==file.lastModified)folder.done.set(ref,hit={size:file.size,time:file.lastModified,image:await light(file)});
        got.set(ref,hit.image);without.delete(ref);
      }catch(e){missing.push(ref);}
    }
    // 1枚も見つからないときは、違うフォルダかもしれないので毎回聞く
    if(!missing.length||got.size&&missing.every(x=>without.has(x)))return got;
    say('');
    const how=await ask('見つからない画像が'+missing.length+'枚あります。\n'+missing.slice(0,8).join('\n')+(missing.length>8?'\nほか'+(missing.length-8)+'枚':'')+'\n\nこのまま保存すると、見つからない画像のほかは全部入ります。',[['やめる',null],['フォルダを選び直す','again'],['このまま保存する','go',true]]);
    if(!how){say('保存をやめました');return null;}
    if(how==='go'){missing.forEach(x=>without.add(x));return got;}
    folder=null;askFolder=true;
  }
}
const lackNote=extra=>extra.missing.length?'（入っていない画像: '+extra.missing.slice(0,3).join('、')+(extra.missing.length>3?' ほか'+(extra.missing.length-3)+'枚':'')+'）':'';
// 保存するファイルを作る。先頭に番号だけを書いておき、上書きの前の確認で全体を読まなくて済むようにする
async function build(extra){
  const id=newId(),text=src.value,markJson=markText(),used=new Map([...cur.refs].map(r=>[r,images.get(r)||extra.get(r)]).filter(x=>x[1])),docId=target.docId,base={text,marks:markJson,images};
  const c=shell.cloneNode(true),s=document.createElement('script');
  c.querySelector('title').textContent=cur.title;
  s.type='application/json';s.id='state';s.textContent=JSON.stringify({id,doc:docId,text,marks:JSON.parse(markJson)}).replace(/</g,'\\u003c');
  const at=document.createComment('images');c.querySelector('#sample').before(s,at);
  const html=c.outerHTML,cut=html.indexOf('<!--images-->',html.indexOf('id="state"')),parts=['<!doctype html>\n<!--'+APP.id+' '+docId+' '+id+'-->\n'+html.slice(0,cut)];
  for(const [name,m] of used)parts.push('<script type="text/plain" class="image" data-type="'+esc(imageType(m))+'" data-name="'+esc(name)+'">',await imageBase64(m),'<\/script>\n');
  parts.push(html.slice(cut+13));
  return {id,base,blob:new Blob(parts,{type:'text/html'})};
}
async function saveWork(){const extra=await folderImages();if(extra)download(workName(),(await build(extra)).blob,'text/html',lackNote(extra));}
$('savework').onclick=saveWork;

// ファイルに入っている手順書の番号 {doc,id}。空なら {empty:true}、手順書でなければ null
async function versionOf(handle){
  const f=await handle.getFile();if(!f.size)return {empty:true};
  const m=(await f.slice(0,300).text()).match(/<!--(?:tejun|teian) (\w+) (\w+)-->/);if(m)return {doc:m[1],id:m[2]};
  try{const s=JSON.parse(new DOMParser().parseFromString(await f.text(),'text/html').getElementById('state').textContent);return {doc:s.doc||s.id,id:s.id};}catch(e){return null;} // 前の版で保存したファイル
}
// ファイルを選ぶ画面を開く場所。同じフォルダで前に保存したファイル、なければ最後に保存したファイルの場所にする
const DIR_KEY='dir:'+HERE.replace(/[^\/]*$/,'');
async function pickerOptions(){
  const types=[{description:APP.name,accept:{'text/html':['.html']}}];
  try{const h=target.own&&await dbGet(DIR_KEY)||await dbGet('dir:last');return h?{startIn:h,types}:{types};}catch(e){return {types};}
}
const openName=()=>{try{return decodeURIComponent(location.pathname.split('/').pop());}catch(e){return '';}};
const openPath=()=>{try{return decodeURIComponent(location.protocol==='file:'?(location.host?'//'+location.host:'')+location.pathname.replace(/^\/(?=[A-Za-z]:)/,''):openName());}catch(e){return '';}};
const CANCEL=[['やめる',null,true]];
async function allowWrite(h){
  const w={mode:'readwrite'};if(await h.queryPermission(w)==='granted')return true;
  return await needClick('ファイルに書き込む許可を、ブラウザに出します。','続ける')&&await h.requestPermission(w)==='granted';
}
// いま開いているファイルを選んでもらう
async function pickOpenFile(){
  say('いま開いているファイルを選んでください: '+openPath());
  const [h]=await showOpenFilePicker(await pickerOptions());
  if(h.name!==openName()&&await ask('選んだファイルは「'+h.name+'」です。いま開いているのは「'+openName()+'」なので、別の'+APP.name+'を上書きするかもしれません。',[...CANCEL,['「'+h.name+'」に上書きする',true]])!==true)return null;
  return h;
}
// 上書きしてよいかを確かめる。確認が済んだ版の番号を返す（やめたら undefined）
async function confirmVersion(t,h,accepted){
  const v=await versionOf(h);
  if(t.own&&(!v||v.doc!==t.docId)){t.file=null;say('選んだファイルは、いま開いている'+APP.name+'と違います');return undefined;}
  const id=v?v.id||'':'?';
  if(id===''||id===t.baseId||id===accepted)return id;
  const text=v&&v.doc===t.docId?'このファイルは、開いたあとに別の画面か別の人が保存しています。上書きすると、その変更は消えます。':'「'+h.name+'」には、別の'+(v?APP.name:'内容')+'が入っています。上書きすると、その内容は消えます。';
  if(await ask(text,[...CANCEL,['いまの内容で上書きする',true]])===true)return id;
  say('保存をやめました');return undefined;
}
async function writeFile(t,h,extra,accepted){
  // 同じパソコンの別のタブとは順番に書く
  const turn=work=>navigator.locks?navigator.locks.request(APP.id+'-save:'+t.docId,work):work();
  return turn(async()=>{
    const made=await build(extra);
    accepted=await confirmVersion(t,h,accepted);if(accepted===undefined)return false;
    const w=await h.createWritable();
    try{
      await w.write(made.blob);
      if(await confirmVersion(t,h,accepted)===undefined){await w.abort();return false;} // 書き終える直前にもう一度
    }catch(e){try{await w.abort();}catch(x){}throw e;}
    await w.close();
    const v=await versionOf(h);
    t.file=h;
    if(!v||v.id!==made.id){say('ほかの人が同時に保存したので、あなたの内容は入っていません。書きかけは残っています。もう一度「上書き保存」を押すと確認できます');return false;}
    t.baseId=made.id;t.base=made.base;if(t.own){state.id=made.id;ownBase=made.base;}
    dbPut('dir:last',h).catch(()=>{});if(t.own)dbPut(DIR_KEY,h).catch(()=>{});
    if(target===t&&!viewing)refresh();else if(target===t)saveDraft();
    if(t.own||t.hasDraft)queueImages(()=>dbPut(fileKey(t),h));
    return true;
  });
}
let saving=false;
async function overwrite(){
  if(saving)return;saving=true;
  const t=target;
  try{
    if(!window.showSaveFilePicker){const extra=await folderImages();if(extra){download(workName(),(await build(extra)).blob,'text/html');say('このブラウザでは上書きできないので、新しいファイルで保存しました'+lackNote(extra));}return;}
    let h=t.file,extra=null,accepted;
    if(!h&&!t.own){ // 名前を付けて保存。いまあるファイルを選ぶと、その時点でブラウザが中身を空にするので、画像の準備を先に済ませる
      extra=await folderImages();if(!extra)return;
      if(!await needClick('画像の準備ができました。保存する場所を選びます。','保存する場所を選ぶ')){say('保存をやめました');return;}
      h=await showSaveFilePicker({...await pickerOptions(),suggestedName:workName()});
    }else if(!h)h=await pickOpenFile();
    if(!h||!await allowWrite(h)){say('保存をやめました');return;}
    if(!extra){
      accepted=await confirmVersion(t,h);if(accepted===undefined)return;
      extra=await folderImages();if(!extra)return;
    }
    if(target!==t){say('別の文章に切り替わったので、保存をやめました');return;}
    say('保存しています');
    if(await writeFile(t,h,extra,accepted))say(h.name+' に上書き保存しました'+lackNote(extra));
  }catch(e){
    if(e.name==='NotFoundError')t.file=null;
    say(e.name==='AbortError'?'保存をやめました':e.name==='NotFoundError'?'ファイルが見つかりません。もう一度押すと選び直せます':/^(SecurityError|NotAllowedError)$/.test(e.name)?'もう一度「上書き保存」を押してください':'保存できませんでした: '+e.message);
  }finally{saving=false;}
}
$('over').onclick=overwrite;
if(state)dbGet('file:'+HERE).then(h=>{if(h&&target.own&&!target.file)target.file=h;}).catch(()=>{});

// 完成版。見るだけのHTMLを作る（中身の形は、テンプレートごとの finalPage で決める）
const finalScripts=r=>[r.html.includes('class="copy"')?'document.addEventListener("click",'+copyClick+');':'',
  r.html.includes('<img ')?zoomImage+'document.addEventListener("click",zoomImage);document.addEventListener("keydown",zoomImage);':''];
$('save').onclick=async()=>{
  const extra=await folderImages();if(!extra)return;
  const pictures=[],src64=ref=>{const m=images.get(ref)||extra.get(ref);return m?'\u0001'+(pictures.push(m)-1)+'\u0001':screenSrc(ref);};
  const r=render(src.value.replace(/\u0001/g,''),{final:true,src:src64,missing:new Set(extra.missing)});
  const parts=finalPage(r).split(/\u0001(\d+)\u0001/);
  for(let i=1;i<parts.length;i+=2){const m=pictures[+parts[i]];parts[i]='data:'+esc(imageType(m))+';base64,'+await imageBase64(m);}
  download(fileName()+'.html',new Blob(parts),'text/html',lackNote(extra));
};

// ───── 使い方と「ファイル」の一覧 ─────
const help=$('help'),menu=$('menu');
$('how').onclick=()=>{help.showModal();help.scrollTop=0;};
$('helpx').onclick=()=>help.close();
help.onclick=e=>{if(e.target===help)help.close();};
document.addEventListener('click',e=>{if(menu.open&&!e.target.closest('#menu summary'))menu.open=false;});
document.addEventListener('keydown',e=>{if(e.key==='Escape'&&menu.open){menu.open=false;menu.querySelector('summary').focus();}});

// ───── 起動 ─────
src.value=state?state.text:SAMPLE;
setMode(viewing);
target.base.marks=markText();
(async()=>{
  if(!state){
    holdSlot(target);const first=target,text=src.value;
    await importOldDraft();
    const drafts=await findDrafts(NEW_GROUP);
    if(drafts.length&&target===first&&src.value===text){await openDraft(drafts[0]);past.length=0;say('前の書きかけを開きました'+(drafts.length>1?'。ほかにも'+(drafts.length-1)+'つあります（「ファイル」→「書きかけを開く」）':''));}
    return;
  }
  const mine=await findDrafts(ownGroup()),other=await findDrafts(NEW_GROUP);
  if(opened)return;
  if(mine.length)say(mine.some(d=>d.baseId!==state.id)?'書きかけのあとに、このファイルが保存されています（「編集する」で書きかけを選べます）':'書きかけがあります（「編集する」で続きを開けます）');
  else if(other.length)say('この画面で書いた、別の'+APP.name+'の書きかけがあります（「編集する」→「ファイル」→「書きかけを開く」）');
})();
