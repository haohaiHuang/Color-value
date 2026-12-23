// AI estimates geometry once per selection. Changing the colour never calls the model.
const methodAI=$('#smart'),methodLocal=$('#classic'),caption=$('#footprint p')
let preferAI=true
const wantsAI=it=>it.smart??preferAI
const photoBusy=()=>doc.photo&&doc.items.some(it=>wantsAI(it)&&it.pending&&(it===selected()||it.color!==it.initialColor))

function affinity(pixels,point){
 const i=point*4,r=pixels[i],g=pixels[i+1],b=pixels[i+2]
 const a=r-g,c=b-g,n=Math.sqrt(a*a+c*c),value=Math.max(r,g,b)
 const strength=n/(value+12)
 return i=>{
  const R=pixels[i],G=pixels[i+1],B=pixels[i+2]
  const A=R-G,C=B-G,m=Math.sqrt(A*A+C*C),v=Math.max(R,G,B)
  if(strength<.15)return Math.max(0,1-Math.hypot((v-value)/170,(A-a)/55,(C-c)/55))
  const cosine=(A*a+C*c)/Math.max(1,n*m)
  const ratio=m/(v+12)/strength
  const hue=Math.min(1,Math.max(0,(cosine-.74)/.21))
  return hue*Math.min(1,ratio*2.55)
 }
}
// When two predictions describe the same surface, trust the more selective
// one for enclosed objects. Do not let the colour fill close these holes.
function interiorObjects(mask,raw,scores,seed,offset){
 const side=256,n=side*side
 let holes=null
 for(let i=0;i<3;i++){
  if(i*n===offset||scores[i]<.65)continue
  const alt=raw.subarray(i*n,(i+1)*n)
  if(alt[seed]<180)continue
  let size=0,inside=0,common=0
  for(let p=0;p<n;p++){
   if(mask[p]>=128)size++
   if(alt[p]>=180){inside++;if(mask[p]>=128)common++}
  }
  if(common<size*.6||common<inside*.9)continue
  const seen=new Uint8Array(n),queue=new Int32Array(n)
  let tail=0
  function add(p){
   if(seen[p]||alt[p]>=222)return
   queue[tail++]=p;seen[p]=1
  }
  for(let p=0;p<n;p++)if(!seen[p]&&alt[p]<222){
   tail=0;let inner=true,strong=0
   add(p)
   for(let head=0;head<tail;head++){
    const q=queue[head],x=q%side
    if(q===seed||q<side||q>=n-side||!x||x===side-1)inner=false
    if(alt[q]<170&&mask[q]>=128)strong++
    if(x)add(q-1)
    if(x<side-1)add(q+1)
    if(q>=side)add(q-side)
    if(q<n-side)add(q+side)
   }
   if(!inner||strong<6)continue
   holes??=new Uint8Array(n)
   for(let j=0;j<tail;j++)holes[queue[j]]=1
  }
 }
 if(holes){
  // Ignore isolated flecks of surface confidence inside a protected object.
  const copy=holes.slice()
  for(let p=257;p<n-257;p++)if(p!==seed&&!copy[p]&&copy[p-1]+copy[p+1]+copy[p-256]+copy[p+256]>=3)holes[p]=1
 }
 return holes
}

// Near a predicted edge, use the photograph's own detail. Only restore
// pixels that still match the surface immediately outside the hole.
function trimEdges(mask,holes,data,w,h){
 const sx=w/256,sy=h/256,steps=[-1,1,-256,256]
 let removed=0
 for(let y=0;y<h;y++)for(let x=0;x<w;x++){
  const p=y*w+x
  if(!mask[p])continue
  const u=Math.floor((x+.5)/sx),v=Math.floor((y+.5)/sy)
  if(!holes[v*256+u])continue
  let diff=Infinity
  const i=p*4
  for(let r=1;r<=2;r++){
   for(const step of steps){
    const q=v*256+u+r*step
    if(q<0||q>=65536||holes[q]||Math.abs((q%256)-u)>r||holes[q+step])continue
    const j=4*(Math.floor((Math.floor(q/256)+.5)*sy)*w+Math.floor((q%256+.5)*sx))
    if(!mask[j/4])continue
    const d=(data[i]-data[j])**2+(data[i+1]-data[j+1])**2+(data[i+2]-data[j+2])**2
    const tint=data[i]-data[i+2]-data[j]+data[j+2]
    diff=Math.min(diff,d+3*tint*tint)
   }
   if(diff<Infinity)break
  }
  mask[p]=Math.round(mask[p]*Math.max(0,Math.min(1,(650-diff)/450)))
  if(!mask[p])removed++
 }
 return removed
}

