// This script replaces only the template startup call in the photo web view.
const sampleList=[['1866149','午后沙发'],['2500073','针织毛衣'],['298863','皮革鞋履'],['36464744','沿河街景']]
const tints=[['松石绿','#347B73'],['雾蓝','#52799D'],['苔绿','#818B5E'],['赭橙','#C5764C'],['藕紫','#91657E']]
const photoMenu=$('#scene'),picture=new Image()
let current={},originalFrame='',photoId='',maskOn=false,subtract=false,picking=false,queuedTap=null,queued=null
let tint={id:0,name:'换入颜色',color:tints[0][1],parts:[]}
tint.siblings=[tint]
doc={scene:{width:3,height:2,name:'照片'},past:[],items:[tint],picks:[tint],selected:0,linked:false}
picture.draggable=false
picture.alt='照片画布，点选要换色的物体'
picture.tabIndex=0
stage.prepend(picture)
$('#css').hidden=$('.check').hidden=$('#every').hidden=true
let modelState='checking'
native('modelStatus').then(status=>{modelState=status;inspector()})
$('#png').classList.add('primary')
$('#tray h2').textContent='试色板'
$('#more').hidden=true
$('#tray .row').append(element('span','dim'))
$('#tray .row .dim').id='size'
$('#import').disabled=false
$('#import').title='打开照片 ⌘O'
$('#import').innerHTML=icon('upload')+'打开照片'
$('#groupLabel').insertAdjacentHTML('beforebegin','<div id="before"></div>')
$('.right').insertAdjacentHTML('beforeend',`
<section class="line" id="photoPanel">
 <div class="row"><h2>物体选区</h2><button class="link" id="showMask">查看选区</button></div>
 <p id="photoNote" role="status"></p>
 <div class="axis"><div class="row"><label for="spread">范围</label><output id="amount"></output></div>
 <input type="range" min="0" max="100" id="spread" value="50"></div>
 <div id="photoActions"><button class="btn" id="exclude">排除误选</button><button class="btn" id="clearArea">取消选择</button></div>
 <button class="btn primary" id="applyColor">应用此色</button>
 <button class="btn" id="restoreColor">恢复原色</button>
</section>`)
document.body.insertAdjacentHTML('beforeend',`
<dialog id="loadModel" aria-labelledby="modelTitle"><h2 id="modelTitle">下载物体识别模型？</h2><p class="dim">需要联网从 Apple 下载 Vision 模型。下载完成后会继续刚才的点选。照片留在这台 Mac 上，无需配置代理或 API 密钥。</p>
<div class="tools"><button class="btn" id="later">暂不下载</button><button class="btn primary" id="download">下载并继续</button></div></dialog>`)
$('#later').onclick=()=>$('#loadModel').close()
$('#download').onclick=()=>{$('#loadModel').close();perform('download')}
$('#import').onclick=()=>perform('open')
$('#png').onclick=()=>perform('export')
$('#undo').onclick=undo=()=>perform('undo')
$('#exclude').onclick=()=>{subtract=!subtract;maskOn=subtract;drawPhoto();inspector()}
$('#clearArea').onclick=()=>perform('clear')
$('#restoreColor').onclick=()=>perform('restore')
$('#showMask').onclick=()=>{maskOn=!maskOn;subtract=false;drawPhoto();inspector()}
$('#applyColor').onclick=()=>change(tint.color)
$('#spread').oninput=e=>{
 $('#amount').textContent=e.target.value+'%'
 perform('range',{amount:Number(e.target.value)})
}

