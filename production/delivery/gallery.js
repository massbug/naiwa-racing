"use strict"
const $ = id => document.getElementById(id)
const all = css => Array.from(document.querySelectorAll(css))
const label = (id,text) => {$(id).textContent = text}
const pad = n => String(n).padStart(2,"0")
const time = seconds => pad(Math.floor(seconds/60))+":"+pad(Math.floor(seconds)%60)
const shorter = window.matchMedia("(prefers-reduced-motion:reduce)").matches
const move = shorter ? "instant" : "smooth"
const press = (b,yes) => b.setAttribute("aria-pressed",String(yes))
const icon = '<svg width="20" height="20" viewBox="0 0 20 20" fill="none" stroke="currentColor" stroke-width="1.8"><path d="M4 16 16 4M4 4h12v12"/></svg>'
all(".attach a").forEach(a=>a.insertAdjacentHTML("beforeend",icon))
function element(parent,type,name="",text=""){
 const el=document.createElement(type)
 if(name)el.className=name
 el.textContent=text
 parent.appendChild(el)
 return el
}
function filters(container,labels,onChange){
 const buttons=labels.map((name,i)=>{
   let b=element($(container),"button","",name)
   press(b,i===0)
   b.addEventListener("click",()=>{
    buttons.forEach(v=>press(v,v===b))
    if(b.offsetLeft<$(container).scrollLeft||b.getBoundingClientRect().right>$(container).getBoundingClientRect().right){
      $(container).scrollTo({left:b.offsetLeft-buttons[0].offsetLeft-6,behavior:move})
    }
    onChange(name)
   })
   return b
 })
 return buttons
}
function row(container,item,line1,line2,onClick){
 const b=element($(container),"button","choice")
 const src=element(b,"img")
 src.alt=""
 src.loading="lazy"
 src.src=item
 const wrap=element(b,"div")
 element(wrap,"b","",line1)
 element(wrap,"small","",line2)
 b.onclick=onClick
 return b
}
function active(id,index){
 const wrap=$(id)
 const now=wrap.children[index]
 if(!now)return
 for(const b of wrap.children)b.setAttribute("aria-current",String(b===now))
 const box=wrap.getBoundingClientRect(), r=now.getBoundingClientRect()
 if(wrap.scrollWidth>wrap.clientWidth+3){
  if(r.left<box.left||r.right>box.right)wrap.scrollBy({left:r.left-box.left-(box.width-r.width)/2,behavior:move})
 }else if(r.top<box.top||r.bottom>box.bottom){
  wrap.scrollBy({top:r.top-box.top-(box.height-r.height)/2,behavior:move})
 }
}
function split(n){
 $("sweep").value=n
 $("view").style.setProperty("--split",n+"%")
 $("tagOld").hidden=n<18
 $("tagNew").hidden=n>82
 all("[data-split]").forEach(b=>press(b,n===Number(b.dataset.split)||(b.dataset.split==="50"&&n>0&&n<100)))
}
$("sweep").oninput=e=>split(+e.target.value)
all("[data-split]").forEach(b=>b.onclick=()=>split(+b.dataset.split))
let index=0, subset=data.pairs, sequence=0
function choose(k){
 index=(k+subset.length)%subset.length
 const pair=subset[index]
 active("choices",index)
 const epoch=++sequence
 $("view").classList.add("busy")
 let left=new Image(), right=new Image()
 left.src=pair.before
 right.src=pair.after
 Promise.all([left.decode(),right.decode()]).then(()=>{
   if(epoch!==sequence)return
   $("before").src=left.src
   $("after").src=right.src
   $("view").classList.remove("busy")
   $("oldFile").href=pair.before
   $("newFile").href=pair.after
   label("pairName",pair.title)
   label("captionFull",pair.title+"  ·  "+pair.route)
   label("meta",pair.route+"　"+(pair.mode==="选车"?"选车页":pair.s.toFixed(1)+" m　"+pair.v+" km/h")+"　"+pair.driver+"　"+pair.fov.toFixed(1)+"°")
   label("pairNote",pair.description)
   label("pairNum",pad(index+1)+" / "+pad(subset.length))
 }).catch(()=>{
  if(epoch===sequence){
    $("view").classList.remove("busy")
    label("pairName","原图载入失败，请确认截图文件夹和画廊放在一起")
  }
 })
}
function chooseList(category){
 subset=category==="精选"?data.pairs.filter(p=>p.priority>=0).sort((a,b)=>a.priority-b.priority):data.pairs.filter(p=>category==="全部"||p.mode===category)
 $("choices").replaceChildren()
 subset.forEach((p,i)=>row("choices",p.thumb,p.title,p.mode==="选车"?p.route+" · 选车":(p.mode==="演示"?"游戏内演示":p.route)+" · "+Math.round(p.s)+" m",()=>choose(i)))
 choose(0)
}
filters("pairFilters",["精选","驾驶","演示","公路定点","雾林定点","隧道","选车","全部"],chooseList)
all("[data-prev]").forEach(b=>b.onclick=()=>choose(index-1))
all("[data-next]").forEach(b=>b.onclick=()=>choose(index+1))
$("expand").onclick=()=>{
 $("bigView").appendChild($("view"))
 $("enlarge").showModal()
 $("sweep").focus()
}
$("enlarge").onclose=()=>$("homeView").appendChild($("view"))
chooseList("精选")
split(42)

