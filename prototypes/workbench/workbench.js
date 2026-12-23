'use strict'
const $=s=>document.querySelector(s), $$=s=>[...document.querySelectorAll(s)]
const data=JSON.parse($('#data').textContent), live=$('meta[name="import-token"]')?.content
const desktop=window.webkit?.messageHandlers?.studio
const native=(action,options={})=>desktop.postMessage({action,...options})
const paths={
 close:'M6 6l12 12M18 6 6 18',
 settings:'M4 7h6m4 0h6M4 17h10m4 0h2M10 7a2 2 0 1 0 4 0 2 2 0 1 0-4 0M14 17a2 2 0 1 0 4 0 2 2 0 1 0-4 0',
 undo:'m9 4-6 6 6 6M4 10h11a6 6 0 0 1 0 12h-2',save:'M12 3v12m-5-5 5 5 5-5M4 15v5h16v-5',
 copy:'M9 9h12v12H9zM5 15H3V3h12v2',photo:'M3 4h18v16H3zM3 17l5-6 4 4 3-3 6 6M14 8h1',
 pipette:'m14 5 3-3a3.5 3.5 0 0 1 5 5l-3 3M11 5l8 8m-6-6L4 16l-2 6 6-2 9-9',
 star:'m12 2 3.1 6.5L22 9.6l-5 5 1.2 7L12 18.2l-6.2 3.4 1.2-7-5-5 6.9-1.1Z',
 more:'M4 12h.5m7.5 0h.5m7.5 0h.5',down:'m6 9 6 6 6-6',check:'m4 12 5 5L20 6',
 refresh:'M20 11a8 8 0 1 0-2 7M20 4v7h-7',compare:'M3 5h18v14H3zM12 2v20m4-13v6',
 expand:'M3 9V3h6M15 3h6v6M21 15v6h-6M9 21H3v-6',back:'M9 3v6H3m12-6v6h6M3 15h6v6m6 0v-6h6',
 upload:'M12 16V3M7 8l5-5 5 5M3 15v5h18v-5',
 palette:'M3 3h7v7H3zM14 3h7v7h-7zM3 14h7v7H3zM14 14h7v7h-7z'
}
const icon=k=>'<svg class="glyph" viewBox="0 0 24 24" aria-hidden="true"><path d="'+paths[k]+'"'+(k==='more'?' style="stroke-width:3"':'')+'/></svg>'
$$('[data-icon]').forEach(el=>el.insertAdjacentHTML('afterbegin',icon(el.dataset.icon)))
function element(tag,cls,text){
 const node=document.createElement(tag);if(cls)node.className=cls
 if(text!=null)node.textContent=text
 return node
}
// Tactile haptic helper: Vibration API on supporting hardware + desktop visual detent
const HAPTIC_PATTERNS={tick:4,tap:6,soft:8,success:[8,34,12],warn:[12,28,12]}
function haptic(kind='tap'){
 if(!navigator.vibrate)return
 try{navigator.vibrate(HAPTIC_PATTERNS[kind]||6)}catch{}
}
function pulse(el,cls){
 if(!el)return
 el.classList.remove(cls)
 void el.offsetWidth
 el.classList.add(cls)
 el.addEventListener('animationend',()=>el.classList.remove(cls),{once:true})
}
let lastContrastPass=null
let timer
function toast(s){
 clearTimeout(timer);$('#toast').textContent=s;$('#toast').hidden=false
 timer=setTimeout(()=>$('#toast').hidden=true,2000)
}
async function copy(value,ok){
 haptic('soft')
 if(desktop){
  try{toast(await native('copy',{text:value})?ok:'无法复制，请重试')}catch{toast('无法复制，请重试')}
  return
 }
 try{await navigator.clipboard.writeText(value);toast(ok)}
 catch{prompt('复制下列内容',value)}
}
const hex=a=>'#'+Array.from(a).slice(0,3).map(v=>Math.round(v).toString(16).padStart(2,'0')).join('').toUpperCase()
const rgb=c=>[1,3,5].map(i=>parseInt(c.slice(i,i+2),16))
function lum(c){
 return rgb(c).reduce((sum,v,i)=>{
  const f=v/255
  return sum+[.2126,.7152,.0722][i]*(f<=.04045?f/12.92:((f+.055)/1.055)**2.4)
 },0)
}
function ratio(a,b){
 const x=lum(a),y=lum(b)
 return (Math.max(x,y)+.05)/(Math.min(x,y)+.05)
}
// Only the labels change contrast. The sampled colour is never tinted.
function paintReadout(node,color){
 const fg=ratio(color,'#000000')>=ratio(color,'#FFFFFF')?'#000000':'#FFFFFF'
 node.style.setProperty('--paint',color)
 node.style.setProperty('--fg',fg)
}
function hsl(c){
 const [r,g,b]=rgb(c).map(v=>v/255),max=Math.max(r,g,b),min=Math.min(r,g,b),d=max-min,l=(max+min)/2
 const h=d===0?0:max===r?(g-b)/d:max===g?(b-r)/d+2:(r-g)/d+4
 return [l*100,(h*60+360)%360,d?d/(1-Math.abs(2*l-1))*100:0]
}
function fromHsl([l,h,s]){
 l/=100;s/=100
 return hex([0,8,4].map(n=>{const k=(n+h/30)%12;return 255*(l-s*Math.min(l,1-l)*Math.max(-1,Math.min(k-3,9-k,1)))}))
}
const cleanName=s=>s.replace(/\s+/g,' ').trim()
const state=new Map(),stage=$('#stage'),holder=$('#canvas'),ring=$('#ring')
let doc,drag=null,editing=null,comparing=false,hover=null
const selected=()=>doc.items[doc.selected]
const shown=()=>drag?.to||selected()
const affected=item=>doc.linked&&item.siblings===selected().siblings?item.siblings:[item]
function paint(item,color){
 for(const p of item.parts)p.node.setAttribute(p.prop,color)
}
function assign(item,c){
 item.color=c
 paint(item,c)
}
function snapshot(){return {colors:doc.items.map(i=>i.color),selection:doc.selected}}
function restore(snap){
 doc.items.forEach((item,i)=>{if(item.color!==snap.colors[i])assign(item,snap.colors[i])})
}
function commit(before,recent=true){
 if(!doc.items.some(i=>i.color!==before.colors[i.id]))return
 doc.past.push(before);if(doc.past.length>50)doc.past.shift()
 if(recent)remember(selected().color)
}
function choose(item){
 if(!item||comparing)return
 finishEdit()
 if(item.siblings!==selected().siblings)doc.linked=false
 doc.selected=item.id;$('#others').hidden=true;hover=null
 render()
}
function change(c){
 if(!doc||drag||comparing)return
 finishEdit()
 const before=snapshot()
 affected(selected()).forEach(i=>assign(i,c))
 commit(before);render()
}
function applySeed(colors){
 if(!doc||!colors.length)return
 cancelDrag();finishEdit()
 const before=snapshot()
 colors.forEach((color,i)=>{if(doc.picks[i])assign(doc.picks[i],color)})
 commit(before,false);render()
}
function undo(){
 cancelDrag();finishEdit()
 if(comparing||!doc.past.length)return
 const snap=doc.past.pop()
 restore(snap);doc.selected=snap.selection;doc.linked=false;hover=null;render()
}
$('#undo').onclick=undo
// Resolve each visible component separately, including same-colour siblings.
// A joined path and its adjoining line may represent one icon.
function partsOf(svg,scene){
 const layers=new Map(),items=[],byNode=new Map(),runs=[],usedKeys=new Set()
 for(const node of svg.querySelectorAll('[data-fill],[data-stroke]')){
  for(const prop of ['fill','stroke']){
   const id=node.getAttribute('data-'+prop)
   if(id===null)continue
   const text=!!node.closest('text'),label=scene.layers[Number(id)].name
   const key=id+'-'+prop+'-'+text
   if(!layers.has(key))layers.set(key,[])
   const list=layers.get(key)
   const color=node.getAttribute(prop).toUpperCase()
   const bounds=node.getBoundingClientRect()
   const touches=p=>{
    const b=p.node.getBoundingClientRect()
    return b.left<=bounds.right+1&&b.right>=bounds.left-1&&b.top<=bounds.bottom+1&&b.bottom>=bounds.top-1
   }
   let item=!text&&list.find(it=>it.color===color&&it.parts.some(touches))
   if(!item){
    let key=node.dataset.key||label.replace(/[^\p{L}\p{N}_-]/gu,'-').slice(0,36)||'color'
    if(/^\d/.test(key))key='color-'+key
    let n=2,suffix=key
    while(usedKeys.has(suffix))suffix=key+'-'+n++
    usedKeys.add(suffix)
    item={id:items.length,raw:Number(id),label,name:label,key:suffix,parts:[],siblings:list,color,initialColor:color,text,prop}
    items.push(item);list.push(item)
   }
   item.parts.push({node,prop})
   if(!byNode.has(node))byNode.set(node,{})
   byNode.get(node)[prop]=item
  }
 }
 for(const list of layers.values())for(const [i,it] of list.entries()){
  const n=it.parts[0].node
  it.copy=it.text?cleanName(n.textContent):''
  if(list.length>1)it.name=it.label+(scene.favorites&&it.label.startsWith('卡片')?' '+(i+1):' · '+(i+1))
 }
 const walker=document.createTreeWalker(svg,NodeFilter.SHOW_TEXT)
 while(walker.nextNode()){
  const leaf=walker.currentNode
  if(!leaf.data.trim()||!leaf.parentElement.closest('text'))continue
  const item=byNode.get(leaf.parentElement.closest('[data-fill]'))?.fill
  if(item?.text)runs.push({leaf,item})
 }
 return {items,byNode,runs}
}
// Verify the background behind actual letters. Never infer a contrast ratio
// from an image, a non-flat fill or a stack of translucent objects.
function pairText(d){
 const shapes=[...d.svg.querySelectorAll('rect,path,circle,ellipse,polygon,polyline,image')].filter(n=>!n.closest('defs')&&n.getAttribute('fill')!=='none')
 const opacity=n=>n.closest('[opacity]:not([opacity="1"]),[fill-opacity]:not([fill-opacity="1"]),[filter],[mask]')
 const boxes=shapes.map(n=>({n,r:n.getBoundingClientRect()}))
 const range=document.createRange()
 for(const {item,leaf} of d.runs){
  const text=leaf.parentElement
  if(opacity(text))continue
  range.selectNodeContents(leaf)
  const b=range.getBoundingClientRect()
  if(!b.width||!b.height)continue
  let behind=null
  for(const {n,r} of boxes){
   if(!(n.compareDocumentPosition(text)&Node.DOCUMENT_POSITION_FOLLOWING))continue
   if(r.left>=b.right||r.right<=b.left||r.bottom<=b.top||r.top>=b.bottom)continue
   behind=null
   if(n.localName!=='rect'||opacity(n)||n.closest('[transform]'))continue
   if(r.left>b.left+1||r.right<b.right-1||r.bottom<b.bottom-1||r.top>b.top+1)continue
   behind=d.byNode.get(n)?.fill
  }
  if(item.bg===undefined)item.bg=behind||null
  else if(behind!==item.bg)item.bg=null
 }
 for(const it of d.items)if(it.bg&&!it.bg.foreground)it.bg.foreground=it
}
function fit(){
 if(!doc)return
 const {width:w,height:h}=doc.scene
 const k=Math.min((holder.clientWidth-2)/w,(holder.clientHeight-2)/h)
 stage.style.width=w*k+'px';stage.style.height=h*k+'px'
 if(doc.items)highlight()
}
new ResizeObserver(fit).observe(holder)
const presetCount=data.scenes.length
let lastPreset=0
function sceneTitle(index){
 return index<presetCount?data.scenes[index].name:'自定义'
}
function sceneMenu(){
 const scenes=enabled().length?data.scenes:data.scenes.slice(0,presetCount)
 $('#scene').replaceChildren(...scenes.map((s,i)=>{
  const number=i>=presetCount&&scenes.length>presetCount+1?' · '+(i-presetCount+1):''
  return new Option(sceneTitle(i)+number,String(i))
 }))
 if(!doc)return
 const index=scenes.indexOf(doc.scene)
 if(index<0)openScene(lastPreset)
 else $('#scene').value=String(index)
}
function openScene(index){
 stopPreview()
 if(doc){endCompare();cancelDrag();finishEdit();doc.svg.remove()}
 $('#scene').value=String(index)
 if(index<presetCount)lastPreset=index
 const scene=data.scenes[index]
 $('#name').textContent=sceneTitle(index)
 hover=null;$('#hint').hidden=true;$('#others').hidden=true
 if(!state.has(scene)){
  const root=new DOMParser().parseFromString(scene.svg,'image/svg+xml').documentElement
  const svg=document.importNode(root,true)
  doc={scene,svg,past:[],linked:false}
  stage.prepend(svg);fit()
  Object.assign(doc,partsOf(svg,scene))
  const {items}=doc
  let favorites=scene.favorites?scene.favorites.map(k=>items.find(i=>i.key===k)):
   (scene.primary||[]).map(id=>items.find(i=>i.raw===id))
  doc.picks=[...new Set([...favorites,...items].filter(Boolean))].slice(0,5)
  doc.selected=doc.picks[0].id
  pairText(doc);state.set(scene,doc)
  bindArtwork(doc)
 }else{
  doc=state.get(scene);stage.prepend(doc.svg);fit()
 }
 render()
}
// Native picker keys and transient blur can reach WebKit before the menu closes.
// Keep pointer origin through that interaction, including cancel and reselect.
const scenePicker=$('#scene')
scenePicker.onpointerdown=e=>{
 if(doc.svg&&e.button===0)scenePicker.setAttribute('data-pointer','')
}
document.addEventListener('keydown',e=>{
 if(e.key==='Tab')scenePicker.removeAttribute('data-pointer')
},true)
scenePicker.onchange=()=>{
 openScene(Number(scenePicker.value))
 if(scenePicker.hasAttribute('data-pointer'))scenePicker.blur()
}
function hit(x,y){
 const start=document.elementFromPoint(x,y)
 if(!start||!doc.svg.contains(start)||start.closest('image'))return null
 const txt=start.closest('text'),node=start.closest('[data-fill],[data-stroke]')
 if(!txt&&node?.localName==='rect'&&node.getBoundingClientRect().height>18){
  let best=null,dist=Infinity
  const range=document.createRange()
  for(const {leaf,item} of doc.runs){
   range.selectNodeContents(leaf)
   for(const b of range.getClientRects()){
    const dx=Math.max(b.left-x,x-b.right,0),dy=Math.max(b.top-y,y-b.bottom,0)
    const pad=Math.max(0,Math.min(4,(16-b.height)/2))
    if(!b.width||dx>Math.min(2,pad)||dy>pad||dx*dx+dy*dy>=dist)continue
    const stack=document.elementsFromPoint(Math.max(b.left+.5,Math.min(b.right-.5,x)),b.top+b.height/2)
    if(!stack.includes(node)||stack[0]?.closest('text')!==leaf.parentElement.closest('text'))continue
    dist=dx*dx+dy*dy;best=item
   }
  }
  if(best)return best
 }
 const entry=doc.byNode.get(node)
 if(!entry)return null
 if(entry.stroke&&entry.fill&&node.isPointInStroke){
  const pt=new DOMPoint(x,y).matrixTransform(node.getScreenCTM().inverse())
  if(node.isPointInStroke(pt))return entry.stroke
 }
 return entry.fill||entry.stroke
}
function bindArtwork(d){
 d.svg.onpointermove=e=>{
  if(drag||comparing||e.pointerType==='touch')return
  const it=hit(e.clientX,e.clientY)
  if(it!==hover){hover=it;highlight()}
  if(it){
   const text=it.copy?'「'+it.copy.slice(0,20)+'」字色':it.name
   floating($('#hint'),text,e.clientX,e.clientY)
  }else $('#hint').hidden=true
 }
 d.svg.onpointerleave=()=>{hover=null;$('#hint').hidden=true;if(!drag)highlight()}
 d.svg.onclick=e=>{
  if(comparing||drag)return
  const it=hit(e.clientX,e.clientY)
  if(it){choose(it);if(isLarge())toggleZoom()}
  else if(e.target.localName==='image')toast('这部分保留了原图像素')
 }
}
function floating(node,text,x,y){
 if(text!==null)node.textContent=text
 node.hidden=false
 node.style.left=Math.max(5,Math.min(innerWidth-node.offsetWidth-8,x+14))+'px'
 node.style.top=(y<65?y+22:y-node.offsetHeight-12)+'px'
}
function highlight(){
 ring.replaceChildren()
 if(comparing||!doc.items)return
 const bounds=stage.getBoundingClientRect()
 const here=drag?.to||hover||selected()
 if(!here)return
 const scope=affected(here)
 for(const item of scope){
  const rects=[]
  if(item.text){
   const range=document.createRange()
   for(const run of doc.runs)if(run.item===item){
    range.selectNodeContents(run.leaf);rects.push(...range.getClientRects())
   }
  }
  if(!rects.length)for(const p of item.parts)rects.push(p.node.getBoundingClientRect())
  for(const b of rects){
   if(!b.width&&!b.height)continue
   const frame=element('div','ring'+(here===selected()&&!hover&&!drag?' active':''))
   const r=Number(item.parts[0].node.getAttribute('rx'))||0
   Object.assign(frame.style,{left:b.left-bounds.left-1+'px',top:b.top-bounds.top-1+'px',height:b.height+2+'px',width:b.width+2+'px',borderRadius:Math.max(3,r*bounds.width/doc.scene.width)+'px'})
   ring.append(frame)
  }
 }
}
function isLarge(){return document.body.classList.contains('large')}
function toggleZoom(){
 endCompare();cancelDrag();hover=null;$('#hint').hidden=true;$('#others').hidden=true
 const on=document.body.classList.toggle('large')
 $('#zoom').innerHTML=icon(on?'back':'expand');$('#zoom').setAttribute('aria-pressed',String(on))
 $('#zoom').title=on?'退出放大':'放大点选';$('#zoom').setAttribute('aria-label',$('#zoom').title);$('#selZoom').hidden=!on
 $('#import').hidden=on;fit()
}
$('#zoom').onclick=toggleZoom
// Keep preset artwork in place so clip paths, filters and embedded photos stay intact.
function paintComparison(original){
 for(const item of doc.items){
  if(item.initialColor!==item.color)paint(item,original?item.initialColor:item.color)
 }
}
function startCompare(){
 stopPreview()
 if(drag||comparing)return
 comparing=true;highlight();$('#hint').hidden=true
 if(doc.scene.source){
  const original=new Image()
  original.src=doc.scene.source
  original.id='original';original.setAttribute('aria-hidden','true')
  stage.append(original);doc.svg.style.visibility='hidden'
 }else paintComparison(true)
 $('#compare').setAttribute('aria-pressed','true')
}
function endCompare(){
 if(!comparing)return
 if(doc.scene.source){
  $('#original')?.remove();doc.svg.style.visibility=''
 }else paintComparison(false)
 comparing=false
 $('#compare').setAttribute('aria-pressed','false');highlight()
}
$('#compare').onpointerdown=e=>{if(e.button===0){e.target.closest('button').setPointerCapture(e.pointerId);startCompare()}}
$('#compare').onlostpointercapture=endCompare
$('#compare').onkeydown=e=>{if(e.code==='Space'||e.code==='Enter'){e.preventDefault();startCompare()}}
$('#compare').onkeyup=endCompare;$('#compare').onblur=endCompare
function dot(c){const el=element('i','dot');el.style.setProperty('--paint',c);return el}
function describe(it){return it.name+(it.text?' · '+it.copy.slice(0,20):'')}
function selectButton(it,cls){
 const b=element('button',cls);b.title=describe(it);b.dataset.target=it.id
 b.onclick=()=>choose(it)
 b.onpointerenter=()=>{if(!drag){hover=it;highlight()}}
 b.onpointerleave=()=>{hover=null;if(!drag)highlight()}
 return b
}
function tray(){
 const here=shown(),visible=doc.picks.slice()
 if(!visible.includes(here))visible[visible.length-1]=here
 $('#strip').replaceChildren(...visible.map(it=>{
  const token=element('div','token'),b=selectButton(it,'tone')
  b.setAttribute('aria-pressed',String(here===it))
  paintReadout(b,it.color)
  if(here===it)b.innerHTML=icon('check')
  b.append(element('span','',it.name))
  const copyBtn=element('button','value',it.color)
  copyBtn.title='复制 '+it.name+' 的 HEX'
  copyBtn.setAttribute('aria-label',copyBtn.title+' '+it.color)
  copyBtn.onclick=()=>copy(it.color,'已复制 '+it.name+' '+it.color)
  token.append(b,copyBtn);return token
 }))
 const extra=doc.items.filter(i=>!visible.includes(i))
 $('#more').hidden=!extra.length
 $('#more span').textContent=$('#others').hidden?'另 '+extra.length+' 项':'收起'
 $('#more').setAttribute('aria-expanded',String(!$('#others').hidden))
 if(!$('#others').hidden)$('#others').replaceChildren(...extra.map(it=>{
  const b=selectButton(it,'');b.append(dot(it.color),element('span','trim',describe(it)));return b
 }))
}
function fold(){
 if(!$('#others').hidden){$('#others').hidden=true;tray()}
 hover=null;highlight()
}
$('#more').onclick=()=>{$('#others').hidden=!$('#others').hidden;tray();hover=null;highlight()}
document.addEventListener('pointerdown',e=>{if(!e.target.closest('#tray')&&!$('#others').hidden)fold()})
function pair(item){
 const fg=item.text?item:item.foreground
 if(!fg?.bg)return null
 return {fg,bg:fg.bg,value:ratio(fg.color,fg.bg.color)}
}
function shareSelection(){
 if(!desktop||drag||editing)return
 const item=selected(),result=pair(item)
 native('selection',{color:item.color,pair:result?[result.fg.color,result.bg.color]:[]})
}
function repairArtwork(oldText,oldPaper,text,paper){
 const result=pair(selected())
 if(!result||result.fg.color!==oldText||result.bg.color!==oldPaper)return
 const before=snapshot()
 doc.linked=false
 assign(result.fg,text);assign(result.bg,paper)
 commit(before,false);render()
}
// Search the same lightness paths as StudioContrastRepair. All comparisons use
// the final eight-bit colours, including when both sides are allowed to move.
function suggestPair(text, paper, goal, scope){
 function lab(color){
  const [r,g,b]=rgb(color).map(v=>v<=10?v/3294.6:((v/255+.055)/1.055)**2.4)
  const l=Math.cbrt(.4122214708*r+.5363325363*g+.0514459929*b)
  const m=Math.cbrt(.2119034982*r+.6806995451*g+.1073969566*b)
  const s=Math.cbrt(.0883024619*r+.2817188376*g+.6299787005*b)
  return [.2104542553*l+.793617785*m-.0040720468*s,
          1.9779984951*l-2.428592205*m+.4505937099*s,
          .0259040371*l+.7827717662*m-.808675766*s]
 }
 function sample(L,a,b){
  function linear(k){
   const l=(L+k*(.3963377774*a+.2158037573*b))**3
   const m=(L-k*(.1055613458*a+.0638541728*b))**3
   const s=(L-k*(.0894841775*a+1.291485548*b))**3
   return [4.0767416621*l-3.3077115913*m+.2309699292*s,
          -1.2684380046*l+2.6097574011*m-.3413193965*s,
          -.0041960863*l-.7034186147*m+1.707614701*s]
  }
  const valid=values=>values.every(n=>n>=-1e-7&&n<=1.0000001)
  let values=linear(1)
  if(!valid(values)){
   let lo=0,hi=1
   for(let i=0;i<12;i++){
    const mid=(lo+hi)/2
    if(valid(linear(mid)))lo=mid;else hi=mid
   }
   values=linear(lo)
  }
  return hex(values.map(x=>255*(x<=.0031308?12.92*x:1.055*x**(1/2.4)-.055)))
 }
 function path(c,locked){
  const orig=lab(c),colors=new Set([c])
  if(!locked)for(let i=0;i<=512;i++)colors.add(sample(i/512,orig[1],orig[2]))
  return Array.from(colors,color=>({color,y:lum(color)+.05,
    cost:lab(color).reduce((sum,x,i)=>sum+(x-orig[i])**2,0)})).sort((a,b)=>a.y-b.y)
 }
 const fg=path(text,scope==='bg'),bg=path(paper,scope==='fg')
 let best=null
 function scan(dark,light,reverse){
  let next=0,cheapest=null
  for(const item of light){
   while(next<dark.length && item.y/dark[next].y>=goal){
    const d=dark[next++]
    if(!cheapest||d.cost<cheapest.cost)cheapest=d
   }
   if(!cheapest)continue
   const cost=cheapest.cost+item.cost
   if(!best||cost<best.cost)best={cost,fg:reverse?item.color:cheapest.color,bg:reverse?cheapest.color:item.color}
  }
 }
 scan(fg,bg,false);scan(bg,fg,true)
 return best
}

