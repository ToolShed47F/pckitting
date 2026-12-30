// ───── 起動時に、保存したファイルの中身を取り出す ─────
// 画像は名前ごとの <script class="image"> に base64 のまま入っている。画面に出すときに1枚ずつ変換する
const SAMPLE=$('sample').textContent;
const state=$('state')?JSON.parse($('state').textContent):null; // 保存した手順書なら {id,doc,text,marks}
const fileImages=new Map();
document.querySelectorAll('script.image').forEach(s=>{fileImages.set(s.dataset.name,{type:s.dataset.type,base64:s.textContent});s.remove();});
$('state')?.remove();
const shell=document.documentElement.cloneNode(true); // 保存するファイルのもと。使っている間に画面へ増えたものは入らない
shell.removeAttribute('data-theme');

// ───── 小さな道具 ─────
const unesc=s=>s.replace(/&(amp|lt|gt|quot);/g,(_,n)=>({amp:'&',lt:'<',gt:'>',quot:'"'}[n]));
const safe=u=>/^[\s\x00-\x1f]*(javascript|vbscript|data):/i.test(u)?'#':u;
const say=t=>{$('msg').textContent=t;};
const newId=()=>Date.now().toString(36)+Math.random().toString(36).slice(2,7);
const bare=o=>Object.assign(Object.create(null),o); // 画像の名前をキーにする入れ物（constructor などの名前でも困らない）
const wait=ms=>new Promise(r=>setTimeout(r,ms));
// 画面の中で選んでもらう。選んだボタンの値を返す（閉じたら null）
function ask(text,choices){
  return new Promise(ok=>{
    const d=$('ask');let picked=null;
    $('asktext').textContent=text;
    $('askbtns').replaceChildren(...choices.map(([label,value,main])=>{const b=document.createElement('button');b.textContent=label;if(main)b.className='main';b.onclick=()=>{picked=value;d.close();};return b;}));
    d.onclose=()=>ok(picked);d.showModal();
  });
}
// ファイルを選ぶ画面は、クリックの直後でないと開けない。時間がたっていたら、もう一度押してもらう
async function needClick(text,label){return !navigator.userActivation||navigator.userActivation.isActive||await ask(text,[['やめる',null],[label,true,true]])===true;}