function inspector(){
 const has=!!current.point,edited=!!current.edited
 $('#undo').disabled=picking||!current.undo
 $('#png').disabled=picking||!current.count
 $('#compare').disabled=!current.count&&!has
 $('#showMask').disabled=$('#clearArea').disabled=$('#exclude').disabled=$('#spread').disabled=!has
 $('#applyColor').hidden=edited
 $('#applyColor').disabled=!has
 $('#restoreColor').hidden=!edited
 $('#showMask').textContent=maskOn?'隐藏选区':'查看选区'
 $('#showMask').setAttribute('aria-pressed',String(maskOn))
 $('#exclude').textContent=subtract?'停止排除':'排除误选'
 $('#exclude').setAttribute('aria-pressed',String(subtract))
 $('#spread').value=current.amount??50
 $('#amount').textContent=$('#spread').value+'%'
 const before=$('#before')
 before.replaceChildren()
 if(has)before.append(dot(current.originalColor),document.createTextNode('原色  '+current.originalColor))
 else before.textContent='点选物体后可调整颜色'
 const local=modelState==='local'||modelState==='similar'
 const similar=current.selectionMode==='similar'
 let note='点照片选物体。选中后，可在这里修正范围或恢复原色。'
 if(subtract)note=similar?'点一下要保留原色的位置，局部擦除选区。':'点照片中要保留原色的部分。'
 else if(similar)note='已按相近颜色选区，可调整范围或排除误选。'
 else if(edited)note=local?'恢复原色只影响当前物体。':'恢复原色只影响当前物体，其他换色会保留。'
 else if(has)note=local?'可调整范围或排除误选。':'拖动范围滑块调整选区，或点「排除误选」修正。'
 else if(local)note=modelState==='similar'?'点选相近颜色。':'点选物体即可离线换色。'
 else if(modelState==='download')note='首次点选需联网下载 Apple Vision 模型。确认后才下载，照片留在本机。'
 $('#photoNote').textContent=local?'当前系统低于 macOS 27，换色效果可能不佳。'+note:note
 guide.textContent=subtract?'点一下不需要换色的区域':edited?'直接点下一个物体，保留当前换色':has?'点下方色块换色，或在右侧微调':instruction
 $('#size').textContent=current.width?((current.count?'已换色 '+current.count+' 处   ·   ':'')+current.width+' × '+current.height):''
}
function mark(p,cls,color){
 const pin=element('i',cls,cls==='omit'?'−':'')
 Object.assign(pin.style,{left:p[0]*100+'%',top:p[1]*100+'%'})
 pin.style.setProperty('--paint',color||'transparent')
 ring.append(pin)
}
function drawPhoto(){
 const url=comparing?originalFrame:maskOn&&current.mask?current.mask:current.result
 if(url&&picture.getAttribute('src')!==url)picture.src=url
 ring.replaceChildren()
 if(!comparing&&current.point&&maskOn){
  mark(current.point,'pin',current.originalColor)
  for(const p of current.exclusions)mark(p,'omit')
 }
}
highlight=()=>{}
paintComparison=()=>drawPhoto()
const oldEnd=endCompare
endCompare=()=>{oldEnd();drawPhoto()}
$('#compare').onlostpointercapture=$('#compare').onkeyup=$('#compare').onblur=endCompare
showContrast=inspector
tray=()=>{
 $('#strip').replaceChildren(...tints.map(([name,c])=>{
  const token=element('div','token'),b=element('button','tone'),v=element('button','value',c)
  paintReadout(b,c)
  b.setAttribute('aria-pressed',String(c===tint.color))
  if(c===tint.color)b.innerHTML=icon('check')
  b.append(element('span','',name));b.onclick=()=>change(c)
  v.title='复制 '+c;v.onclick=()=>copy(c,'已复制 '+c)
  token.append(b,v);return token
 }))
}