const player=$("film")
let currentFilm=-1, movieRequest=0
function filmGuide(){
 const chapter=$("chapterMarks"),dash=$("dash")
 const modes=["追车","贴地","驾驶舱","侧前方","发车阵容","终点机位"]
 const states=["行驶","倒计时","腾空","冲线","结算"]
 let g,frame=-1,section=-1,pending=null
 const start=n=>g.samples?g.samples[n][0]*1e-6:n/60
 function lookup(t){
  // The MP4 time base is 1/60000. A seek into a variable-duration frame
  // must stay inside that frame, even when seeking backwards.
  if(!g.live)return Math.max(0,Math.min(g.count-1,Math.floor((t+.00004)*60)))
  let lo=0,hi=g.count
  const us=t*1e6+40
  while(lo+1<hi){
   const mid=(lo+hi)>>1
   if(g.samples[mid][0]<=us)lo=mid
   else hi=mid
  }
  return lo
 }
 function show(n,force=false){
  if(!g||frame===n&&!force)return
  frame=n
  let i=0
  while(i+1<g.chapters.length&&g.chapters[i+1][0]<=n)i++
  if(section!==i){
   section=i
   Array.from(chapter.children).forEach((b,j)=>b.setAttribute("aria-current",String(i===j)))
  }
  if(!g.samples||!dash.open)return
  const [us,m,speed,cam,scale,state,alt,fov]=g.samples[n]
  const ratio=scale/1000
  label("rideIndex",n+" / "+(g.count-1))
  label("rideDistance",(m/100).toFixed(2)+" m")
  label("rideSpeed",(speed/10).toFixed(1)+" km/h")
  label("rideView",modes[cam])
  label("rideFov",(fov/10).toFixed(1)+"°")
  label("rideState",alt?"近道 · "+states[state]:states[state])
  label("ridePixels",Math.round(1920*ratio)+" × "+Math.round(1080*ratio))
  $("ridePixels").toggleAttribute("data-lower",scale<1000)
  const dt=n?(us-g.samples[n-1][0])*.001:0
  label("rideGap",g.live?(n?dt.toFixed(2)+" ms":"首帧"):"1 / 60 s")
  $("rideGap").toggleAttribute("data-lower",!!g.live&&dt>100/3)
  $("prevFrame").disabled=n===0
  $("nextFrame").disabled=n+1===g.count
 }
 function inside(n){
  const w=n+1<g.count?start(n+1)-start(n):1/60
  return start(n)+Math.min(.003,w*.35)
 }
 function go(n,pause){
  const id=++movieRequest
  if(pause)player.pause()
  show(n)
  const apply=()=>{
   if(id===movieRequest)player.currentTime=inside(n)
  }
  if(player.readyState>0)apply()
  else{
   player.preload="metadata"
   player.addEventListener("loadedmetadata",apply,{once:true})
   player.load()
  }
 }
 function observe(){
  if(!player.requestVideoFrameCallback||pending!==null||!g)return
  pending=player.requestVideoFrameCallback((now,meta)=>{
   pending=null
   if(!player.seeking&&!player.paused)show(lookup(meta.mediaTime))
   if(!player.paused)observe()
  })
 }
 function cancel(){
  if(pending!==null)player.cancelVideoFrameCallback(pending)
  pending=null
 }
 player.addEventListener("playing",observe)
 player.addEventListener("pause",cancel)
 player.addEventListener("seeked",()=>{
  if(g)show(lookup(player.currentTime))
  if(!player.paused)observe()
 })
 player.addEventListener("timeupdate",()=>{
  if(g&&!player.requestVideoFrameCallback&&!player.seeking)show(lookup(player.currentTime))
 })
 player.addEventListener("ended",()=>{if(g)show(g.count-1)})
 dash.addEventListener("toggle",()=>{
  if(!g||!g.samples||!dash.open||dash.hidden)return
  if(!player.readyState||(player.paused&&!player.seeking&&player.currentTime===0))go(0,true)
  show(Math.max(0,frame),true)
 })
 $("nextFrame").onclick=()=>go(Math.min(g.count-1,frame+1),true)
 $("prevFrame").onclick=()=>go(Math.max(0,frame-1),true)
 function set(item){
  if(g===item.guide)return
  cancel()
  g=item.guide
  section=-1
  frame=-1
  dash.hidden=!g.samples
  dash.open=false
  chapter.replaceChildren()
  for(const [n,name] of g.chapters){
   const b=element(chapter,"button")
   b.type="button"
   element(b,"small","",time(start(n)))
   element(b,"span","",name)
   b.onclick=()=>go(n,false)
  }
  if(g.samples){
   $("rideSource").href=g.trace
   label("gapLabel",g.live?"录制帧间隔":"固定步长")
   label("rideTip",g.live?"帧号从 0 开始。间隔包含录制开销。橙色标出三维降采样或超过 33.33 毫秒的帧。":"按固定步长输出。这里的时间和速度来自比赛模拟，实际帧率见下方性能记录。")
  }
  show(0)
 }
 return {set,sourceTime:t=>inside(lookup(t))}
}
const guide=filmGuide()
function pickFilm(id,seek){
 const item=data.movies.find(v=>v.id===id)
 if(!item)return
 const serial=++movieRequest
 const target=Number.isFinite(seek)
 if(id!==currentFilm){
  player.pause()
  player.poster=item.poster
  player.preload="none"
  player.src=item.path
  player.load()
  currentFilm=id
 }
 label("movieName",item.name)
 label("movieFormat",item.type+"　·　"+item.format+"　·　"+time(item.seconds))
 label("movieNote",item.desc)
 guide.set(item)
 $("movieFile").href=item.path
 active("playList",data.movies.indexOf(item))
 if(target){
  const locate=()=>{
   if(serial!==movieRequest)return
   player.currentTime=guide.sourceTime(Math.max(0,seek))
   player.pause()
  }
  if(player.readyState>0)locate()
  else{
   player.preload="metadata"
   player.addEventListener("loadedmetadata",locate,{once:true})
   player.load()
  }
  $("films").scrollIntoView({block:"start",behavior:move})
 }
}
data.movies.forEach((p,i)=>row("playList",p.image,pad(p.id)+"　"+p.name,p.type+" · "+time(p.seconds),()=>pickFilm(p.id)))
if(data.movies.length)pickFilm(data.movies.find(m=>m.id===1)?.id??data.movies[0].id)

