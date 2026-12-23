// Disposable offline photo study. One connected patch, seeded by an actual pixel.
const Region=(()=>{
 const clamp=(v,lo,hi)=>Math.min(hi,Math.max(lo,v))
 const light=(r,g,b)=>.299*r+.587*g+.114*b
 function inspect({data,width:w,height:h},point,amount=50,box=null){
  const n=w*h,i=point*4
  const r=data[i],g=data[i+1],b=data[i+2],y=light(r,g,b)
  const a=r-g,c=b-g,chroma=Math.hypot(a,c),weak=chroma<25
  const limit=0.28+amount*.014,rich=clamp((chroma/(y+14)-.78)*2,0,1)
  const mask=new Uint8Array(n),seen=new Uint8Array(n),queue=new Int32Array(n)
  let head=0,tail=0,count=0
  function visit(p){
   if(seen[p])return
   if(box&&(p%w<box.x0||p%w>box.x1||p<box.y0*w||p>=(box.y1+1)*w))return
   seen[p]=1
   const j=p*4
   if(!data[j+3])return
   const R=data[j],G=data[j+1],B=data[j+2],Y=light(R,G,B)
   const A=R-G,C=B-G,s=Math.sqrt(A*A+C*C)
   const hue=1-(a*A+c*C)/Math.max(1,chroma*s)
   const sat=s/(Y+14),refSat=chroma/(y+14)
   const diff=weak?Math.hypot((A-a)/27,(C-c)/27,(Y-y)/54):
    Math.sqrt(Math.max(0,hue)*(Y<y?3.3+2.7*rich:6)+((Y-y)/(246-30*rich))**2+
      (Math.max(0,1-sat/refSat)/.81)**2+(Math.max(0,sat/refSat-1)/(3.4-rich*.9))**2+
      (s<14?((14-s)/15)**2:0))
   if(diff>limit)return
   const t=clamp((limit-diff)/.24,0,1)
   mask[p]=Math.round(255*t*t*(3-2*t))
   if(mask[p]>0)count++
   if(mask[p]>38)queue[tail++]=p
  }
  visit(point)
  while(head<tail){
   const p=queue[head++],x=p%w
   if(x)visit(p-1)
   if(x+1<w)visit(p+1)
   if(p>=w)visit(p-w)
   if(p+w<n)visit(p+w)
  }
  // Cut narrow bridges between two similar surfaces. Re-grow up to the
  // original edge so seam pixels stay soft and thin selections still work.
  const radius=clamp(Math.round(Math.min(w,h)/150*(105-amount)/55),1,8)
  const dist=new Uint8Array(n)
  for(let p=0;p<n;p++)if(mask[p]>=85)
   dist[p]=p<w||p%w===0?1:Math.min(30,dist[p-1]+1,dist[p-w]+1)
  for(let p=n-1;p>=0;p--)if(dist[p])
   dist[p]=p>=n-w||p%w===w-1?1:Math.min(dist[p],dist[p+1]+1,dist[p+w]+1)
  let origin=point
  for(let j=1;dist[origin]<=radius&&j<=radius*2;j++)
   for(let u=-j;u<=j;u++)for(let v=-j;v<=j;v++){
    const k=point+u*w+v
    if(dist[k]>dist[origin])origin=k
   }
  if(dist[origin]>radius){
   head=0;tail=0;seen.fill(0)
   function flood(p,level){
    if(seen[p]||!mask[p]||dist[p]<=level)return
    seen[p]=1;queue[tail++]=p
   }
   flood(origin,radius)
   for(let level=radius;level>=-1;level--){
    const end=level===radius?Infinity:tail
    if(level<radius)head=0
    while(head<tail&&head<end){
     const p=queue[head++],x=p%w
     if(x)flood(p-1,level)
     if(x+1<w)flood(p+1,level)
     if(p>=w)flood(p-w,level)
     if(p+w<n)flood(p+w,level)
    }
   }
   if(seen[point]){
    count=0
    for(let p=0;p<n;p++)if(!seen[p])mask[p]=0;else count++
   }
  }
  // Fill small enclosed highlights, but keep real openings and transparent pixels.
  seen.fill(0)
  for(let p=0;p<n;p++)if(!mask[p]&&!seen[p]){
   head=0;tail=0;let hole=true
   queue[tail++]=p;seen[p]=1
   while(head<tail){
    const q=queue[head++]
    if(q<w||q>=n-w||q%w===0||q%w===w-1||!data[q*4+3])hole=false
    if(q>=w&&!mask[q-w]&&!seen[q-w]){queue[tail++]=q-w;seen[q-w]=1}
    if(q<n-w&&!mask[q+w]&&!seen[q+w]){queue[tail++]=q+w;seen[q+w]=1}
    if(q%w&&!mask[q-1]&&!seen[q-1]){queue[tail++]=q-1;seen[q-1]=1}
    if((q+1)%w&&!mask[q+1]&&!seen[q+1]){queue[tail++]=q+1;seen[q+1]=1}
   }
   if(hole&&tail<count*.035){
    for(let j=0;j<tail;j++)mask[queue[j]]=255
    count+=tail
   }
  }
  return {mask,point,count,amount,source:[r,g,b]}
 }
 // Map shadows and highlights on either side of the sampled tone. Preserve texture
 // by scaling the available highlight and shadow ranges independently.
 function apply(out,original,area,target){
  const {mask,source}=area,y=light(...source),z=light(...target)
  if(source.every((v,i)=>v===target[i]))return
  const chroma=target.map(v=>v-z)
  const low=Math.min(...chroma),high=Math.max(...chroma)
  const middle=clamp(z,15,240)
  for(let p=0;p<mask.length;p++){
   if(!mask[p])continue
   const i=p*4,k=mask[p]/255
   const l=light(original[i],original[i+1],original[i+2]),d=l-y
   const delta=d>=0?d*(256-middle)/(256-y):d*(middle+1)/(y+1)
   const D=delta<0?Math.max(delta,-middle):Math.min(delta,255-middle)
   const v=middle+D,scale=Math.min(1,v/Math.max(.001,-low),(255-v)/Math.max(.001,high))
   for(let j=0;j<3;j++){
    const colored=v+scale*chroma[j]
    out[i+j]+=k*(colored-out[i+j])
   }
  }
 }
 // Pick representative locations, not synthetic averages that cannot be clicked.
 function palette({data,width:w,height:h},seed){
  const bins=new Map(),step=Math.max(1,Math.floor(Math.sqrt(w*h/22000)))
  for(let y=1;y<h-1;y+=step)for(let x=1;x<w-1;x+=step){
   const p=y*w+x,i=p*4
   if(!data[i+3])continue
   const r=data[i],g=data[i+1],b=data[i+2],id=(r>>5)*64+(g>>5)*8+(b>>5)
   if(!bins.has(id))bins.set(id,{size:0,best:Infinity})
   const entry=bins.get(id)
   entry.size++
   const score=Math.abs(r-data[i-4])+Math.abs(g-data[i+4])+Math.abs(b-data[i+4*w])+10*Math.hypot(x/w-.5,y/h-.5)
   if(score<entry.best)Object.assign(entry,{best:score,p,r,g,b})
  }
  const list=[...bins.values()],picks=[]
  if(seed!=null&&data[seed*4+3])picks.push(seed)
  for(let k=picks.length;k<5&&list.length;k++){
   let best=-1,index=0
   for(let j=0;j<list.length;j++){
    const {p,r,g,b,size}=list[j]
    let diff=170
    for(const id of picks)diff=Math.min(diff,Math.hypot(r-data[id*4],g-data[id*4+1],b-data[id*4+2]))
    const score=Math.sqrt(size)*(diff**1.45)*(1+(Math.max(r,g,b)-Math.min(r,g,b))/150)
    if(score>best){best=score;index=j}
   }
   if(best<=0)break
   picks.push(list.splice(index,1)[0].p)
  }
  if(!picks.length)for(let i=3;i<data.length;i+=4)if(data[i])return [Math.floor(i/4)]
  return picks
 }
 return {inspect,apply,palette}
})()