async function perform(op,options={}){
 if(picking){
  // A later adjustment belongs to the pending target and cannot replace its tap.
  if(op==='tap'){queuedTap=options;queued=null}
  else if(op==='dye'||op==='range')queued={op,options}
  return false
 }
 picking=true
 const opening=['sample','open','drop'].includes(op)
 const selecting=op==='tap'||op==='download'
 let picked=false
 photoMenu.disabled=$('#import').disabled=true
 if(op==='tap'){
  ring.replaceChildren();mark([options.x,options.y],'waiting')
  guide.textContent='正在识别物体…'
 }else if(op==='download')guide.textContent='正在准备系统模型…'
 try{
  const next=await native('vision',{op,...options})
  if(next.download){modelState='download';$('#loadModel').showModal();return false}
  if(next.selectionMode==='ready')modelState='ready'
  if(next.saved)toast('已导出换色照片')
  if(!next.result||(selecting&&!next.point))return false
  picked=!!next.point
  if(opening){
   originalFrame=next.result
   doc.scene={name:next.name,width:next.width,height:next.height}
   photoId=options.id||'local'
   photoMenu.querySelector('option[value="local"]')?.remove()
   if(photoId==='local'){
    const option=new Option(next.name,'local')
    option.toggleAttribute('data-studio-user',!options.untitled)
    photoMenu.add(option)
   }
   $('#name').toggleAttribute('data-studio-user',photoId==='local'&&!options.untitled)
   $('#name').textContent=photoId==='local'?next.name:sampleList.find(([id])=>id===photoId)?.[1]||next.name
   fit()
  }
  current=next
  subtract=false
  maskOn=!!next.point&&(!next.edited||op==='range'&&maskOn)
  if(next.edited&&op!=='dye'&&!queued)tint.color=next.color
  if(op==='restore')toast('已恢复这个物体的原色')
  if(op==='dye'&&next.edited&&!queued)remember(next.color)
  return true
 }catch(e){toast(e.message||'无法处理这张图片，请重试');return false}
 finally{
  picking=false
  photoMenu.disabled=$('#import').disabled=false
  photoMenu.value=photoId
  drawPhoto()
  if(queuedTap){
   const tap=queuedTap;queuedTap=null
   perform('tap',tap)
  }else{
   if(selecting&&!picked){
    queued=null
    if(current.edited)tint.color=current.color
   }
   if(!queued)render()
   else {const later=queued;queued=null;perform(later.op,later.options)}
  }
 }
}
change=c=>{
 if(comparing)return
 tint.color=c;render()
 if(current.point)perform('dye',{color:c})
 else toast('已选好颜色，请点照片中的物体')
}
axes.forEach(({bar})=>{
 bar.oninput=()=>{
  const values=axes.map(a=>Number(a.bar.value))
  tint.color=fromHsl(values);render(values)
  if(current.point)perform('dye',{color:tint.color})
 }
 bar.onchange=bar.onblur=null
})
function pointAt(e){
 const b=picture.getBoundingClientRect()
 return {x:(e.clientX-b.left)/b.width,y:(e.clientY-b.top)/b.height}
}
picture.onclick=e=>{if(!comparing)perform('tap',{...pointAt(e),exclude:subtract})}
picture.onkeydown=e=>{if(e.key==='Enter')perform('tap',{x:.5,y:.5,exclude:subtract})}
hit=(x,y)=>document.elementFromPoint(x,y)===picture?tint:null
document.addEventListener('pointerup',async e=>{
 if(!drag||e.pointerId!==drag.pointer)return
 const c=drag.c,moved=drag.moved,over=document.elementFromPoint(e.clientX,e.clientY)===picture
 e.stopImmediatePropagation();cancelDrag()
 if(!moved)return change(c)
 if(over&&await perform('tap',pointAt(e))&&!picking)change(c)
},true)
document.addEventListener('keydown',e=>{
 if(e.target===$('#hex')||$('#loadModel').open)return
 if(e.metaKey&&e.key.toLowerCase()==='o'){e.preventDefault();e.stopImmediatePropagation();$('#import').click()}
 if(e.key==='Escape'&&!isLarge()&&!drag&&current.point){
  if(subtract)$('#exclude').click()
  else perform('clear')
 }
 if(e.code==='Space'&&!e.repeat&&e.target.tagName!=='BUTTON'){e.preventDefault();startCompare()}
},true)
document.addEventListener('keyup',e=>{if(e.code==='Space')endCompare()})
async function receivePhoto(file){
 if(!file||!file.type.startsWith('image/'))return toast('请拖入一张照片')
 const reader=new FileReader()
 reader.onload=()=>{
  const name=file.name.replace(/\.[^.]+$/,'')
  perform('drop',{data:reader.result.split(',')[1],name:name||'粘贴的照片',untitled:!name})
 }
 reader.onerror=()=>toast('无法读取图片')
 reader.readAsDataURL(file)
}
document.addEventListener('dragover',e=>{
 if(!e.target.closest('.work')||!e.dataTransfer.types.includes('Files'))return
 e.stopImmediatePropagation();e.preventDefault()
 $('.work').append(drop);drop.hidden=false;drop.textContent='打开照片 · 仅在本机换色'
},true)
document.addEventListener('drop',e=>{
 if(!e.target.closest('.work'))return
 e.stopImmediatePropagation();e.preventDefault();drop.hidden=true;receivePhoto(e.dataTransfer.files[0])
},true)
document.addEventListener('paste',e=>{
 if(e.target.closest('.left,#hex')||!e.clipboardData.files.length)return
 e.stopImmediatePropagation();e.preventDefault();receivePhoto(e.clipboardData.files[0])
},true)
photoMenu.setAttribute('aria-label','切换照片')
photoMenu.replaceChildren(...sampleList.map(([id,title])=>new Option(title,id)))
photoMenu.onchange=()=>{if(photoMenu.value!==photoId)return perform('sample',{id:photoMenu.value})}
showRecent();showShelf();loadRef(data.photo,true);render();perform('sample',{id:sampleList[0][0]})