// ───── 完成版にも同じものを入れる部品（ほかの関数を使わない） ─────
const COPY='<button type="button" class="copy">コピー</button>';
function copyClick(e){
  const b=e.target.closest&&e.target.closest('.copy');if(!b)return;
  e.preventDefault();
  const box=b.closest('.code'),text=(box?box.querySelector('pre'):b.previousElementSibling).textContent;
  const done=ok=>{b.textContent=ok?'コピー済み':'失敗';setTimeout(()=>{b.textContent='コピー';},1500);};
  const old=()=>{const a=document.createElement('textarea');a.value=text;a.style.cssText='position:fixed;opacity:0';document.body.append(a);a.select();let ok=false;try{ok=document.execCommand('copy');}catch(x){}a.remove();done(ok);};
  if(navigator.clipboard)navigator.clipboard.writeText(text).then(()=>done(true),old);else old();
}
document.addEventListener('click',copyClick);
// 画像をクリックか Enter・スペースで拡大
function zoomImage(e){
  if(e.type==='keydown'&&e.key!=='Enter'&&e.key!==' ')return;
  const i=e.target;if(!i.matches||!i.matches('.doc .pic img')||!i.naturalWidth)return;
  e.preventDefault();
  const d=document.createElement('dialog'),b=new Image(),w=document.createElement('div'),k=i.parentNode.querySelector('.mark');d.className='big';d.setAttribute('aria-label',(i.alt||'画像')+'（Escで閉じる）');b.src=i.src;b.alt=i.alt;w.append(b);if(k)w.append(k.cloneNode(true));d.append(w);
  if(i.alt){const p=document.createElement('p');p.textContent=i.alt;d.append(p);}
  const fit=()=>{const s=Math.min(innerWidth*.96/i.naturalWidth,(innerHeight*.96-(i.alt?34:0))/i.naturalHeight,2);b.style.width=i.naturalWidth*s+'px';d.style.width=b.style.width;};
  fit();addEventListener('resize',fit);
  d.onclick=()=>d.close();d.onclose=()=>{removeEventListener('resize',fit);d.remove();};
  document.body.append(d);d.showModal();
}
document.addEventListener('click',zoomImage);document.addEventListener('keydown',zoomImage);
// 左の目次の色付けとクリック
function sideNav(side,view,out){
  let marking=0,clicked='';
  const mark=()=>{
    if(!side.offsetWidth)return;
    const top=view.getBoundingClientRect().top+60,hs=[...out.querySelectorAll('h2[id],h3[id]')];let on=hs[0];
    if(view.scrollTop+view.clientHeight>=view.scrollHeight-2&&view.scrollTop>0)on=hs[hs.length-1];else for(const h of hs){if(h.getBoundingClientRect().top<=top)on=h;else break;}
    if(clicked){const c=document.getElementById(clicked);if(c)on=c;}
    const a=on&&side.querySelector('a[href="#'+on.id+'"]'),was=side.querySelector('a.on');if(!a||a===was)return;
    if(was){was.classList.remove('on');was.removeAttribute('aria-current');}a.classList.add('on');a.setAttribute('aria-current','true');
    const r=a.getBoundingClientRect(),s=side.getBoundingClientRect();if(r.top<s.top+40||r.bottom>s.bottom-60)side.scrollTop+=r.top-s.top-s.height/2;
  };
  view.addEventListener('scroll',()=>{if(!marking)marking=requestAnimationFrame(()=>{marking=0;mark();clicked='';});});
  side.addEventListener('click',e=>{const a=e.target.closest('a');if(!a)return;e.preventDefault();clicked=a.getAttribute('href').slice(1);const y=view.scrollTop;document.getElementById(clicked).scrollIntoView();mark();if(view.scrollTop===y)clicked='';});
  addEventListener('resize',mark);mark();
  return mark;
}