const ratioLabel=n=>(Math.floor(n*100)/100).toFixed(2)+'∶1'
const previewButton=$('#preview')
let proposal=null,previewing=null,previousGuide
const previewLabel=matchMedia('(hover:hover)').matches?'悬停预览':'按住预览'
previewButton.textContent=previewLabel
function stopPreview(){
 if(!previewing)return
 for(const {item} of previewing.changes)paint(item,item.color)
 previewing=null
 stage.classList.remove('previewing')
 previewButton.textContent=previewLabel
 previewButton.setAttribute('aria-pressed','false')
 guide.textContent=previousGuide
}
function startPreview(){
 if(!proposal||drag||comparing||previewing)return
 previewing=proposal
 previousGuide=guide.textContent
 for(const {item,color} of proposal.changes)paint(item,color)
 previewButton.textContent='预览中'
 previewButton.setAttribute('aria-pressed','true')
 stage.classList.add('previewing')
 guide.textContent='预览　'+proposal.changes.map(({item,color})=>item.name+'  '+item.color+' → '+color).join('　')
}
previewButton.onpointerenter=e=>{if(e.pointerType==='mouse'&&!e.buttons)startPreview()}
previewButton.onpointerdown=e=>{if(!e.button)startPreview()}
previewButton.onpointerup=e=>{if(e.pointerType!=='mouse')stopPreview()}
previewButton.onpointerleave=previewButton.onpointercancel=previewButton.onblur=stopPreview
previewButton.onkeydown=e=>{
 if(e.code==='Space'||e.code==='Enter'){e.preventDefault();if(!e.repeat)startPreview()}
}
previewButton.onkeyup=e=>{if(e.code==='Space'||e.code==='Enter')stopPreview()}
window.addEventListener('blur',stopPreview)
document.addEventListener('pointerdown',e=>{if(e.target!==previewButton)stopPreview()},true)
document.addEventListener('keydown',e=>{if(e.target!==previewButton||!['Space','Enter'].includes(e.code))stopPreview()},true)

