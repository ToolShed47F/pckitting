// 3つのテンプレートで使う、文字の部品
const esc=s=>String(s).replace(/[&<>"]/g,c=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;'}[c]));
// 文中のURLの終わりを決める。対になっていない ) と文末の記号は含めない
function urlEnd(m){
  m=m.replace(/&(quot|lt|gt);.*$/,'');
  let open=0;for(let i=0;i<m.length;i++){if(m[i]==='(')open++;else if(m[i]===')'&&--open<0){m=m.slice(0,i);break;}}
  return m.replace(/[.,:!?]+$/,'');
}
// UTF-8 / UTF-16 / Shift_JIS のテキストを読む
async function readText(f){
  const d=new Uint8Array(await f.arrayBuffer()),as=(c,o)=>new TextDecoder(c,o).decode(d);
  if(d[0]===0xff&&d[1]===0xfe)return as('utf-16le');
  if(d[0]===0xfe&&d[1]===0xff)return as('utf-16be');
  try{return as('utf-8',{fatal:true});}catch(e){return as('shift_jis');}
}
