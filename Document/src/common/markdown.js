// ───── テキストを読み取る ─────
// field: 元のテキストの 行・位置・長さ と、表示する文字。右側で直したときに、同じ場所へ書き戻す
const field=(line,col,len,text,kind)=>({line,col,len,text,kind});
const HR=/^\s*(-{3,}|\*{3,}|_{3,})\s*$/;
const BLOCK_START=/^\s*(#{1,6}\s|(?:-{3,}|\*{3,}|_{3,})\s*$|[-*]\s|\d+[.)]\s|>|\||```|!\[)/;
const splitLines=t=>t.replace(/^\uFEFF/,'').replace(/\r\n?/g,'\n').split('\n');
// 先頭の --- で挟んだ情報欄。「項目: 内容」以外の行があれば、情報欄ではなく本文として扱う
const META=/^(\s*)([^:：]+)[:：]\s*(.*)$/;
function frontMatter(lines){
  const start=lines.findIndex(x=>x.trim());
  if(start<0||lines[start].trim()!=='---')return null;
  const end=lines.findIndex((x,k)=>k>start&&x.trim()==='---');
  return end>0&&lines.slice(start+1,end).every(x=>!x.trim()||META.test(x))?{start,end}:null;
}
// 1行がまるごと画像なら [全体, 説明, 名前]
const imageLine=l=>l.match(/^\s*!\[([^\]]*)\]\(((?:[^()]|\([^()]*\))+)\)\s*$/)||(l.split('![').length===2?l.match(/^\s*!\[([^\]]*)\]\((.+)\)\s*$/):null);
// 表の1行をセルに分ける。\| と、`コード` の中の | は区切りにしない
function tableCells(text,line){
  const cells=[],end=text.trimEnd().length;let i=text.match(/^\s*\|?/)[0].length,from=i;
  const add=to=>{const raw=text.slice(from,to),t=raw.trim();cells.push(field(line,from+(t?raw.length-raw.trimStart().length:Math.min(1,raw.length)),t.length,t.replace(/\\\|/g,'|'),'cell'));};
  for(;i<end;i++){
    if(text[i]==='\\'&&text[i+1]==='|')i++;
    else if(text[i]==='`'){const close=text.indexOf('`',i+1);if(close>0&&close<end)i=close;}
    else if(text[i]==='|'){add(i);from=i+1;}
  }
  if(from<end||!cells.length)add(end);
  return cells;
}
// 箇条書きの1行。depth は字下げの幅
function listItem(l){
  const m=l!==undefined&&l.match(/^(\s*)(?:([-*])|(\d+)[.)])\s+(.*)$/);if(!m)return null;
  const check=m[2]&&m[4].match(/^\[([ xX])\]\s*(.*)$/);
  return {depth:m[1].replace(/\t/g,'    ').length,type:check?'check':m[2]?'bullet':'number',start:m[3],checked:!!check&&check[1]!==' ',text:check?check[2]:m[4]};
}
function parseDoc(source){
  const lines=splitLines(source),blocks=[],meta=[];let title=null,toc=false,heads=false,i=0;
  const tail=(line,text,kind)=>field(line,lines[line].length-text.length,text.length,text,kind); // 行の終わりまでの文字
  const isOn=v=>!/^(なし|無し|off|no)?$/i.test(v.trim());
  // 手順の見出し。先頭の [x] は、冒頭のチェックリストのチェック
  const stepHead=(line,text)=>{const c=text.match(/^\[([ xX])\]\s+(.+)$/);return APP.steps?{type:'step',line,checked:!!c&&c[1]!==' ',field:tail(line,c?c[2]:text,'heading')}:{type:'step',line,field:tail(line,text,'heading')};};
  const front=frontMatter(lines);
  if(front){
    for(let k=front.start+1;k<front.end;k++){
      const m=lines[k].match(META);if(!m)continue;
      const name=m[2].trim();
      if(name==='目次')toc=isOn(m[3]);else if(APP.steps&&name==='手順チェック')heads=isOn(m[3]);else meta.push([field(k,m[1].length,name.length,name,'metaKey'),tail(k,m[3],'text')]);
    }
    i=front.end+1;
  }
  // 2文字以上の字下げで1段下げる
  const readList=()=>{
    const first=listItem(lines[i]),items=[];let it;
    while((it=listItem(lines[i]))&&it.type===first.type&&it.depth>=first.depth&&it.depth<first.depth+2){
      const item={line:i,checked:it.checked,field:tail(i,it.text,'text'),children:[]};i++;
      while((it=listItem(lines[i]))&&it.depth>=first.depth+2)item.children.push(readList());
      items.push(item);
    }
    return {type:'list',list:first.type,start:first.start,items};
  };
  while(i<lines.length){
    const l=lines[i];let m;
    if(!l.trim())i++;
    else if(m=APP.readBlock?.(lines,i)){if(m.block)blocks.push(m.block);i=m.next;} // テンプレートごとの部品
    else if(HR.test(l)){blocks.push({type:'hr'});i++;}
    else if(m=l.match(/^#{4,6}\s+(.+)/)){blocks.push({type:'h4',field:tail(i,m[1],'heading')});i++;}
    else if(/^\s*```/.test(l)){
      const rows=[];i++;
      while(i<lines.length&&!/^\s*```/.test(lines[i])){rows.push(field(i,0,lines[i].length,lines[i],'code'));i++;}
      i++;blocks.push({type:'code',rows});
    }
    else if(m=l.match(/^#\s+(.+)/)){const f=tail(i,m[1],'heading');if(title)blocks.push({type:'h2',field:f});else title=f;i++;}
    else if(m=l.match(/^##\s+(.+)/)){blocks.push({type:'h2',field:tail(i,m[1],'heading')});i++;}
    else if(m=l.match(/^###\s+(.+)/)){blocks.push(stepHead(i,m[1]));i++;}
    else if(/^\s*>/.test(l)){
      const rows=[];let tag='';
      for(;i<lines.length&&/^\s*>/.test(lines[i]);i++){
        let t=lines[i].replace(/^\s*>\s?/,'');
        const k=!rows.length&&t.match(/^(確認|注意|警告|重要|ポイント|補足|メモ)[:：]\s*(.*)$/);if(k){tag=k[1];t=k[2];}
        rows.push(tail(i,t,'text'));
      }
      blocks.push({type:'note',tag,rows});
    }
    else if(/^\s*\|/.test(l)){
      const rows=[];while(i<lines.length&&/^\s*\|/.test(lines[i])){rows.push(tableCells(lines[i],i));i++;}
      const head=rows[1]&&rows[1].every(c=>/^:?-+:?$/.test(c.text));
      blocks.push({type:'table',head:head?rows[0]:null,rows:rows.slice(head?2:0)});
    }
    else if(m=imageLine(l)){blocks.push({type:'image',alt:m[1],ref:m[2],caption:field(i,l.indexOf('[')+1,m[1].length,m[1],'caption')});i++;}
    else if(listItem(l))blocks.push(readList());
    else{const rows=[tail(i,l,'text')];i++;while(i<lines.length&&lines[i].trim()&&!BLOCK_START.test(lines[i])&&!APP.startsBlock?.(lines[i])){rows.push(tail(i,lines[i],'text'));i++;}blocks.push({type:'para',rows});}
  }
  return {title,meta,toc,heads,blocks};
}

// ───── HTMLにする ─────
// look: どう出すか。{edit:右側で直せるようにする, final:完成版, src:画像の場所を返す関数, refs:使った画像の名前}
const boldHtml=s=>s.replace(/\*\*(.+?)\*\*/g,'<strong>$1</strong>');
// 行の中の書き方。変換し終わった部分は \0番号\0 に置き換えて、二重に変換しない
function inlineHtml(text,look){
  const done=[],keep=html=>'\u0000'+(done.push(html)-1)+'\u0000';
  let s=esc(text.replace(/\u0000/g,'')).replace(/`([^`]+)`/g,(_,c)=>keep('<code>'+c+'</code>'+COPY))
    .replace(/!\[([^\]\u0000]*)\]\(((?:[^()\u0000]|\([^()\u0000]*\))+)\)/g,(all,alt,ref)=>keep('<span class="inpic" contenteditable="false" data-md="'+all+'">'+pictureHtml(unesc(ref),unesc(alt),look)+(alt?'<span class="cap">'+alt+'</span>':'')+'</span>'))
    .replace(/\[([^\]]+)\]\(((?:[^()\s\u0000]|\([^()\s\u0000]*\))+)\)/g,(_,t,u)=>keep('<a href="'+safe(u)+'" data-u="'+u+'">'+boldHtml(t)+'</a>'))
    .replace(/https?:\/\/[\w\-.~:\/?#\[\]@!$&'()+,;=%]+/g,m=>{const u=urlEnd(m);return keep('<a class="url" href="'+u+'">'+u+'</a>'+COPY)+m.slice(u.length);});
  s=boldHtml(s);
  while(s.includes('\u0000'))s=s.replace(/\u0000(\d+)\u0000/g,(_,i)=>done[i]);
  return s;
}
function pictureHtml(ref,alt,look){
  look.refs.add(ref);
  if(isOutside(ref)&&!images.has(ref)&&!allowedOutside.has(ref)){
    const u=esc(ref.trim());
    return look.final?'<a class="ext" href="'+esc(/^\s*https?:/i.test(ref)?ref.trim():imgPath(ref))+'">外の画像: '+u+'</a>':'<button type="button" class="ext" data-u="'+esc(ref)+'">外の画像を表示する<span>'+u+'</span></button>';
  }
  if(look.missing&&look.missing.has(ref))return '<span class="noimg">画像が見つかりません: '+esc(ref)+'</span>';
  const url=look.src(ref);
  return '<span class="pic"><img tabindex="0" role="button" data-u="'+esc(ref)+'"'+(url?' src="'+url+'"':'')+' alt="'+esc(alt)+'" aria-label="'+esc(imageLabel(ref,alt))+'">'+markSvg(ref)+(look.edit?'<button type="button" class="mk" data-u="'+esc(ref)+'">描き込む</button>':'')+'</span>';
}
// 右側で直せる場所の種類。raw:書き方を変換しない / required:空にできない / clean:書き戻す前の置き換え / show:出すときの飾り
const KINDS={
  text:{name:'文章'},
  heading:{name:'見出し',required:true},
  cell:{name:'表の文字',clean:s=>s.replace(/\|/g,'\\|')},
  code:{name:'コマンド',raw:true},
  metaKey:{name:'項目の名前',raw:true,required:true,clean:s=>s.replace(/[:：]/g,' ')},
  caption:{name:'画像の説明',raw:true,clean:s=>s.replace(/[\[\]]/g,'')},
};
function fieldHtml(f,look){
  const kind=KINDS[f.kind];let html=kind.raw?esc(f.text):inlineHtml(f.text,look);
  if(kind.show)html=kind.show(html);
  if(!look.edit)return html;
  return '<span class="ed" contenteditable="true" role="textbox" aria-label="'+kind.name+'" spellcheck="false" data-line="'+f.line+'" data-col="'+f.col+'" data-len="'+f.len+'" data-kind="'+f.kind+'">'+html.replace(/class="copy"/g,'class="copy" contenteditable="false"')+'</span>';
}
const tocText=(f,look)=>inlineHtml(f.text.replace(/!\[[^\]]*\]\([^)]*\)/g,''),look).replace(/<button.*?<\/button>/g,'').replace(/<[^>]+>/g,'');
function listHtml(b,look){
  const open=b.list==='check'?'<ul class="check">':b.list==='bullet'?'<ul>':'<ol start="'+b.start+'">';
  return open+b.items.map(it=>{
    const f=fieldHtml(it.field,look);
    return '<li>'+(b.list==='check'?'<label><input type="checkbox"'+(it.checked?' checked':'')+(look.edit?' data-check="'+it.line+'"':'')+'><span>'+f+'</span></label>':f)+it.children.map(c=>listHtml(c,look)).join('')+'</li>';
  }).join('')+(b.list==='number'?'</ol>':'</ul>');
}
function blockHtml(b,look){
  const one=f=>fieldHtml(f,look),lines=rows=>rows.map(one).join('<br>'),own=APP.blockHtml?.(b,look);
  if(own!==undefined)return own;
  switch(b.type){
    case 'hr':return '<hr>';
    case 'h4':return '<h4>'+one(b.field)+'</h4>';
    case 'code':return '<div class="code"><pre><code>'+b.rows.map(one).join('\n')+'</code></pre>'+COPY+'</div>';
    case 'note':return '<div class="note'+(/確認|注意|警告|重要/.test(b.tag)?' warn':'')+'">'+(b.tag?'<b class="tag">'+b.tag+'</b>':'')+lines(b.rows)+'</div>';
    case 'table':{
      const row=(cells,tag)=>'<tr>'+cells.map(c=>'<'+tag+'>'+one(c)+'</'+tag+'>').join('')+'</tr>';
      return '<div class="tbl"><table>'+(b.head?'<thead>'+row(b.head,'th')+'</thead>':'')+'<tbody>'+b.rows.map(r=>row(r,'td')).join('')+'</tbody></table></div>';
    }
    case 'image':return '<figure>'+pictureHtml(b.ref,b.alt,look)+(b.alt?'<figcaption>'+one(b.caption)+'</figcaption>':'')+'</figure>';
    case 'list':return listHtml(b,look);
    default:return '<p>'+lines(b.rows)+'</p>';
  }
}
const titleText=doc=>doc.title?doc.title.text.replace(/\*\*(.+?)\*\*/g,'$1').replace(/`([^`]+)`/g,'$1'):APP.name;