// Keep the source labels independent of the localized option text displayed in Studio.
const goalLabels=Array.from($('#goal').options,o=>o.text)
const scopeLabels=Array.from($('#scope').options,o=>o.text)
function showContrast(it){
 stopPreview()
 proposal=null
 const wrap=$('#pair'),result=pair(it)
 wrap.replaceChildren()
 $('#pass').hidden=$('#checkResult').hidden=$('#goalPicker').hidden=!result
 $('#repair').hidden=true
 $('#checkResult').classList.remove('paired')
 $('#delta').replaceChildren()
 $('#unavailable').hidden=$('#proposal').hidden=$('#fix').hidden=true
 if(!drag)guide.textContent=instruction
 if(!result){
  wrap.append(element('small','',it.text?'无法确定这段文字的底色。':'选择文字，查看它和底色的对比度。'))
  return
 }
 const {fg,bg,value}=result,goal=Number($('#goal').value),scope=$('#scope').value
 for(const item of [fg,bg]){
  const b=selectButton(item,'')
  b.append(dot(item.color),element('span','trim',item.name))
  if(item===bg)wrap.append(element('small','','/'))
  wrap.append(b)
 }
 const [standard,minimum]=goalLabels[$('#goal').selectedIndex].split(' · ')
 $('#goalPicker span').replaceChildren(element('span','standard',standard+' · '),element('span','short',standard.replace('正文 ','')+' '),minimum)
 $('#scope').previousElementSibling.textContent=scopeLabels[$('#scope').selectedIndex]
 const pass=value>=goal
 const passKey=fg.key+':'+bg.key+':'+goal
 if(lastContrastPass&&lastContrastPass.key===passKey&&lastContrastPass.pass!==pass){
  haptic('tick')
  pulse($('#pass'),'haptic-pulse')
 }
 lastContrastPass={key:passKey,pass}
 $('#ratio').textContent=ratioLabel(value)
 $('#badge').style.background=bg.color;$('#badge').style.color=fg.color
 $('#pass').className=pass?'':'warn'
 $('.compactStatus').textContent=$('#pass').textContent=pass?'已达标':'未达标'
 if(pass||drag)return
 $('#repair').hidden=false
 const next=suggestPair(fg.color,bg.color,goal,scope)
 if(!next){
  const fixed=scope==='fg'?'底色':'字色'
  $('#unavailable').textContent='固定'+fixed+'无法达到 '+goal+'∶1。可改选「字色和底色」。'
  $('#unavailable').hidden=false
  return
 }
 const changes=[{item:fg,color:next.fg},{item:bg,color:next.bg}].filter(c=>c.item.color!==c.color)
 proposal={changes}
 $('#checkResult').classList.add('paired')
 const sample=$('#afterSample')
 sample.style.color=next.fg;sample.style.background=next.bg
 $('#afterRatio').textContent=ratioLabel(ratio(next.fg,next.bg))
 const swatches=$('#delta')
 for(const {item,color} of changes){
  const change=element('span','transition')
  change.title=item.name+'  '+item.color+' → '+color
  change.setAttribute('aria-label',change.title)
  change.append(dot(item.color),'→',dot(color))
  swatches.append(change)
 }
 if(changes.length===1)swatches.append(element('span','newHex',changes[0].color))
 const risk=next.bg===bg.color?[]:doc.items.filter(i=>i!==fg&&i.bg===bg&&ratio(i.color,bg.color)>=goal&&ratio(i.color,next.bg)<goal)
 const impact=$('#impact')
 impact.hidden=!risk.length
 if(risk.length){
  impact.title=risk.map(i=>i.name).join('、')
  impact.textContent=risk.length===1&&risk[0].name.length<=8?'「'+risk[0].name+'」将不达标':'另有 '+risk.length+' 处文字将不达标'
 }
 $('#proposal').hidden=$('#fix').hidden=false
 $('#fix').title=changes.map(({item,color})=>item.name+' → '+color).join('、')
}
$('#goal').onchange=$('#scope').onchange=()=>showContrast(selected())
$('#fix').onclick=()=>{
 if(!proposal||drag||comparing)return
 stopPreview();finishEdit()
 const {changes}=proposal,before=snapshot()
 doc.linked=false
 for(const {item,color} of changes)assign(item,color)
 commit(before,false)
 for(const {color} of changes)remember(color)
 haptic('success')
 render()
 pulse($('#checkResult'),'haptic-settle')
 pulse($('#pass'),'haptic-pulse')
}