let shown=[],photo=0
function openStill(i){
 photo=(i+shown.length)%shown.length
 const p=shown[photo]
 $("lightImg").src=p.path
 $("lightImg").alt=p.caption
 $("stillUrl").href=p.path
 label("stillName",p.caption)
 let extra=p.category+"　"+pad(photo+1)+"/"+pad(shown.length)
 if(p.video!==null){
  extra+="　影片 "+pad(p.video)+" · "+time(p.offset)
  if(p.distance!==undefined)extra+="　"+Math.round(p.distance)+" m　"+p.speed+" km/h　"+["追车","贴地","驾驶舱","侧前方","发车阵容","终点机位"][p.cam]
 }
 label("stillDetail",extra)
 $("toFilm").hidden=p.video==null||!data.movies.some(x=>x.id===p.video)
 if(!$("light").open)$("light").showModal()
}
$("toFilm").onclick=()=>{
 const p=shown[photo]
 $("light").close()
 pickFilm(p.video,p.offset)
}
all("[data-close]").forEach(b=>b.onclick=()=>$(b.dataset.close).close())
all("[data-slide]").forEach(b=>b.onclick=()=>openStill(photo+Number(b.dataset.slide)))
document.addEventListener("keydown",e=>{
 if(e.altKey||e.ctrlKey||e.metaKey||e.target===player)return
 let delta=e.key==="ArrowLeft"?-1:e.key==="ArrowRight"?1:0
 if(!delta)return
 if($("light").open){
  e.preventDefault()
  openStill(photo+delta)
 }else if(e.target!==$("sweep")&&($("enlarge").open||$("compare").contains(e.target))){
  e.preventDefault()
  choose(index+delta)
 }
})
all("dialog").forEach(d=>d.addEventListener("click",e=>{
 if(e.target!==d)return
 const r=d.getBoundingClientRect()
 if(e.clientX<r.left||e.clientX>r.right||e.clientY<r.top||e.clientY>r.bottom)d.close()
}))
function populate(key,full=false){
 shown=data.stills[key]
 $("wall").replaceChildren()
 const n=full?shown.length:Math.min(8,shown.length)
 shown.slice(0,n).forEach((p,i)=>{
   const b=element($("wall"),"button","photo")
   const im=element(b,"img")
   im.alt=""
   im.loading="lazy"
   im.src=p.image
   const caption=element(b,"div","cap")
   element(caption,"b","",p.caption)
   element(caption,"small","",p.video!==null?time(p.offset):p.category)
   b.onclick=()=>openStill(i)
 })
 $("showAll").hidden=shown.length<=8
 label("showAll",full?"收起":"显示全部 "+shown.length+" 张")
 $("showAll").onclick=()=>{
   populate(key,!full)
   if(full)$("gallery").scrollIntoView({block:"start",behavior:move})
 }
}
const groups=Object.keys(data.stills)
filters("stillsNav",groups,k=>populate(k))
if(groups.length)populate(groups[0])
function mountPerformance(reports){
 if(!reports.length){$("performance").hidden=true;return}
 let report=reports[0],track="雪岭公路",quality="高",run
 const slider=$("station"),chart=$("profilePlot")
 const c=chart.getContext("2d")
 const dec=n=>n.toFixed(2)
 const timeAt=i=>i*25
 const active=()=>Number(slider.value)
 const nearest=i=>Math.max(0,Math.min(95,Math.round(i)))
 const chartInk={m:"#a4b2be",p:"#82dbd1",w:"#ff9055"}
 function paint(){
   const cells=run.sectors
   const {width:w,height:h}=chart.getBoundingClientRect()
   if(w<80||h<60)return
   const dpr=Math.min(devicePixelRatio||1,2)
   chart.width=Math.round(w*dpr)
   chart.height=Math.round(h*dpr)
   c.setTransform(dpr,0,0,dpr,0,0)
   const base=h-26,left=43,right=w-17,span=right-left
   const roof=Math.max(40,Math.ceil(run.worst_ms/10)*10)
   const x=i=>left+span*(i+.5)/96,y=ms=>base-(base-11)*ms/roof
   c.font='11px system-ui'
   const i=active()
   function line(x0,y0,x1,y1,color){
    c.lineWidth=1
    c.strokeStyle=color;c.beginPath();c.moveTo(x0,y0);c.lineTo(x1,y1);c.stroke()
   }
   c.fillStyle="#b1bdc0";c.textAlign="right"
   for(let k=0;k<=roof;k+=(roof>80?Math.ceil(roof/5/10)*10:roof>50?20:10)){
    const y0=y(k)
    line(left,y0,right,y0,"#344048")
    c.fillText(k?String(k):"ms",left-10,y0+4)
   }
   c.setLineDash([6,4])
   line(left,y(1000/60),right,y(1000/60),"#9faeb0")
   c.setLineDash([])
   const spacing=w<550?32:16
   for(let n=0;n<=96;n+=spacing){
    c.textAlign=n===0?"left":n===96?"right":"center"
    c.fillText(timeAt(n)+" m",left+span*n/96,h-5)
   }
   c.fillStyle="#ff905518"
   c.fillRect(x(i)-span/192,9,Math.max(2,span/96),base-9)
   for(const key of ["w","p","m"]){
    c.lineWidth=key==="p"?2:1.4
    c.strokeStyle=chartInk[key];c.lineJoin="round"
    c.beginPath();cells.forEach((r,j)=>{if(j===0)c.moveTo(x(j),y(r[key]));else c.lineTo(x(j),y(r[key]))})
    c.stroke()
   }
   line(x(i),9,x(i),base,"#eff5efb5")
   for(const key of ["m","p","w"]){
    c.beginPath();c.arc(x(i),y(cells[i][key]),3.6,0,Math.PI*2)
    c.fillStyle=chartInk[key];c.fill()
   }
 }
 function point(){
  const index=active(),s=run.sectors[index],km=timeAt(index)
  const range=km+"–"+(km+25)+" m"
  label("location",range)
  label("surface",track+" · "+quality+"画质")
  label("frameTime","中位数 "+dec(s.m)+"　P95 "+dec(s.p)+"　最长 "+dec(s.w)+" ms")
  const summary="最长帧位于 "+s.peak.toFixed(1)+" m"+(s.air?"，当时正在腾空":s.tunnel?"，位于近道内":"")+"，车速 "+s.v+" km/h，三维分辨率比例 "+s.scale.toFixed(1)+"%，绘制调用 "+s.draws+" 次。本段 "+s.count+" 帧中有 "+s.late+" 帧超过 33.33 毫秒。"
  label("peakDetail",summary)
  slider.setAttribute("aria-valuetext",range+"，本段 P95 "+dec(s.p)+" 毫秒，最长 "+dec(s.w)+" 毫秒。")
  paint()
 }
 function jump(){
  slider.value=run.sectors.reduce((a,b,i,v)=>b.w>v[a].w?i:a,0)
  point()
 }
 function route(){
  run=report.stats.find(q=>q.track===track&&q.level===quality)
  all("#stats tr").forEach(tr=>tr.classList.toggle("current",tr.dataset.case===run.name))
  $("rawProfile").href=run.csv
  jump()
 }
 function fill(){
  label("screen",(report.key==="desktop"?"大窗口 ":"测试窗口 ")+report.display)
  label("summary",report.summary)
  $("statFile").href=report.link
  $("stats").replaceChildren()
  for(const r of report.stats){
   const tr=element($("stats"),"tr",r.level==="高"?"high":"")
   tr.dataset.case=r.name
   for(const value of [r.track,r.level,...[r.fps,r.p95_ms,r.p99_ms,r.worst_ms].map(dec)])element(tr,"td","",value)
  }
  route()
 }
 filters("levelNav",["高画质","极致画质","流畅画质"],q=>{quality=q.slice(0,-2);route()})
 filters("trackNav",["雪岭公路","雾林速降"],t=>{track=t;route()})
 filters("windowNav",reports.map(x=>x.display),s=>{report=reports.find(x=>x.display===s);fill()})
 slider.addEventListener("input",point)
 slider.addEventListener("pointermove",e=>{
  if(e.pointerType!=="mouse"||e.buttons)return
  const box=slider.getBoundingClientRect()
  const index=nearest(96*(e.clientX-box.left)/box.width-.5)
  if(active()!==index){slider.value=index;point()}
 })
 $("worst").onclick=jump
 fill()
 new ResizeObserver(paint).observe(chart)
}
mountPerformance(data.reports)