function selectMask(buffer,d,it){
 const raw=new Uint8Array(buffer,12),scores=new Float32Array(buffer,0,3)
 const {width:w,height:h,data}=d.image,similar=affinity(data,it.point)
 const base=it.area?.amount===50?it.area:Region.inspect(d.image,it.point,50,it.box)
 let best=-Infinity,offset=0
 for(let j=0;j<3;j++){
  let size=0,overlap=0,total=0,colour=0
  for(let k=0;k<65536;k++){
   const p=Math.floor(((k>>8)+.5)*h/256)*w+Math.floor(((k%256)+.5)*w/256)
   const a=raw[65536*j+k]/255,local=base.mask[p]/255
   size+=a;total+=local;overlap+=a*local
   if(a)colour+=a*similar(p*4)
  }
  const rank=.26*scores[j]+.47*overlap/(total+1)+.27*colour/(size+1)
  if(rank>best){best=rank;offset=j*65536}
 }
 const mask=raw.slice(offset,offset+65536)
 const seed=Math.floor((Math.floor(it.point/w)+.5)*256/h)*256+Math.floor((it.point%w+.5)*256/w)
 if(mask[seed]<32)throw Error('没有识别到所点区域')
 return {mask,holes:interiorObjects(mask,raw,scores,seed,offset)}
}
function hybridArea(it){
 const base=localArea(it)
 if(!wantsAI(it)||!it.ai)return base
 if(it.refined?.amount===it.amount)return it.refined
 const {width:w,height:h,data}=doc.image,similar=affinity(data,it.point)
 const m=it.ai.mask,mask=new Uint8Array(w*h),k=(it.amount-50)/50
 const {x0,y0,x1,y1}=it.box||{x0:0,y0:0,x1:w-1,y1:h-1}
 let count=0
 for(let y=y0;y<=y1;y++){
  const v=Math.min(255,Math.max(0,(y+.5)*256/h-.5))
  const top=Math.floor(v)*256,bottom=Math.min(65280,top+256),dy=v%1
  for(let x=x0;x<=x1;x++){
   const p=y*w+x
   if(!data[p*4+3])continue
   const u=Math.min(255,Math.max(0,(x+.5)*256/w-.5)),a=Math.floor(u),b=Math.min(255,a+1),dx=u-a
   const alpha=((1-dy)*((1-dx)*m[top+a]+dx*m[top+b])+dy*((1-dx)*m[bottom+a]+dx*m[bottom+b]))/255
   if(!alpha)continue
   // Require colour agreement inside the boundary. Exclude neighbouring skin,
   // glass and trim even if the semantic mask contains the entire subject.
   const match=similar(p*4)
   const t=Math.min(1,Math.max(0,(match-.32+k*.58)/.38))
   const gate=Math.max(t*t*(3-2*t),base.mask[p]/255)
   const coverage=Math.max(0,Math.min(1,(alpha-.18+k*.17)*1.6))
   mask[p]=Math.round(255*coverage*gate)
   if(mask[p])count++
  }
 }
 if(it.ai.holes)count-=trimEdges(mask,it.ai.holes,data,w,h)
 it.refined={...base,mask,count}
 return it.refined
}
function status(it){
 const smart=wantsAI(it)
 methodAI.setAttribute('aria-pressed',String(smart))
 methodLocal.setAttribute('aria-pressed',String(!smart))
 caption.innerHTML=smart&&it.pending?'本机识别中…<br>先预览相近色':smart&&it.failed?'未识别出边界<br>已用相近色':'浅色部分会换色<br>拖框可限定范围'
 $('#png').disabled=photoBusy()
}
async function segment(d,it){
 const {width:w,height:h,data}=d.image
 d.photoID??=crypto.randomUUID()
 const coords=[w,h,it.point%w,Math.floor(it.point/w)]
 if(it.box)coords.push(it.box.x0,it.box.y0,it.box.x1,it.box.y1)
 const send=body=>fetch('segment',{method:'POST',headers:{'Content-Type':'application/octet-stream',Photo:d.photoID,Selection:coords.join(',')},body,signal:AbortSignal.timeout(20000)})
 let resp=await send(d.encoded?null:data)
 if(resp.status===409)resp=await send(data)
 if(!resp.ok)throw Error('分割服务不可用')
 const raw=await resp.arrayBuffer()
 d.encoded=true
 return selectMask(raw,d,it)
}
function requestMask(it){
 if(drag||it!==selected())return
 const d=doc
 it.smart??=preferAI
 if(it.smart&&!it.ai&&!it.pending&&!it.failed){
  it.pending=true
  segment(d,it).then(m=>{it.ai=m}).catch(()=>{it.failed=true}).finally(()=>{
   it.pending=false
   if(doc!==d)return
   status(selected())
   if(drag||comparing)return
   render()
   if(swatchPreview)drawPhoto(false,{it:selected(),color:swatchPreview.dataset.color})
  })
 }
 status(it)
}
function setMethod(smart){
 finishEdit();stopSwatch()
 preferAI=selected().smart=smart
 if(smart)selected().failed=false
 render()
}
methodAI.onclick=()=>setMethod(true)
methodLocal.onclick=()=>setMethod(false)
for(const target of [spread,$('#footprint')]){
 for(const event of ['pointerenter','pointerleave'])target.addEventListener(event,()=>{if(doc.photo)markPhoto()})
}