// ───── 画像 ─────
// images は 名前 → {blob} または {type,base64}（まだ変換していないもの）。中身を変えるときは Map ごと作り直す（「元に戻す」が前の Map を持つ）
let images=new Map(fileImages);
let marks=bare(state?state.marks:null); // 画像への描き込み。名前 → {w,h,a:[枠・矢印・文字]}（w,h は描いたときの画像の大きさ）
const allowedOutside=new Set(); // 読み込んでよいと押された、外の画像
const setImage=(name,image)=>{images=new Map(images).set(name,image);};
function decode64(s){return Uint8Array.fromBase64?Uint8Array.fromBase64(s):Uint8Array.from(atob(s),c=>c.charCodeAt(0));}
function imageBlob(m){if(!m.blob){m.blob=new Blob([decode64(m.base64)],{type:m.type});m.base64='';}return m.blob;}
const imageUrl=m=>m.url||(m.url=URL.createObjectURL(imageBlob(m)));
const readAsDataUrl=f=>new Promise((ok,ng)=>{const x=new FileReader();x.onload=()=>ok(x.result);x.onerror=()=>ng(x.error);x.readAsDataURL(f);});
async function imageBase64(m){if(m.base64)return m.base64;const d=await readAsDataUrl(m.blob);return d.slice(d.indexOf(',')+1);}
const imageType=m=>(m.blob?m.blob.type:m.type)||'application/octet-stream';
// 名前だけなら images フォルダ、/ があればこのHTMLから見た場所
function imgPath(u){u=u.trim().replace(/\\/g,'/').replace(/^\.\//,'');if(/%[0-9a-f]{2}/i.test(u))try{u=decodeURIComponent(u)}catch(e){}return u.includes('/')?u:'images/'+u;}
const isOutside=u=>/^\s*https?:/i.test(u)||/^[\/\\]{2}/.test(imgPath(u)); // インターネットか、ほかのサーバー（\\サーバー名）
// 画面に出すときの場所。まだ変換していない画像は空にして、あとから入れる（showWaiting）
function screenSrc(ref){
  const m=images.get(ref);if(m)return m.base64?'':imageUrl(m);
  if(safe(ref)==='#')return '#';
  return esc(isOutside(ref)?(/^\s*https?:/i.test(ref)?ref.trim():imgPath(ref)):imgPath(ref).split('/').map(encodeURIComponent).join('/'));
}
// 画像を軽くする。長い辺を1920までにして、元より小さくなる形式で持つ（動く画像やSVGはそのまま）
async function light(f){
  let best=f;
  if(/^image\/(png|jpe?g|bmp)$/.test(f.type))try{
    const m=await createImageBitmap(f),k=Math.min(1,1920/Math.max(m.width,m.height)),c=document.createElement('canvas');
    c.width=Math.round(m.width*k);c.height=Math.round(m.height*k);const g=c.getContext('2d');g.imageSmoothingQuality='high';g.drawImage(m,0,0,c.width,c.height);m.close();
    for(const q of [1,.9]){const b=await new Promise(r=>c.toBlob(r,'image/webp',q));if(b&&b.type==='image/webp'&&b.size<best.size)best=b;}
  }catch(e){}
  return {blob:best===f?new Blob([await f.arrayBuffer()],{type:f.type}):best}; // 元のファイルが消えても使えるように、中身を持つ
}
async function sameImage(a,b){
  const x=imageBlob(a),y=imageBlob(b);if(x.size!==y.size)return false;
  const [p,q]=(await Promise.all([x.arrayBuffer(),y.arrayBuffer()])).map(v=>new Uint8Array(v));return p.every((v,i)=>v===q[i]);
}
// 描き込みを、画像の上に重ねる絵にする
function shape(m){
  const n=v=>+v||0,c=esc(m.c||''),s=n(m.s),x=n(m.x),y=n(m.y);
  if(m.t==='box')return '<rect x="'+x+'" y="'+y+'" width="'+n(m.w)+'" height="'+n(m.h)+'" rx="'+s+'" fill="none" stroke="'+c+'" stroke-width="'+s+'"/>';
  if(m.t==='arrow'){
    const x2=n(m.x2),y2=n(m.y2),dx=x2-x,dy=y2-y,len=Math.hypot(dx,dy)||1,ux=dx/len,uy=dy/len,head=Math.min(s*4.5,len*.7),bx=x2-ux*head,by=y2-uy*head,half=head*.5,f=v=>v.toFixed(1);
    return '<path d="M'+f(x)+' '+f(y)+'L'+f(bx+ux)+' '+f(by+uy)+'" stroke="'+c+'" stroke-width="'+s+'" stroke-linecap="round"/><path d="M'+f(x2)+' '+f(y2)+'L'+f(bx-uy*half)+' '+f(by+ux*half)+'L'+f(bx+uy*half)+' '+f(by-ux*half)+'Z" fill="'+c+'"/>';
  }
  if(m.t==='text')return '<text x="'+x+'" y="'+(y+s*.88)+'" font-size="'+s+'" font-weight="700" fill="'+c+'" stroke="'+(m.c==='#ffc400'?'#222':'#fff')+'" stroke-width="'+s*.2+'" stroke-linejoin="round" paint-order="stroke">'+esc(String(m.v))+'</text>';
  return '';
}
function markSvg(ref){const k=marks[ref];return k&&k.a.length?'<svg class="mark" viewBox="0 0 '+(+k.w||1)+' '+(+k.h||1)+'" preserveAspectRatio="none" aria-hidden="true">'+k.a.map(shape).join('')+'</svg>':'';}
// 読み上げ用の説明。描き込んだ文字も入れる
function imageLabel(ref,alt){const k=marks[ref],t=k?k.a.filter(m=>m.t==='text').map(m=>m.v):[];return (alt||'画像')+(t.length?'（画像に書いた文字: '+t.join('、')+'）':'')+'。押すと拡大';}