// The two views share a single decoded frame. The title strip in the MP4
// lives wholly above the pictures and is replaced by the accessible controls.
function mountTwin(spec){
 if(!spec)return
 const source=$("mates"),box=$("twins"),canvas=$("twinCanvas")
 const painter=canvas.getContext("2d",{alpha:false})
 const seek=$("seekTwin"),wipe=$("mvSplit"),pick=$("pickTake")
 const clips=spec.timeline,last=spec.count-1,fps=spec.fps
 const clamp=n=>Math.min(last,Math.max(0,Math.round(n)))
 const indexAt=n=>clips.findIndex(c=>c.start<=n&&n<c.start+c.count)
 const stamp=f=>time(f/fps)+"."+pad(Math.floor((f%fps)*100/fps))
 let frame=0,section=-1,repeat=false,started=false,callback=null,stepping=false
 const callbacks=typeof source.requestVideoFrameCallback==="function"
 const help=$("twinHint").textContent
 seek.max=String(last)
 $("pairMovie").href=spec.path
 $("movingPair").hidden=false
 for(const [i,clip] of clips.entries()){
  const opt=element(pick,"option","",pad(i+1)+"　"+clip.name)
  opt.value=String(i)
 }
 function show(n){
  frame=clamp(n)
  seek.value=frame
  const i=indexAt(frame)
  if(i!==section){
   section=i
   pick.value=i
   label("takeKind",clips[i].type)
  }
  label("twinTime",stamp(frame))
  seek.setAttribute("aria-valuetext",clips[section].name+"，"+stamp(frame)+"，第 "+(frame+1)+" 帧")
 }
 function draw(){
  if(!box.open||source.readyState<2||source.seeking)return
  if(source.videoWidth!==2*spec.width||source.videoHeight!==spec.height+spec.matte)return
  const w=spec.width,h=spec.height,q=Math.round(w*Number(wipe.value)/100)
  if(q>0)painter.drawImage(source,0,spec.matte,q,h,0,0,q,h)
  if(q<w)painter.drawImage(source,w+q,spec.matte,w-q,h,q,0,w-q,h)
  $("twinView").classList.remove("busy")
 }
 function slide(n){
  wipe.value=n
  $("twinView").style.setProperty("--split",n+"%")
  $("mvOld").hidden=n<18
  $("mvNew").hidden=n>82
  all("[data-both]").forEach(b=>press(b,n===Number(b.dataset.both)||(b.dataset.both==="50"&&n>0&&n<100)))
  draw()
 }
 function moveTo(n,stop=true){
  if(stop)source.pause()
  stepping=stop
  show(n)
  source.currentTime=(frame+.17)/fps
  if(!source.seeking)draw()
 }
 function track(now,meta){
  callback=null
  if(!box.open||source.paused||source.seeking||stepping)return
  const f=clamp(meta?meta.mediaTime*fps:Math.floor(source.currentTime*fps))
  const active=clips[section]
  if(repeat&&active&&f>=active.start+active.count){
    moveTo(active.start,false)
    return
  }
  show(f)
  draw()
  request()
 }
 function request(){
  if(callback!==null||!box.open||source.paused||source.seeking)return
  callback=callbacks?source.requestVideoFrameCallback(track):requestAnimationFrame(track)
 }
 function unschedule(){
  if(callback===null)return
  if(callbacks)source.cancelVideoFrameCallback(callback)
  else cancelAnimationFrame(callback)
  callback=null
 }
 function start(){
  if(frame===last||source.ended)moveTo(repeat?clips[section].start:0,false)
  stepping=false
  label("twinHint",help)
  source.play().catch(e=>{
   if(box.open&&e.name!=="AbortError")
     label("twinHint","请按播放键。若浏览器无法解码，请打开右上角的并排原片。")
  })
 }
 source.addEventListener("playing",()=>{label("runPair","暂停");request()})
 source.addEventListener("pause",()=>{label("runPair","播放");unschedule()})
 source.addEventListener("ended",()=>{
  if(repeat&&box.open){moveTo(clips[section].start,false);start()}
  else{show(last);draw()}
 })
 source.addEventListener("seeked",()=>{draw();request()})
 source.addEventListener("loadeddata",draw)
 source.addEventListener("error",()=>{
  $("twinView").classList.remove("busy")
  label("twinHint","请检查影片文件夹，或直接用本机播放器打开并排原片。")
 })
 $("movingPair").onclick=()=>{
  player.pause()
  box.showModal()
  if(!started){
   $("twinView").classList.add("busy")
   source.src=spec.path
   source.muted=true
   source.load()
   started=true
  }
  draw()
  start()
 }
 box.addEventListener("close",()=>{source.pause();unschedule()})
 box.addEventListener("keydown",e=>{
  if(e.metaKey||e.ctrlKey||e.altKey||e.target===pick)return
  if(e.code==="BracketLeft"||e.code==="BracketRight"){
   e.preventDefault()
   moveTo(frame+(e.code==="BracketLeft"?-1:1))
  }
  if(e.code==="Space"&&e.target.tagName!=="BUTTON"){
   e.preventDefault()
   $("runPair").click()
  }
 })
 $("runPair").onclick=()=>{if(source.paused)start();else source.pause()}
 $("gainPair").onclick=()=>{
  source.muted=!source.muted
  label("gainPair",source.muted?"开声音":"静音")
 }
 $("slow").onclick=()=>{
  source.playbackRate=source.playbackRate===1 ? .5 : 1
  press($("slow"),source.playbackRate===.5)
 }
 $("repeatPair").onclick=()=>{repeat=!repeat;press($("repeatPair"),repeat)}
 press($("repeatPair"),false);press($("slow"),false)
 all("[data-frame]").forEach(b=>b.onclick=()=>moveTo(frame+Number(b.dataset.frame)))
 all("[data-both]").forEach(b=>b.onclick=()=>slide(Number(b.dataset.both)))
 pick.onchange=()=>moveTo(clips[Number(pick.value)].start,source.paused)
 seek.oninput=()=>moveTo(Number(seek.value))
 wipe.oninput=()=>slide(Number(wipe.value))
 slide(50)
 show(0)
}
mountTwin(data.twin)

