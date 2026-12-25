const fs=require('fs'),assert=require('node:assert/strict')
const code=fs.readFileSync(__dirname+'/App/Resources/index.html','utf8')
const native=fs.readFileSync(__dirname+'/App/CarCommand.swift','utf8')
const sequences=[...code.matchAll(/seconds:(\d+),title:'[^']+',caption:'[^']+',tracks:\['([^']+)','([^']+)'\]/g)]
assert.equal(sequences.length,3)
for(const [,seconds,a,b] of sequences){
 assert(native.includes(seconds+': ["'+a+'", "'+b+'"]'))
 for(const track of [a,b]){
  const notes=track.split(' ')
  assert(notes.every(n=>/^[FLRflr-]\d+$/.test(n)))
  assert.equal(notes.reduce((s,n)=>s+Number(n.slice(1)),0),seconds*10)
 }
}
const snippet=(from,to)=>code.slice(code.indexOf(from),code.indexOf(to,code.indexOf(from)))
const suite=[
 ['默认',null],['直线',[[20,50],[315,250]]],['直角',[[40,345],[40,60],[320,60]]],
 ['S弯',[[46,340],[300,340],[300,210],[50,210],[50,60],[300,60]]],
 ['环形',Array.from({length:17},(_,i)=>[180+140*Math.cos(i*Math.PI/8),210+140*Math.sin(i*Math.PI/8)])],
 ['发卡',[[30,30],[295,30],[293,87],[60,87],[60,320]]],
 ['折线',[[30,75],[150,50],[270,200],[190,325],[50,300]]],
 ['急弯',[[30,150],[320,150],[30,155]]]
]
const check=new Function('suite','assert',snippet('const sample=', 'let path=')+
 'let path,runPath,anchors,length,gesture=null,previewQuarter=1.1;function savedTurn(){}function update(){}function draw(){}'+snippet('function compute()', 'function update()')+
 snippet('function simplify(', 'function remember(')+
 snippet('function atDistance(', "$('road').onclick")+
 `
 suite.push(['八字',eight()])
 assert.deepEqual(joinInk([[20,20],[160,20],[160,200]],[[80,21],[80,160]]),
   [[20,20],[160,20],[160,200],[160,20],[80,20],[80,160]])
 assert.deepEqual(joinInk(zigzag.slice(0,3),zigzag.slice(2)),zigzag)
 assert.deepEqual(drawnFork(tee.slice(0,2),tee.slice(2)),tee)
 assert.deepEqual(drawnFork([],tee),tee)
 assert.equal(drawnFork(tee.slice(0,2),[[177,86],[145,162],[180,320]]),null)
 assert.equal(drawnFork(tee.slice(0,2),[[177,170],[180,320]]),null)
 assert.equal(fork([[45,85],[315,85],[180,85],[100,85]]),null)
 let tests=0
 for(const rotation of [0,.3,1.57,2.1,3.14,4.71])for(const mirror of [-1,1])for(const q of [.65,.95,1,1.1,1.35]){
   const rot=([x,y])=>[x*Math.cos(rotation)-mirror*y*Math.sin(rotation),x*Math.sin(rotation)+mirror*y*Math.cos(rotation)]
   path=tee.map(rot);compute()
   const p=recommend(q),dir=mirror>0?9:5
   assert(runnable(p))
   const [out,,back,,turn,tail]=p.score.split(',').map(r=>Number(r.split(':')[1]))
   assert.equal((out+back+turn+tail+64)*20,p.ms)
   assert.deepEqual(p.masks.filter((m,i)=>m!==p.masks[i-1]),[1,0,2,0,dir,1])
   assert.equal(p.masks.filter(m=>!m).length,64)
   assert(dist(p.points[out],path[1])<2)
   assert(dist(p.points.at(-1),path.at(-1))<10)
   assert.equal(p.angles[out],p.angles[out+back+64])
   assert.equal(makePlan(2,q),null)
   tests++
 }
 path=[[45,85],[315,85],[75,85],[75,330]];compute()
 assert.equal(recommend(1.1),null)
 console.log(tests,'rotated / mirrored / calibrated shuttle plans PASS')
 let count=0,worst=0
 for(const h of [135,195,265])for(const angle of [0,.87,2.4])for(const mirror of [-1,1]){
   const base=[[35,55],[108,55+h],[180,65],[253,50+h],[325,52]]
   for(const radius of [0,12]){
    const inset=(v,p)=>v.map((a,k)=>a+(p[k]-a)*radius/dist(v,p))
    path=base.flatMap((v,i)=>!radius||i===0||i===4?[v]:[inset(v,base[i-1]),[v[0],v[1]+(i%2?-3:3)],inset(v,base[i+1])])
     .map(([x,y])=>[x*Math.cos(angle)-mirror*y*Math.sin(angle),x*Math.sin(angle)+mirror*y*Math.cos(angle)])
    compute()
    const p=practice
    assert(runnable(p),'W '+[h,angle,mirror,radius])
    assert.equal(reverseMarks(p).length,2)
    assert.deepEqual(p.masks.map(m=>m&3).filter((m,i)=>m!==(p.masks[i-1]&3)),[1,0,2,0,1,0,2])
    assert.equal(p.masks.filter(x=>x===0).length,96)
    assert.equal(p.masks.length,500)
    assert.deepEqual(p.score.split(',').flatMap(r=>{const [m,n]=r.split(':').map(Number);return Array(n).fill(m)}),p.masks)
    assert.equal(makePlan(1,1.1)?.peak<.075,false)
    worst=Math.max(worst,p.peak);count++
   }
 }
 console.log(count,'W variants PASS, max deviation',worst.toFixed(4))
 for(path of [sample,tee,zigzag,[[35,90],[175,300],[295,90]],[[15,80],[295,350]],eight()]){
  compute()
  for(const cfg of [{f:60,b:60,l:1.1,r:1.1},{f:65,b:43,l:1.25,r:1.05}]){
   const p=basePlan(10,(cfg.l+cfg.r)/2,cfg)
   assert(runnable(p))
   let [x,y]=path[0],heading=p.yaw,cm=0
   p.masks.forEach((m,i)=>{
    const d=m===0?0:m&2?-cfg.b/50:cfg.f/50
    const a=d/cfg.f*Math.PI/2*(m&4?-1/cfg.l:m&8?1/cfg.r:0)
    cm+=Math.abs(d)
    for(let j=0;j<16;j++){
     const ds=d*50*p.ds/cfg.f/16
     x+=ds*Math.cos(heading+a/32);y+=ds*Math.sin(heading+a/32);heading+=a/16
    }
    assert(dist([x,y],p.points[i+1])<.01)
   })
   assert(Math.abs(cm-p.cm)<.0001)
  }
 }
 console.log('Calibrated kinematics PASS (12)')
 suite.push(['V',[[25,85],[140,335],[260,80]]],['回折',[[30,90],[290,100],[50,220],[300,330]]],['W',zigzag])
 for(const [name,route] of suite){
  path=route||sample;compute()
  if(name==='八字'){
   const mid=(runPath.length-1)/2
   const area=ps=>ps.slice(1).reduce((s,[x,y],i)=>s+ps[i][0]*y-ps[i][1]*x,0)/2
   assert(dist(runPath[0],runPath.at(-1))<1e-6)
   assert(dist(runPath[0],runPath[mid])<1e-6)
   assert(area(runPath.slice(0,mid+1)) < -19000 && area(runPath.slice(mid)) > 19000)
  }
  assert.equal(makePlan(0,1),null)
  assert.equal(makePlan(5,0),null)
  const p=recommend(1)
  const expected=name!=='发卡'
  assert.equal(runnable(p),expected,name)
  if(expected)assert(p.peak<.04,name)
  console.log(name,p.ms+'ms','平均 '+(100*p.mean).toFixed(2)+'%','最大 '+(100*p.peak).toFixed(2)+'%',runnable(p)?'OK':'拒绝')
  for(const q of [.3,.66,1,1.25,2,4]){
   const plan=makePlan(7.7,q)
   assert.equal(plan.points.length,plan.masks.length+1)
   const dt=plan.ms/plan.masks.length/1000
   let last=0,x=path[0][0],y=path[0][1],a=plan.yaw
   for(let i=0;i<plan.masks.length;i++){
    const m=plan.masks[i]
    assert([0,1,2,5,6,9,10].includes(m))
    if(i&&m!==plan.masks[i-1]){
     assert((i-last)*dt>=.24-1e-8)
     last=i
    }
    // Independently integrate the command stream at a smaller time step.
    const sign=!m?0:m&2?-1:1
    const da=sign*(m&4?-1:m&8?1:0)*dt*Math.PI/(2*q*32)
    const ds=sign*(plan.ds||length/plan.masks.length)/32
    for(let j=0;j<32;j++){x+=ds*Math.cos(a+da/2);y+=ds*Math.sin(a+da/2);a+=da}
    assert(dist([x,y],plan.points[i+1])<.01,name)
   }
   assert((plan.masks.length-last)*dt>=.24-1e-8)
  }
 }
 `)
check(suite,assert)