const axes=['明度','色相','饱和度'].map((name,i)=>{
 const el=element('div','axis'),head=element('div','row'),label=element('label','',name)
 const val=element('output'),bar=element('input')
 bar.type='range';bar.min=0;bar.max=i===1?360:100;bar.step=.1;bar.id='axis'+i
 label.htmlFor=bar.id;head.append(label,val);el.append(head,bar);$('#sliders').append(el)
 bar.oninput=()=>{
  if(!editing)editing=snapshot()
  const hsv=axes.map(a=>Number(a.bar.value)),c=fromHsl(hsv)
  for(const it of affected(selected()))assign(it,c)
  render(hsv)
 }
 bar.onchange=finishEdit;bar.onblur=finishEdit
 return {bar,val}
})
function finishEdit(){
 if(!editing)return
 commit(editing);editing=null;shareSelection();$('#undo').disabled=!doc.past.length
}
function render(hsv){
 const it=shown(),color=it.color
 $('#target').textContent=it.name;$('#target').title=describe(it)
 $('#selZoom').textContent='点选对象后返回工作台'
 paintReadout($('#paint'),color)
 syncSample(color)
 $('#hex').value=color
 $('#groupLabel').hidden=it.siblings.length===1
 $('#group').checked=affected(it).length>1
 $('#groupText').textContent='同时修改 '+it.siblings.length+' 处'+it.label
 showFavorite(color)
 const values=hsv||hsl(color)
 axes.forEach(({bar,val},i)=>{
  if(!hsv)bar.value=values[i]
  val.textContent=Math.round(values[i])+(i===1?'°':'%')
  const stops=Array.from({length:i===1?13:9},(_,j)=>{
   const v=values.slice();v[i]=j*(i===1?30:12.5)
   if(i===1){v[0]=60;v[2]=56}
   return fromHsl(v)
  })
  bar.style.setProperty('--thumb',fromHsl(i===1?[60,values[1],56]:values))
  bar.style.setProperty('--rail','linear-gradient(to right,'+stops.join(',')+')')
 })
 $('#undo').disabled=!doc.past.length;tray();showContrast(it);highlight();shareSelection()
}
$('#group').onchange=e=>{doc.linked=e.target.checked;highlight()}
$('#hex').onfocus=e=>e.target.select()
$('#hex').onkeydown=e=>{
 if(e.key==='Enter')e.target.blur()
 if(e.key==='Escape'){e.target.value=selected().color;e.target.blur()}
}
$('#hex').onchange=e=>{
 let raw=e.target.value.trim().replace(/^#/,'')
 if(raw.length===3)raw=raw.split('').map(v=>v+v).join('')
 if(!/^[a-f0-9]{6}$/i.test(raw)){e.target.value=selected().color;haptic('warn');pulse($('#hex'),'haptic-warn');toast('请输入三位或六位 HEX 色值');return}
 change('#'+raw.toUpperCase())
}
function cssText(){
 const lines=doc.items.map(it=>{
  const title=describe(it).replaceAll('*/','* /').replace(/[\r\n]/g,' ')
  return '  --'+it.key+': '+it.color+'; /* '+title+' */'
 })
 return ':root {\n'+lines.join('\n')+'\n}'
}
$('#copy').onclick=()=>copy(selected().color,'已复制 '+selected().color)
$('#css').onclick=()=>copy(cssText(),'已复制当前作品的 '+doc.items.length+' 个 CSS 变量')
$('#png').onclick=async()=>{
 stopPreview()
 const {svg,scene}=doc,cloned=svg.cloneNode(true)
 cloned.setAttribute('width',scene.width);cloned.setAttribute('height',scene.height)
 cloned.style.visibility=''
 const blob=new Blob([new XMLSerializer().serializeToString(cloned)],{type:'image/svg+xml'})
 const url=URL.createObjectURL(blob),img=new Image()
 try{
  img.src=url;await img.decode()
  const canvas=document.createElement('canvas');canvas.width=scene.width;canvas.height=scene.height
  canvas.getContext('2d').drawImage(img,0,0)
  const png=canvas.toDataURL('image/png')
  if(desktop){
   if(!await native('save',{name:scene.name,png:png.split(',')[1]}))return
  }else{
   const a=element('a');a.href=png;a.download=scene.name+'-试色.png';a.click()
  }
  toast('已生成 '+scene.width+' × '+scene.height+' PNG')
 }catch{toast('无法生成预览图')}
 finally{URL.revokeObjectURL(url)}
}
let recent=['#286E5B','#FFFFFF','#9C5F43','#D2B169','#768EAB','#303F3A'],stars=['#385643','#D47750','#FFF8E8']
const boards=[['林间',['#22443D','#4F7664','#96AC8E','#D7D5B3','#F7F2E4']],['陶土',['#462F26','#9E4E32','#CD8664','#E4C590','#FFFBF0']]]
let morePast=false
function syncShelf(history,favorites,palettes){
 if(!desktop)return
 if(JSON.stringify(history)!==JSON.stringify(recent)){
  recent=history;showRecent()
 }
 if(JSON.stringify(favorites)!==JSON.stringify(stars)||JSON.stringify(palettes)!==JSON.stringify(boards)){
  stars=favorites;boards.splice(0,boards.length,...palettes)
  showShelf()
  if(doc)showFavorite(shown().color)
 }
}
if(desktop){recent=[];stars=[];boards.length=0}
function showFavorite(color){
 $('#heart').setAttribute('aria-pressed',String(stars.includes(color)))
 $('#heart').title=stars.includes(color)?'取消收藏':'收藏当前颜色'
 $('#heart').setAttribute('aria-label',$('#heart').title)
}
function pigment(c){
 const b=element('button')
 b.dataset.color=c;b.style.setProperty('--paint',c);b.setAttribute('aria-label',c)
 b.title=c+' · 点选或拖入画面';return b
}
function showRecent(){
 $('#recent').replaceChildren(...recent.slice(0,morePast?48:6).map(pigment))
 $('#recent').closest('section').hidden=!recent.length
 $('#morePast').hidden=recent.length<=6
 $('#morePast').setAttribute('aria-expanded',String(morePast))
 $('#morePast').setAttribute('aria-label',morePast?'收起最近取色':'展开最近取色，最多 48 个')
 $('#morePast').innerHTML=(morePast?'收起':recent.length+' / 48')+icon('down')
}
function remember(c){
 if(desktop)native('remember',{color:c}).catch(()=>toast('未能记录颜色'))
 recent=[c,...recent.filter(v=>v!==c)].slice(0,48);showRecent()
}
$('#morePast').onclick=()=>{morePast=!morePast;showRecent()}
function showShelf(){
 $('#stars').replaceChildren(...stars.map(pigment))
 if(!stars.length)$('#stars').append(element('span','empty','点右侧星标收藏颜色'))
 $('#paletteList').replaceChildren(...boards.map(([name,colors])=>{
  const row=element('div'),dots=element('div','dots')
  dots.append(...colors.map(pigment));row.append(element('h3','',name),dots);return row
 }))
}
$('#heart').onclick=()=>{
 const c=selected().color
 haptic('soft')
 pulse($('#heart'),'haptic-pop')
 if(desktop){native('favorite',{color:c}).catch(()=>toast('未能更新收藏'));return}
 stars=stars.includes(c)?stars.filter(i=>i!==c):[c,...stars]
 showShelf();render()
}
$('#saveBoard').onclick=()=>{
 const name=doc.scene.name,colors=$$('#strip .value').map(b=>b.textContent)
 if(desktop){
  native('board',{name,colors}).then(()=>toast('已保存到我的色板'),()=>toast('未能保存色板'));return
 }
 boards.unshift([name,colors])
 showShelf();toast('已保存本页五色，刷新后清空')
}
const canvas=$('#photo'),ctx=canvas.getContext('2d',{willReadFrequently:true})
const at=(x,y)=>ctx.getImageData(Math.min(canvas.width-1,Math.max(0,Math.floor(x*canvas.width))),Math.min(canvas.height-1,Math.max(0,Math.floor(y*canvas.height))),1,1).data
let samples=[],variant=0
function extract(){
 const points=[]
 for(let i=0;i<46;i++)for(let j=0;j<38;j++){
  const x=.06+.88*(i+.1+(variant%7)*.12)/46,y=.06+.88*(j+.8-(variant%7)*.12)/38
  const v=at(x,y)
  if(v[3]===0)continue
  points.push({x,y,c:hex(v),l:lum(hex(v))})
 }
 if(!points.length)return []
 points.sort((a,b)=>a.l-b.l)
 const chosen=[]
 for(const q of [.095,.29,.50,.73,.94]){
  const slice=points.slice(Math.floor(Math.max(0,q-.05)*points.length),Math.ceil(Math.min(1,q+.05)*points.length))
  const best=slice.reduce((a,b)=>{
   const dist=p=>Math.min(1,...chosen.map(t=>Math.hypot(t.x-p.x,t.y-p.y)))
   return dist(b)>dist(a)?b:a
  })
  chosen.push(best)
 }
 return chosen
}
function syncSample(color){
 const buttons=$$('#samples button')
 const matches=buttons.filter(b=>b.dataset.color===color)
 const active=matches.find(b=>b.matches(':hover,:focus-visible'))||matches.find(b=>b.ariaPressed==='true')||matches[0]
 for(const b of buttons)b.ariaPressed=String(b===active)
}
function showSamples(points){
 samples=points.map(pt=>pt.c)
 $$('#ref i').forEach(n=>n.remove())
 $('#samples').replaceChildren(...points.map(pt=>{
  const b=pigment(pt.c),target=element('i')
  Object.assign(target.style,{left:pt.x*100+'%',top:pt.y*100+'%',background:pt.c})
  $('#ref').append(target)
  b.onpointerenter=()=>target.classList.add('hot')
  b.onpointerleave=()=>target.classList.remove('hot')
  return b
 }))
 if(doc)syncSample(shown().color)
}
function sizeRef(){
 if(!canvas.width)return
 const maxHeight=innerWidth<=680?160:Math.min(innerHeight*.238,250)
 $('#ref').style.width=maxHeight*canvas.width/canvas.height+'px'
}
async function loadRef(src,initial=false){
 const img=new Image()
 try{
  img.src=src;await img.decode()
  const k=Math.min(1,1500/Math.max(img.naturalWidth,img.naturalHeight))
  const raster=element('canvas');raster.width=Math.max(1,Math.round(k*img.naturalWidth));raster.height=Math.max(1,Math.round(k*img.naturalHeight))
  const context=raster.getContext('2d');context.drawImage(img,0,0,raster.width,raster.height)
  if(!context.getImageData(0,0,raster.width,raster.height).data.some((v,i)=>i%4===3&&v))throw Error()
  canvas.width=raster.width;canvas.height=raster.height;ctx.drawImage(raster,0,0);sizeRef();variant=0
  let points=initial?[[.947,.18],[.720,.565],[.22,.729],[.516,.10],[.154,.272]].map(([x,y])=>({x,y,c:hex(at(x,y))})):extract()
  if(!points.length){
   const bytes=ctx.getImageData(0,0,raster.width,raster.height).data
   const i=(bytes.findIndex((v,i)=>i%4===3&&v!==0)-3)/4
   points=Array(5).fill({x:(i%canvas.width+.5)/canvas.width,y:(Math.floor(i/canvas.width)+.5)/canvas.height,c:hex(bytes.slice(i*4,i*4+3))})
  }
  showSamples(points)
  if(!initial)toast('已更换参考图，作品配色已保留')
 }catch{toast('请换一张有可见颜色的图片')}
 finally{if(src.startsWith('blob:'))URL.revokeObjectURL(src)}
}
window.addEventListener('resize',sizeRef)
$('#changeSource').onclick=()=>$('#refFile').click()
$('#refFile').onchange=e=>{
 const f=e.target.files[0];if(f)loadRef(URL.createObjectURL(f));e.target.value=''
}
$('#sourceMenu').ontoggle=e=>{
 if(e.newState!=='open')return
 const b=$('#extraSource').getBoundingClientRect()
 Object.assign(e.target.style,{left:Math.max(8,b.right-e.target.offsetWidth)+'px',top:b.bottom+4+'px'})
}
$('#refresh').onclick=()=>{
 $('#sourceMenu').hidePopover();variant++
 const next=extract();if(next.length)showSamples(next)
 toast('已重新取色，作品配色已保留')
}
$('#every').onclick=()=>{
 $('#sourceMenu').hidePopover()
 if(!samples.length)return
 const before=snapshot(),colors=samples.slice().sort((a,b)=>lum(a)-lum(b))
 const sorted=[...new Set(doc.items.map(i=>i.color))].sort((a,b)=>lum(a)-lum(b))
 const index=c=>Math.round(sorted.indexOf(c)*4/Math.max(1,sorted.length-1))
 for(const it of doc.items)assign(it,colors[index(it.color)])
 commit(before,false);render();toast('已按明暗替换整幅用色，可撤销')
}
$('#pipette').disabled=!desktop&&!window.EyeDropper
if($('#pipette').disabled)$('#pipette').title='此浏览器不支持屏幕取色，请使用 Chrome'
$('#pipette').onclick=async()=>{
 try{
  const color=desktop?await native('sample'):(await new EyeDropper().open()).sRGBHex.toUpperCase()
  if(!color)return
  change(color);await copy(color,'已应用并复制 '+color)
 }catch(e){if(e.name!=='AbortError')toast('屏幕取色不可用')}
}

const guide=$('#guide'),instruction=guide.textContent
function cancelDrag(){
 if(!drag)return
 const d=drag
 drag=null;restore(d.before)
 if(d.el.hasPointerCapture(d.pointer))d.el.releasePointerCapture(d.pointer)
 document.body.classList.remove('dragging')
 $('#tip').hidden=true;guide.textContent=instruction
 if(d.moved)render()
}
document.addEventListener('pointerdown',e=>{
 const el=e.target.closest('[data-color],#photo')
 if(!el||drag||comparing||e.button!==0)return
 let c=el.dataset.color
 if(el===canvas){
  const b=canvas.getBoundingClientRect(),v=at((e.clientX-b.left)/b.width,(e.clientY-b.top)/b.height)
  if(!v[3])return
  c=hex(v)
 }
 if($('#hex')===document.activeElement)$('#hex').blur()
 finishEdit();fold()
 drag={pointer:e.pointerId,el,c,x:e.clientX,y:e.clientY,before:snapshot(),moved:false,to:null}
 el.setPointerCapture(e.pointerId)
})
function preview(e){
 if(!drag||e.pointerId!==drag.pointer)return
 const x=e.clientX,y=e.clientY
 if(!drag.moved){
  if(Math.hypot(x-drag.x,y-drag.y)<4)return
  drag.moved=true;document.body.classList.add('dragging')
  $('#tip i').style.background=drag.c
  guide.textContent='松手应用，移出画面或按 Esc 取消'
 }
 const b=document.elementFromPoint(x,y)?.closest('#strip [data-target]')
 const next=b?doc.items[Number(b.dataset.target)]:hit(x,y)
 if(next!==drag.to){
  restore(drag.before);drag.to=next
  if(next)affected(next).forEach(i=>assign(i,drag.c))
  render()
 }
 $('#tip span').textContent=next?next.name+'  '+drag.c:drag.c
 floating($('#tip'),null,x,y)
}
document.addEventListener('pointermove',preview)
document.addEventListener('pointerup',e=>{
 if(!drag||e.pointerId!==drag.pointer)return
 preview(e)
 const {to,c,moved,before}=drag
 cancelDrag()
 if(!moved)return change(c)
 if(!to)return
 if(to.siblings!==selected().siblings)doc.linked=false
 doc.selected=to.id
 affected(to).forEach(i=>assign(i,c))
 commit(before);render()
})
for(const type of ['pointercancel','lostpointercapture']){
 document.addEventListener(type,e=>{if(e.pointerId===drag?.pointer)cancelDrag()})
}
document.addEventListener('click',e=>{
 const b=e.target.closest('[data-color]')
 if(b&&!e.detail)change(b.dataset.color)
})

const modal=$('#confirm'),drop=$('#drop'),send=$('#send')
const settings=$('#settingsPanel'),form=$('#cloudForm'),keyInput=$('#apiKey')
const available=(live?$('meta[name="local-services"]')?.content||'':'').split(',')
const agents=[
 {id:'codex',name:'Codex',model:'gpt-6.2-sol'},
 {id:'pi',name:'Pi',model:'deepseek-flash'}
]
for(const agent of agents)agent.enabled=available.includes(agent.id)
if(desktop)$('#ephemeral').textContent='服务设置和密钥只在本次运行期间保留，退出应用后清空。'
const clouds=[]
let currentEdit=null,serial=0,pending=null,working=false,imports=0
const enabled=()=>[...agents,...clouds].filter(s=>s.enabled)
let selectedService
const unavailable=live?'未启用重建服务，请将图片导入左栏取色':'离线模式仅支持在左栏导入图片取色'
function updateServices(){
 const list=enabled()
 if(!list.includes(selectedService))selectedService=list[0]
 $('#import').disabled=$('#shotFile').disabled=!selectedService
 $('#import').title=selectedService?'导入截图生成试色稿':unavailable
 sceneMenu()
}
function serviceRow(service){
 const row=element('div','service'),caption=element('div')
 const missing=!service.endpoint&&!available.includes(service.id)
 const label=element('strong','trim',service.name)
 label.title=service.name
 const subtitle=element('small','trim',missing?'未检测到':service.model+(service.endpoint?' · '+new URL(service.endpoint).host:''))
 subtitle.title=subtitle.textContent;caption.append(label,subtitle);row.append(caption)
 if(service.endpoint){
  const edit=element('button','link','编辑'),remove=element('button','link remove','移除')
  edit.onclick=()=>editCloud(service)
  remove.onclick=()=>{
   if(!window.confirm('从此页移除「'+service.name+'」及其密钥？'))return
   if(currentEdit===service)hideForm()
   clouds.splice(clouds.indexOf(service),1);showSettings();updateServices()
  }
  row.append(edit,remove)
 }
 const toggle=element('input');toggle.type='checkbox'
 toggle.checked=service.enabled;toggle.disabled=missing
 toggle.setAttribute('aria-label','启用 '+service.name)
 toggle.onchange=()=>{service.enabled=toggle.checked;updateServices()}
 row.append(toggle);return row
}
function showSettings(){
 $('#locals').replaceChildren(...agents.map(serviceRow))
 $('#clouds').replaceChildren(...clouds.map(serviceRow))
}
function editCloud(service){
 form.reset();currentEdit=service
 $('#cloudName').value=service?.name||''
 $('#endpoint').value=service?.endpoint||''
 $('#model').value=service?.model||''
 keyInput.required=!service
 keyInput.placeholder=service?'不填则沿用原密钥，换地址需重填':'仅在当前页使用'
 $('#formError').hidden=true;form.hidden=false;$('#serviceList').hidden=true
 $('#settingsTitle').textContent=service?'编辑云端服务':'添加云端服务'
 $('#cloudName').focus();form.scrollIntoView({block:'nearest'})
}
function hideForm(){
 form.reset();keyInput.value='';form.hidden=true;currentEdit=null;$('#serviceList').hidden=false
 $('#settingsTitle').textContent='设置'
}
$('#settings').hidden=!live
$('#settings').onclick=()=>{showSettings();settings.showModal()}
$('#closeSettings').onclick=()=>settings.close()
settings.onclose=hideForm
$('#addCloud').onclick=()=>editCloud(null)
$('#back').onclick=hideForm
form.onsubmit=e=>{
 e.preventDefault()
 const name=$('#cloudName').value.trim(),model=$('#model').value.trim(),key=keyInput.value.trim()
 const fail=text=>{$('#formError').textContent=text;$('#formError').hidden=false}
 if(!name||['参考图',...agents.map(s=>s.name),...clouds.filter(s=>s!==currentEdit).map(s=>s.name)].some(n=>n.toLowerCase()===name.toLowerCase()))return fail('请填写一个未使用的服务名称。')
 let url
 try{url=new URL($('#endpoint').value.trim())}catch{return fail('请填写完整的 HTTPS 接口地址。')}
 if(url.protocol!=='https:'||url.username||url.password||url.href.includes('?')||url.href.includes('#')||!url.pathname.endsWith('/chat/completions'))return fail('请使用以 /chat/completions 结尾的 HTTPS 地址，不含账号或查询参数。')
 if(!/^[!-~]+$/.test(model))return fail('请填写模型 ID，不能包含空格。')
 if(!key&&url.href!==currentEdit?.endpoint)return fail('新增或更换接口地址时需填写 API 密钥。')
 if(key&&!/^[!-~]+$/.test(key))return fail('请检查密钥中的空格或特殊字符。')
 const service=currentEdit||{id:'cloud-'+(++serial),enabled:true}
 Object.assign(service,{name,model,endpoint:url.href,key:key||service.key})
 if(!currentEdit)clouds.push(service)
 hideForm();showSettings();updateServices()
}
updateServices()
const receivers=$('#receivers')
function listReceivers(){
 receivers.replaceChildren(element('legend','','选择重建服务'))
 for(const service of enabled()){
  const label=element('label'),radio=element('input')
  radio.type='radio';radio.name='receiver';radio.value=service.id
  radio.checked=service===selectedService
  radio.onchange=()=>{
   selectedService=service;showRecipient()
   $('#msg').textContent=''
  }
  label.append(radio,element('strong','',service.name),element('small','',service.model))
  receivers.append(label)
 }
 showRecipient()
}
function showRecipient(){
 const service=selectedService
 $('#address').textContent=service.endpoint||'通过本机 '+service.name+' 账户调用模型'
}
function review(file){
 if(!file||modal.open||settings.open)return
 cancelDrag();endCompare()
 if(!selectedService){toast(unavailable);return}
 if(!['image/png','image/webp','image/jpeg'].includes(file.type)||!file.size||file.size>12*1024*1024){
  toast('请选择 12 MB 以内的 PNG、JPEG 或 WebP 截图');return
 }
 releasePreview();pending=file;$('#shot').src=URL.createObjectURL(file)
 listReceivers()
 $('#name').textContent='自定义'
 $('#msg').textContent='';modal.showModal();$('#dismiss').focus()
}
$('#import').onclick=()=>$('#shotFile').click()
$('#shotFile').onchange=e=>{review(e.target.files[0]);e.target.value=''}
$('#dismiss').onclick=()=>modal.close()
modal.oncancel=e=>{if(working)e.preventDefault()}
function releasePreview(){
 if(!pending)return
 URL.revokeObjectURL($('#shot').src);$('#shot').removeAttribute('src');pending=null
}
modal.onclose=()=>{
 if(modal.open)return
 releasePreview()
 $('#name').textContent=sceneTitle($('#scene').selectedIndex)
}
async function reconstruct(file,service){
 const engine=service.endpoint?'cloud':service.id
 if(desktop){
  const image=await new Promise((resolve,reject)=>{
   const reader=new FileReader()
   reader.onload=()=>resolve(reader.result.split(',')[1])
   reader.onerror=reject
   reader.readAsDataURL(file)
  })
  const config=service.endpoint?{endpoint:service.endpoint,model:service.model,key:service.key}:{}
  return JSON.parse(await native('generate',{engine,image,...config}))
 }
 const headers={'X-Import':live}
 if(service.endpoint)Object.assign(headers,{'X-Endpoint':service.endpoint,'X-Model':service.model,'X-Api-Key':service.key})
 const r=await fetch('/generate/'+engine,{method:'POST',headers,body:file,redirect:'error'})
 const result=await r.json()
 return r.ok?result:{error:result.error}
}
send.onclick=async()=>{
 if(!pending||working)return
 const file=pending,service=selectedService
 if(!service||receivers.querySelector(':checked')?.value!==service.id)return
 working=send.disabled=receivers.disabled=$('#dismiss').disabled=true
 $('#send').textContent='生成中…'
 const start=Date.now(),update=()=>$('#msg').textContent='正在重建图层 · '+Math.floor((Date.now()-start)/1000)+' 秒'
 update();const clock=setInterval(update,1000)
 try{
  const result=await reconstruct(file,service)
  if(!result.run?.layers?.length){
   $('#msg').textContent=result.error||'未能生成试色稿。请检查服务或换一张截图。';return
  }
  data.scenes.push({...result.run,name:'我的截图 '+(++imports),source:result.source})
  sceneMenu();openScene(data.scenes.length-1);modal.close()
  toast('已生成试色稿，按住对比可查看原图')
 }catch{$('#msg').textContent='未能导入。请检查本机服务后再试。'}
 finally{clearInterval(clock);send.textContent='发送并生成';working=send.disabled=receivers.disabled=$('#dismiss').disabled=false}
}
document.addEventListener('dragover',e=>{
 if(!e.dataTransfer.types.includes('Files'))return
 e.preventDefault()
 const area=e.target.closest('.left,.work')
 drop.hidden=!area||modal.open||settings.open
 if(drop.hidden){e.dataTransfer.dropEffect='none';return}
 if(area!==drop.parentElement)area.append(drop)
 if(area.matches('.left'))drop.textContent='换参考图 · 仅在本机取色'
 else if(!selectedService){
  e.dataTransfer.dropEffect='none'
  drop.textContent=unavailable
 }else drop.textContent='导入截图 · 选择服务并确认后发送'
})
document.addEventListener('dragleave',e=>{if(!e.relatedTarget)drop.hidden=true})
document.addEventListener('drop',e=>{
 e.preventDefault();drop.hidden=true
 const f=e.dataTransfer.files[0]
 if(!f||modal.open||settings.open)return
 if(e.target.closest('.left'))loadRef(URL.createObjectURL(f))
 else if(e.target.closest('.work'))review(f)
})
document.addEventListener('paste',e=>{
 if(settings.open||modal.open||e.target===document.querySelector('#hex'))return
 const f=e.clipboardData.files[0]
 if(!f||!f.type.startsWith('image/'))return
 e.preventDefault()
 if(e.target.closest('.left'))loadRef(URL.createObjectURL(f))
 else review(f)
})
document.addEventListener('keydown',e=>{
 if(settings.open||modal.open||e.target===$('#hex'))return
 if(desktop&&e.metaKey&&e.key.toLowerCase()==='o'){e.preventDefault();$('#refFile').click();return}
 if(e.key==='Escape'){
  // Let the open artwork picker consume Escape before exiting zoom.
  if(e.target.matches('#scene option'))return
  if(drag)cancelDrag()
  else if(isLarge())toggleZoom()
  else fold()
 }
 if((e.metaKey||e.ctrlKey)&&e.key.toLowerCase()==='z'&&!e.shiftKey){
  e.preventDefault();if(drag)cancelDrag();else undo()
 }
})
window.addEventListener('blur',()=>{endCompare();cancelDrag();drop.hidden=true})

showRecent();showShelf();openScene(0);loadRef(data.photo,true)