function responsePanel(runs){
 if(!runs || !runs.length)return
 const audio=$("traceAudio"),canvas=$("mixWave"),ctx=canvas.getContext("2d")
 const peak=Math.max(...runs.flatMap(r=>r.switches.map(x=>x.first_ms)))
 let run,buttons=[],request,pending=null
 $("startTest").hidden=false
 function draw(){
  const w=canvas.clientWidth,h=canvas.clientHeight,ratio=Math.min(devicePixelRatio||1,2)
  if(!w||!run)return
  if(canvas.width!==Math.round(w*ratio)||canvas.height!==Math.round(h*ratio)){
   canvas.width=Math.round(w*ratio)
   canvas.height=Math.round(h*ratio)
  }
  ctx.setTransform(ratio,0,0,ratio,0,0)
  ctx.clearRect(0,0,w,h)
  const cursor=audio.currentTime||0,step=w/run.wave.length
  ctx.fillStyle="#303a3d"
  ctx.fillRect(run.mute*w/run.duration,0,(run.unmute-run.mute)*w/run.duration,h)
  for(let i=0;i<run.wave.length;i++){
   const a=Math.max(.55,run.wave[i]*.0038*h)
   ctx.fillStyle=i*.01<=cursor?"#ff9055":"#97acaf"
   ctx.fillRect(i*step,h/2-a,Math.max(1,step),a*2)
  }
  let active=-1
  run.switches.forEach((e,i)=>{
   ctx.fillStyle="#fa935d"
   ctx.fillRect(e.offset*w/run.duration,0,1,7)
   if(cursor>=e.offset && cursor-e.offset<.4)active=i
  })
  buttons.forEach((b,i)=>b.setAttribute("aria-current",String(i===active)))
  ctx.fillStyle="#fff"
  ctx.fillRect(Math.min(w-2,cursor*w/run.duration),0,2,h)
  const phase=cursor>=run.start?"发车":cursor>=run.unmute?"恢复声音":cursor>=run.mute?"静音":
     cursor>=run.switches[0].offset?"切换赛道":cursor>=run.loading_ms/1000?"选车":"载入"
  label("sampleMoment",phase+"　"+cursor.toFixed(2)+" / "+run.duration.toFixed(2)+" 秒　·　起声 "+run.onset_ms.toFixed(1)+" 毫秒")
 }
 function tick(){
  cancelAnimationFrame(request)
  draw()
  if(!audio.paused && !audio.ended)request=requestAnimationFrame(tick)
 }
 function listen(second){
  const seek=Math.max(0,Math.min(second,run.duration))
  if(audio.readyState>=1)audio.currentTime=seek
  else pending=seek
  audio.play().catch(()=>draw())
 }
 audio.onloadedmetadata=()=>{
  if(pending!==null){audio.currentTime=pending;pending=null}
  draw()
 }
 function choose(item){
  audio.pause()
  run=item
  pending=null
  audio.src=item.audio
  audio.load()
  $("rawAudio").href=item.audio
  $("keySource").href=item.raw
  label("waitMenu",(item.menu_ms/1000).toFixed(2))
  label("waitFrame",item.freeze_ms.toFixed(1))
  label("waitFirst",item.switches[0].first_ms.toFixed(1))
  label("waitMedian",item.median_ms.toFixed(1))
  label("keyText",item.size.replace(/[()]/g,"").replace(", "," × ")+"　·　12 次 Q / E 切换，单位为毫秒。点按任一格听对应片段。")
  $("keyList").replaceChildren()
  buttons=item.switches.map((e,i)=>{
   const b=element($("keyList"),"button")
   element(b,"small","",pad(i+1)+" "+e.key)
   element(b,"b","",e.first_ms.toFixed(1))
   b.style.setProperty("--ms",100*e.first_ms/peak+"%")
   b.setAttribute("aria-label","第 "+(i+1)+" 次 "+e.key+"，"+e.first_ms.toFixed(1)+" 毫秒，播放声音")
   b.onclick=()=>listen(e.offset-.14)
   return b
  })
  draw()
 }
 canvas.onclick=e=>listen(e.offsetX/canvas.clientWidth*run.duration)
 audio.onplay=()=>{all("video").forEach(v=>v.pause());tick()}
 all("video").forEach(v=>v.addEventListener("play",()=>audio.pause()))
 audio.onpause=tick
 audio.onseeked=draw
 audio.onended=draw
 new ResizeObserver(draw).observe(canvas)
 const priority=[...runs].sort((a,b)=>Number(b.name==="after")-Number(a.name==="after"))
 filters("sourceTabs",priority.map(r=>r.title),t=>choose(priority.find(r=>r.title===t)))
 choose(priority[0])
}
responsePanel(data.response)
