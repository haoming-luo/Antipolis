'use strict'
// A score consists of [drive/steer mask, duration in 20 ms ticks] pairs.
const moveLabels={0:'停顿',1:'前进',2:'倒车',5:'左弯',9:'右弯',6:'倒左',10:'倒右'}
const swaps={0:0,1:1,2:2,5:9,9:5,6:10,10:6}
const stunts=[
 ['蛇形穿梭',[[5,28],[1,24],[9,56],[1,24],[5,28]]],
 ['回旋镖',[[1,40],[5,33],[1,28],[0,36],[2,28],[6,33],[2,40]]],
 ['八字绕桩',[[5,220],[9,220]]],
 ['双弧摆动',[[5,48],[0,32],[10,48],[0,32],[9,48],[0,32],[6,48]]],
 ['三点掉头',[[5,38],[0,36],[10,34],[0,36],[5,38]]],
 ['倒车入库',[[1,55],[0,35],[10,55],[2,40]]],
 ['发夹弯',[[1,48],[9,110],[1,48]]],
 ['螺旋舞步',[[9,152],[1,22],[9,152],[1,22],[9,152]]]
]
const ticks=seq=>seq.reduce((a,b)=>a+b[1],0)
const durationText=seq=>Number((ticks(seq)/50).toFixed(2))+' 秒'
function safeScore(seq){
 if(!Array.isArray(seq)||!seq.length||seq.length>28)return false
 let dir=0,pause=0,changes=0,prev=-1
 for(const pair of seq){
  if(!Array.isArray(pair)||pair.length!==2)return false
  const [m,n]=pair
  if(!Number.isInteger(m)||!(m in moveLabels)||prev===m||!Number.isInteger(n)||n<18||n>500)return false
  prev=m
  if(!m){pause=n;continue}
  if(dir&&dir!==(m&3)){if(pause<32)return false;changes++}
  dir=m&3;pause=0
 }
 return !!dir&&!pause&&changes<=6&&ticks(seq)<=500
}
function normalized(raw){
 const seq=[]
 let dir=0,delay=0
 for(const [m,n] of raw){
  if(!m){delay+=n;continue}
  if(dir&&dir!==(m&3))delay=Math.max(delay,32)
  if(dir&&delay)seq.push([0,Math.max(delay,18)])
  if(seq.at(-1)?.[0]===m)seq.at(-1)[1]+=n
  else seq.push([m,Math.max(18,n)])
  delay=0;dir=m&3
 }
 return seq
}
function readStore(key,fallback){
 try{return JSON.parse(localStorage.getItem('antipolis.'+key))??fallback}catch{return fallback}
}
function saveStore(key,value){
 try{localStorage.setItem('antipolis.'+key,JSON.stringify(value));return true}
 catch{alert('无法保存，请检查手机剩余空间。');return false}
}
let recordings=readStore('clips',[])
recordings=Array.isArray(recordings)?recordings.filter(r=>typeof r?.name==='string'&&safeScore(r.seq)):[]
let recording=null,playingClip=null,lastCar='Blue',resumeClip=null
const recordKey=$('record')
function recordChange(mask){
 if(!recording)return
 const now=performance.now(),r=recording
 const m=(mask&3)?mask:0
 if(r.start===null){
  if(!m)return
  r.start=now;r.last=now;r.mask=m
 }else if(r.mask!==m){
  r.seq.push([r.mask,Math.round((now-r.last)/20)])
  r.last=now;r.mask=m
 }
}
function finishClip(){
 if(!recording)return
 recordChange(0)
 const r=recording
 clearInterval(r.timer);recording=null;recordKey.classList.remove('taking')
 recordKey.textContent='录制'
 syncGear()
 const seq=normalized(r.seq)
 if(!safeScore(seq)){notice(seq.length?'调整后超过 10 秒或换向过多，请分段录制。':'未录到行驶动作');return}
 const clip={name:'驾驶 '+(recordings.reduce((n,c)=>Math.max(n,+c.name.match(/^驾驶 (\d+)$/)?.[1]||0),0)+1),seq}
 if(!saveStore('clips',[clip,...recordings]))return
 recordings.unshift(clip)
 notice('已保存到「剧场」 · '+durationText(seq))
}
recordKey.onclick=()=>{
 if(!canDrive())return
 if(recording){stop();return}
 if(touches.size||keys.size){notice('请先松开方向键');return}
 recording={start:null,seq:[],mask:0}
 recordKey.classList.add('taking');recordKey.textContent='取消'
 syncGear()
 notice('开始驾驶即录制 · 最长 10 秒')
 recording.timer=setInterval(()=>{
  if(!recording||recording.start===null)return
  const elapsed=performance.now()-recording.start
  recordKey.textContent='结束 '+(elapsed/1000).toFixed(1)
  if(elapsed>=10000)stop()
 },100)
}
function profile(id){
 const p=readStore('setup.'+id,null)
 if(!p||![p.f,p.b].every(v=>Number.isFinite(v)&&v>=1&&v<=500)||
    ![p.l,p.r].every(v=>Number.isFinite(v)&&v>=.3&&v<=4))return null
 return p
}
let measuring=null,resumeTune=false,trialIndex=0
const stepsCal={f:'前进',b:'倒车',l:'左转',r:'右转'}
const meanLap=times=>times.reduce((s,n)=>s+n,0)/times.length
function abortMeasure(){
 const m=measuring
 if(!m)return
 measuring=null;clearInterval(m.timer)
 send('stop')
 m.redraw('本次未记录，请等车停稳再测。')
}
function sampleReply(token,id,seconds,message){
 const m=measuring
 if(!m||session!==token||m.id!==id)return
 clearInterval(m.timer);measuring=null
 if(!Number.isFinite(seconds))return m.redraw(message)
 m.accept(seconds)
}
function tune(id){
 dialog('车辆标定')
 const old=profile(id),key='trials.'+id
 const blank=()=>({l:[],r:[],f:null,b:null})
 const cache=readStore(key,null)
 let data=cache&&['l','r'].every(k=>Array.isArray(cache[k])&&cache[k].length<=3&&cache[k].every(t=>Number.isFinite(t)&&t>=1.2&&t<10))?cache:blank()
 let active=Object.keys(stepsCal).find(k=>!result(k))||'f'
 const connected=!!session&&!paired&&id===vehicleId
 const wrap=node('div','','calibrate'),tabs=node('div','','choices'),buttons={}
 const line=node('div','','row calCar'),who=node('strong',connected?'已连接 · '+id:'小车 · '+id)
 const reset=node('button','重新标定')
 line.append(who,reset)
 for(const k in stepsCal){
  const b=node('button',stepsCal[k])
  b.dataset.axis=k;b.onclick=()=>{if(!measuring){active=k;paint()}}
  tabs.append(b);buttons[k]=b
 }
 const work=node('div','','calWork'),help=node('p'),clock=node('div','','calClock')
 const stats=node('div','','calStats'),run=node('button','','primary'),note=node('p','','calNote')
 const footer=node('div','','row calFoot'),undo=node('button'),next=node('button')
 note.setAttribute('role','status');run.id='measure';next.id='saveSetup';undo.id='undoTrial'
 footer.append(undo,next);work.append(clock,stats,help,run,note)
 wrap.append(line,tabs,work,footer);box.append(wrap)
 function result(k){
  if(k==='l'||k==='r')return data[k].length===3?meanLap(data[k])/4:null
  const v=data[k]?.cm/data[k]?.sec
  return Number.isFinite(v)&&v>=1&&v<=500?v:null
 }
 const complete=()=>Object.keys(stepsCal).every(k=>result(k))
 function saveDraft(){saveStore(key,data)}
 function controls(){
  const turning='lr'.includes(active)
  undo.textContent=turning?'撤销上一圈':'重测'
  undo.disabled=!!measuring||!(turning?data[active].length:data[active])
  next.textContent=complete()?'保存标定':'下一项'
  next.disabled=!!measuring||!result(active)
  for(const k in buttons){
   const b=buttons[k];b.disabled=!!measuring;b.setAttribute('aria-pressed',active===k)
   b.textContent=stepsCal[k]+(result(k)?' ✓':'')
  }
  reset.disabled=!!measuring
 }
 function paint(msg=''){
  if(!wrap.isConnected)return
  const turning='lr'.includes(active),sample=data[active],value=result(active)
  reset.hidden=!old&&!data.f&&!data.b&&!data.l.length&&!data.r.length
  reset.textContent='重新标定'
  controls()
  run.classList.remove('testing')
  run.hidden=!!(connected&&(turning?value:sample))
  run.disabled=!radio||paired
  run.textContent=connected?'按住'+stepsCal[active]+(turning?'一圈':' · 松开停车'):paired?'需单车连接':'连接小车'
  stats.replaceChildren()
  help.textContent=turning?'每次只绕一圈。车头再次朝向起始方向时松手，共测 3 次。':'按住直行，最多 2 秒。停车后量同一车轮起点到终点的距离。'
  note.textContent=msg||(!connected&&old?'已有标定，新结果保存前仍有效。':'同一档、同一地面，四周留空。')
  if(turning){
   clock.textContent=value?'平均 '+meanLap(sample).toFixed(2)+' 秒':'第 '+(sample.length+1)+' / 3 圈'
   for(let i=0;i<3;i++)stats.append(node('span',sample[i]?sample[i].toFixed(2)+' 秒':'—',sample[i]?'taken':''))
   if(value){
    help.textContent='已记录三圈。'+(Math.max(...sample)-Math.min(...sample)>.2*meanLap(sample)?'用时相差较大，建议检查后重测。':'可撤销最后一圈再测。')
   }
  }else{
   clock.textContent=sample?sample.sec.toFixed(2)+' 秒':'0.00 秒'
   if(sample){
    const cm=node('input')
    cm.id='distance';cm.inputMode='decimal';cm.type='number';cm.step='any';cm.min='0.1'
    cm.placeholder='距离';cm.setAttribute('aria-label','实测距离（厘米）')
    if(sample.cm)cm.value=sample.cm
    cm.oninput=()=>{
     sample.cm=+cm.value;saveDraft();controls()
     note.textContent=result(active)?'已换算 · '+result(active).toFixed(1)+' cm/s':'请核对距离，单位是厘米。'
    }
    stats.append(cm,node('strong','厘米'))
    help.textContent='输入停车后的实测距离即可。'
    if(value&&!msg)note.textContent='已换算 · '+value.toFixed(1)+' cm/s'
   }else stats.append(node('small',active==='f'?'向前直行':'向后直行'))
  }
 }
 reset.onclick=()=>{
  if(reset.textContent!=='清空本轮？'){reset.textContent='清空本轮？';return}
  data=blank();active='f';saveDraft();paint('原标定保留至新结果保存。')
 }
 undo.onclick=()=>{
  if('lr'.includes(active))data[active].pop()
  else data[active]=null
  saveDraft();paint()
 }
 next.onclick=()=>{
  if(measuring||!result(active))return
  if(!complete()){active=Object.keys(stepsCal).find(k=>!result(k));paint();return}
  const cfg=Object.fromEntries(Object.keys(stepsCal).map(k=>[k,result(k)]))
  if(!saveStore('setup.'+id,cfg)||!saveStore('turn.'+id,(cfg.l+cfg.r)/2))return
  lastCar=id;progress=0;manualQuarter=savedTurn()||previewQuarter;compute();garage()
 }
 if(!connected){run.onclick=()=>{resumeTune=true;$('ble').click()};paint();return}
 run.oncontextmenu=e=>e.preventDefault()
 run.onpointerdown=e=>{
  if(measuring||e.button!==0||!panel.open||!wrap.isConnected||run.hidden||locked||manual||paired||
     !session||id!==vehicleId||document.hidden||recording||playingClip||auto||show)return
  e.preventDefault();run.setPointerCapture(e.pointerId)
  const turning='lr'.includes(active)
  const m={id:active+':'+(++trialIndex),pointer:e.pointerId,start:performance.now(),redraw:paint,
   accept(sec){
    if(!wrap.isConnected||!panel.open||id!==vehicleId)return
    if(turning)data[active].push(sec)
    else data[active]={sec,cm:null}
    saveDraft();paint(turning?'本圈 '+sec.toFixed(2)+' 秒 · 等车停稳后继续。':'请量取实际距离。')
   }}
  measuring=m;controls()
  run.classList.add('testing');run.textContent=turning?'车头回正时松手':'松开停车'
  note.textContent=turning?'一圈后松手 · 最长 10 秒':'提前松手也能计时'
  send('measure',m.id)
  m.timer=setInterval(()=>{
   if(measuring!==m)return
   const now=performance.now(),t=(now-m.start)/1000
   if(!panel.open||!wrap.isConnected||document.hidden||t>(turning?11.5:3.5)||now-(m.last??m.start)>200)return abortMeasure()
   m.last=now
   if(m.pending)return
   clock.textContent=Math.min(t,turning?10:2).toFixed(2)+' 秒'
   send('pulse',m.id)
  },60)
 }
 run.onpointerup=e=>{
  if(measuring?.pointer!==e.pointerId||measuring.pending)return
  measuring.pending=true;send('finish',measuring.id)
  run.textContent='等待停车确认…'
 }
 run.onpointercancel=e=>{if(measuring?.pointer===e.pointerId)abortMeasure()}
 run.onlostpointercapture=e=>{if(measuring?.pointer===e.pointerId&&!measuring.pending)abortMeasure()}
 run.onpointermove=e=>{
  if(measuring?.pointer!==e.pointerId)return
  const r=run.getBoundingClientRect()
  if(e.clientX<r.left||e.clientX>r.right||e.clientY<r.top||e.clientY>r.bottom)abortMeasure()
 }
 paint()
}
function garage(){
 if(locked)return
 if(manual)mode(false)
 dialog('剧场')
 const top=node('div','','row studioTop')
 const add=node('button','＋ 编动作'),setup=node('button','车辆标定')
 add.id='compose';setup.id='tune'
 add.onclick=()=>editor({name:'新动作',seq:[[1,40],[5,45],[1,40]]})
 setup.onclick=()=>paired?pickSingle('标定'):tune(session?vehicleId:lastCar)
 const program=node('button','双车节目')
 program.id='duo'
 program.prepend(document.createRange().createContextualFragment(icon('duet')))
 program.append(node('small','双翼 · 追浪 · 环舞'))
 program.onclick=openDuo
 top.append(add,setup);box.append(top,program)
 const grid=node('div','','clips')
 const items=stunts.map(([name,seq])=>({name,seq}))
 for(const clip of [...recordings,...items]){
  const b=node('button'),line=node('canvas'),title=node('strong',clip.name)
  line.setAttribute('aria-hidden','true')
  b.append(line,title,node('small',durationText(clip.seq)+(items.includes(clip)?'':' · 自制')))
  b.onclick=()=>openClip(clip);grid.append(b)
  const track=traceClip(clip.seq,profile(session&&!paired?vehicleId:lastCar))
  requestAnimationFrame(()=>{if(line.isConnected)drawClip(line,[track],null)})
 }
 box.append(grid)
}
$('garage').onclick=garage
function editor(clip){
 dialog('编动作')
 const name=node('input');name.maxLength=18;name.value=clip.name;name.placeholder='动作名称'
 const seq=clip.seq.map(x=>x.slice())
 const steps=node('div','','steps'),add=node('button','＋ 加一步','fresh'),info=node('p'),save=node('button','保存并预演','primary')
 save.id='saveClip'
 box.append(name,steps,add,info,save)
 function validate(){
  const adjusted=normalized(seq)
  const valid=safeScore(adjusted)&&name.value.trim()&&seq.every(([m,n])=>Number.isInteger(n)&&n>=18&&n<=500)&&seq[0]?.[0]&&seq.at(-1)?.[0]
  save.disabled=!valid
  info.textContent=valid?'共 '+durationText(adjusted)+' · 换向会自动加停顿':'请填写名称，每步至少 0.36 秒，总长不超过 10 秒，最多换向 6 次。首尾请选行驶动作。'
  add.disabled=seq.length>=24
 }
 function render(){
  steps.replaceChildren()
  seq.forEach((step,i)=>{
   const row=node('div','','row'),select=node('select'),time=node('input'),del=node('button','×')
   for(const [k,v] of Object.entries(moveLabels))select.add(new Option(v,k))
   select.value=step[0];select.onchange=()=>{step[0]=+select.value;validate()}
   time.type='number';time.inputMode='decimal';time.step='.02';time.min='.36';time.max=10
   time.value=step[1]/50;time.oninput=()=>{step[1]=Math.round(+time.value*50);validate()}
   del.setAttribute('aria-label','删除第 '+(i+1)+' 步')
   del.onclick=()=>{seq.splice(i,1);render()}
   row.append(node('small',String(i+1)),select,time,node('small','秒'),del);steps.append(row)
  })
  validate()
 }
 name.oninput=validate;add.onclick=()=>{seq.push([1,30]);render();steps.lastChild.scrollIntoView({block:'nearest'})}
 save.onclick=()=>{
  const next={name:name.value.trim(),seq:normalized(seq)}
  const list=[next,...recordings.filter(r=>r!==clip)]
  if(save.disabled||!saveStore('clips',list))return
  recordings=list;openClip(next)
 }
 render()
}
function traceClip(seq,p,offset=0){
 let x=offset,y=0,h=-Math.PI/2
 const points=[[x,y,h,0]]
 for(const [m,n] of seq){
  const sign=m&2?-1:m&1?1:0
  const steer=m&4?-1:m&8?1:0
  const ratio=p?p.b/p.f:1
  const q=p?(steer<0?p.l:p.r):previewQuarter
  const d=sign*(p?.f||50)*(sign<0?ratio:1)/50
  const da=sign*steer*Math.PI/(100*q)*(sign<0?ratio:1)
  for(let i=0;i<n;i++){
   x+=d*Math.cos(h+da/2);y+=d*Math.sin(h+da/2);h+=da
   points.push([x,y,h,m])
  }
 }
 return points
}
function drawClip(c,tracks,frame){
 const g=c.getContext('2d'),w=c.clientWidth,h=c.clientHeight,r=devicePixelRatio||1
 if(!w||!h)return
 if(c.width!==Math.round(w*r)||c.height!==Math.round(h*r)){c.width=Math.round(w*r);c.height=Math.round(h*r)}
 g.setTransform(r,0,0,r,0,0);g.clearRect(0,0,w,h)
 const pts=tracks.flat(),xs=pts.map(p=>p[0]),ys=pts.map(p=>p[1])
 const l=Math.min(...xs),u=Math.min(...ys),dx=Math.max(...xs)-l,dy=Math.max(...ys)-u
 const mini=c.className!=='stage',margin=mini?10:20
 const scale=Math.min((w-2*margin)/(dx||1),(h-2*margin)/(dy||1))
 const loc=([x,y])=>[(x-l-dx/2)*scale+w/2,(y-u-dy/2)*scale+h/2]
 g.lineCap=g.lineJoin='round'
 tracks.forEach((ps,k)=>{
  const color=k?'#ed641a':'#2659ea'
  function strokeTo(count,col){
   g.beginPath();g.strokeStyle=col;g.lineWidth=mini?3:3.5
   for(let i=0;i<=count;i++)g.lineTo(...loc(ps[i]))
   g.stroke()
  }
  const i=Math.min(ps.length-1,frame??0)
  strokeTo(ps.length-1,frame===null?color:color+'40')
  if(frame!==null)strokeTo(i,color)
  g.save();g.translate(...loc(ps[i]));g.rotate(ps[i][2]);g.fillStyle=mini?'#ed641a':color;g.strokeStyle='white';g.lineWidth=1.6
  if(mini)g.scale(.72,.72)
  g.beginPath();g.moveTo(10,0);g.lineTo(-7,-7);g.lineTo(-4,0);g.lineTo(-7,7);g.closePath();g.fill();g.stroke();g.restore()
 })
}
function arranged(seq,style){
 const mirror=seq.map(([m,n])=>[swaps[m],n])
 if(!style)return [seq]
 if(style===1)return [seq,mirror]
 if(style===2)return [seq,[[0,40],...mirror]]
 return [seq,[[0,ticks(seq)+32],...mirror]]
}
function openClip(clip,initial=paired?1:0){
 dialog(clip.name)
 const top=node('div','','row studioTop'),back=node('button','‹ 剧场'),edit=node('button','编辑'),remove=node('button','删除')
 const canvas=node('canvas','','stage'),choices=node('div','','choices')
 const status=node('div','','row'),now=node('strong'),time=node('small')
 const tip=node('p'),actions=node('div','','row'),demo=node('button','预演'),run=node('button','','primary')
 run.id='clipHold';demo.id='tryClip'
 top.append(back,edit,remove);status.append(now,time);actions.append(demo,run)
 back.onclick=garage;edit.onclick=()=>editor(clip)
 remove.hidden=!recordings.includes(clip)
 remove.onclick=()=>{
  if(remove.textContent!=='确认删除'){remove.textContent='确认删除';return}
  const list=recordings.filter(r=>r!==clip)
  if(saveStore('clips',list)){recordings=list;garage()}
 }
 const sheet=node('div','','sheet')
 sheet.append(top,canvas,status,choices,tip,actions);box.append(sheet)
 let style=initial,seqs,tracks,duration
 const options=['单车','镜像','错拍','接力'].map((s,i)=>{
  const b=node('button',s);b.onclick=()=>{if(!playingClip){style=i;preview()}}
  choices.append(b);return b
 })
 function preview(){
  options.forEach((b,i)=>b.setAttribute('aria-pressed',i===style))
  seqs=arranged(clip.seq,style)
  const ids=style?['Blue','Amber']:[session&&!paired?vehicleId:lastCar]
  const profiles=ids.map(id=>profile(id))
  tracks=seqs.map((s,k)=>traceClip(s,profiles[k],style?(k?60:-60):0))
  duration=Math.max(...seqs.map(ticks))
  const eligible=seqs.every(safeScore)
  const match=!!session&&paired===!!style
  now.textContent=['单车','同时反向转弯','橙车晚 0.8 秒','蓝车停后橙车出发'][style]
  time.textContent=(duration/50).toFixed(2)+' 秒'
  const risk=clip.seq.some(([m])=>m&2)?'含倒车，前后留空。':''
  tip.textContent=!eligible?'超过 10 秒，请缩短动作后再运行。':
    risk+(profiles.every(Boolean)?'按标定估算。':'按示例参数预演，建议先标定。')+
    (style?'蓝 Blue 在左，橙 Amber 在右。两车分区，避免相撞。':'仅回放指令，无定位。')
  run.textContent=match?'按住行驶 · 松开停车':session?(style?'切换到双车':'选择单车'):style?'连接双车':'连接小车'
  run.disabled=!eligible||!radio
  drawClip(canvas,tracks,null)
 }
 const resize=new ResizeObserver(()=>{if(!canvas.isConnected)resize.disconnect();else if(!playingClip)drawClip(canvas,tracks,null)})
 preview();resize.observe(canvas)
 function start(pointer=null){
  if(playingClip||manual||locked||document.hidden||!panel.open)return
  const live=pointer!==null
  const started=performance.now()
  const s={pointer,started,last:started,live,finish(){
   clearInterval(s.timer)
   resize.unobserve(canvas)
   if(!canvas.isConnected)return
   for(const b of [...options,back,remove,edit,demo])b.disabled=false
   demo.textContent='预演';preview();resize.observe(canvas)
  }}
  playingClip=s
  for(const b of [...options,back,remove,edit])b.disabled=true
  if(live){
   demo.disabled=true;run.textContent='松开停车'
   send('playback',seqs.map(seq=>seq.map(r=>r.join(':')).join(',')).join('|'))
  }else{demo.textContent='停止';run.disabled=true}
  function paint(){
   const t=performance.now(),i=Math.floor((t-started)/20)
   if(playingClip!==s)return
   if(!panel.open||!canvas.isConnected||document.hidden||i>=duration||live&&(!session||paired!==!!style||t-s.last>145))return stop()
   s.last=t
   if(live)send('keep')
   drawClip(canvas,tracks,i)
   now.textContent=tracks.map(ps=>moveLabels[ps[i+1]?.[3]||0]).join(' / ')
   time.textContent=((duration-i)/50).toFixed(1)+' 秒'
  }
  s.timer=setInterval(paint,50);paint()
 }
 demo.onclick=()=>playingClip?stop():start()
 run.oncontextmenu=e=>e.preventDefault()
 run.onpointerdown=e=>{
  if(e.button||playingClip||run.disabled||!session||paired!==!!style||!seqs.every(safeScore))return
  e.preventDefault();run.setPointerCapture(e.pointerId);start(e.pointerId)
 }
 run.onpointerup=run.onpointercancel=run.onlostpointercapture=e=>{if(playingClip?.pointer===e.pointerId)stop()}
 run.onpointermove=e=>{
  const b=run.getBoundingClientRect()
  if(playingClip?.pointer===e.pointerId&&(e.clientX<b.left||e.clientX>b.right||e.clientY<b.top||e.clientY>b.bottom))stop()
 }
 run.onclick=()=>{
  if(!panel.open||!canvas.isConnected||playingClip||session&&paired===!!style)return
  resumeClip={clip,style}
  if(session){if(style)switchCars('both');else pickSingle('回放');return}
  if(style){dialog('连接双车');pairList('正在查找…',[],true);send('scan')}
  else $('ble').click()
 }
}
