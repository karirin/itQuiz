// Keep the stones in the same scrolling layer as the tiles. Only the
// perspective near the horizon depends on the current viewport.
function mountHillTrail(map){
 const find=selector=>map.querySelector(selector)
 const trail=find('.pathScroll'),steps=find('.tiles')
 const bosses=new Set(steps.querySelectorAll('.bossParty'))
 const road=find(".hillRoad"),pebbles=find(".pebbles"),bend=find(".distantBend")
 const stonePool=Array.from({length:70},()=>{
   const el=document.createElementNS("http://www.w3.org/2000/svg","use")
   el.setAttribute("href","#hill-stone")
   pebbles.append(el)
   return el
 })
 // The reversed list can start with empty rows above the final boss.
 const topStep=Array.from(steps.children).findIndex(tile=>!tile.classList.contains("bossSpace"))
 let roadFrame=0
 const saturate=v=>Math.min(1,Math.max(0,v))
 const smoothStep=v=>{const t=saturate(v);return t*t*(3-2*t)}
 function paintRoad(){
   if(!map.isConnected||!steps.lastElementChild)return
   const board=map.getBoundingClientRect()
   if(!board.width)return
   const unit=board.width/390
   const bounds=steps.getBoundingClientRect()
   const contentHeight=bounds.height/unit
   const stride=(contentHeight-13.1*3.9)/steps.childElementCount
   const height=board.height/unit
   const origin=(bounds.top-board.top)/unit
   road.style.height=bounds.height+'px'
   road.setAttribute('viewBox','0 0 390 '+contentHeight)
   const base=contentHeight-5.4*3.9-stride/2
   const firstY=origin+base
   const last=steps.childElementCount-1
   const horizon=height*.30
   const foot=(trail.getBoundingClientRect().bottom-board.top)/unit
   function project(k){
     const local=base-stride*k
     const y=origin+local-horizon+253.2
     const d=Math.max(0,322-y)
     const depth=Math.exp(-d/68.8)
     const shift=30.03*Math.cos(Math.PI*k)
     const turn=Math.exp(-Math.pow(d/140,2))
     const towardMill=278+8*Math.sin(d/45)
     const x=towardMill+(195+shift-towardMill)*turn
     return {x,y:d>0?horizon+68.8*depth-origin:local,depth,flat:y}
   }
   Array.from(steps.children).forEach((tile,j)=>{
     const k=last-j,q=project(k)
     if(bosses.has(tile)){
       // Anchor the bottom of the disk (top -6cqw, half-height 4.25cqw).
       const anchor=-1.75*Math.min(3.9,4.4/unit)
       const distance=origin+base-stride*k+anchor-height*.312
       const approach=smoothStep(1-distance/(2.35*stride))
       const along=smoothStep(-distance/(4*stride))
       const scale=(1-.46*approach)*Math.pow(.143,along)
       const right=13*approach+123*along
       // Spread the fade over the scroll past the horizon, ending at 66% width.
       const rowsPast=-distance/stride
       tile.style.opacity=String(1-smoothStep((rowsPast-.55)/1.2))
       const lift=Math.max(0,-distance)
       tile.style.transformOrigin='50% calc(50% + '+anchor*unit+'px)'
       tile.style.transform=approach?'translate('+right*unit+'px,'+lift*unit+'px) scale('+scale+')':''
       tile.style.pointerEvents=approach>.85?'none':''
       tile.querySelector('.flag').style.opacity=String(1-smoothStep(approach/.9))
       return
     }
     const fading=smoothStep((q.flat-254)/51)
     const size=.43+.57*smoothStep((q.flat-245)/78)
     const dx=q.x-(195+(k%2?-30.03:30.03))
     const dy=origin+q.y-q.flat-horizon+253.2
     tile.style.transformOrigin=(k%2?"42.3%":"57.7%")+" 50%"
     tile.style.transform=q.flat<323&&q.flat>249?"translate("+dx*unit+"px,"+dy*unit+"px) scale("+size+")":""
     tile.style.opacity=fading<1?String(fading):""
     tile.style.pointerEvents=fading<.3?"none":""
   })
   const start=Math.max(0,(firstY-foot)/stride),end=Math.min(last-topStep,(firstY-horizon+233.2)/stride)
   let used=0
   for(let i=Math.ceil(start*6);i<end*6&&used<stonePool.length;i++){
     const k=i/6,q=project(k)
     const edge=1-smoothStep((origin+q.y-foot+32)/32)
     const fade=smoothStep((q.flat-25)/106)
     const distant=1-smoothStep((q.flat-245)/40)
     if(i%6===0&&distant===0)continue
     const size=.12+.88*Math.pow(q.depth,.55)
     const oblong=.66+.34*Math.sqrt(q.depth)
     const item=stonePool[used++]
     item.setAttribute("transform","translate("+q.x+" "+q.y+") scale("+size+" "+size*oblong+")")
     item.setAttribute("opacity",edge*fade*(i%6===0?distant:1))
   }
   for(let j=used;j<stonePool.length;j++)stonePool[j].setAttribute("opacity","0")
   const near=[],far=[]
   for(let k=Math.max(0,(firstY-horizon-59.8)/stride);k<=end;k+=.035){
     const q=project(k)
     const width=5.6*Math.pow(q.depth,.6)*smoothStep((313-q.flat)/45)*smoothStep((q.flat-22)/118)
     near.push([q.x-width,q.y]);far.push([q.x+width,q.y])
   }
   bend.setAttribute("d",near.length>1?"M"+near.concat(far.reverse()).map(a=>a.join(" ")).join("L")+"Z":"")
 }
 function scroll(){
   if(!roadFrame)roadFrame=requestAnimationFrame(()=>{roadFrame=0;paintRoad()})
 }
 trail.addEventListener('scroll',scroll,{passive:true})
 paintRoad()
 return {paint:paintRoad,dispose(){
   cancelAnimationFrame(roadFrame)
   trail.removeEventListener('scroll',scroll)
 }}
}

// Match HomeBackgroundTheme.at in local time, including the limited events.
function windmillTheme(date){
 const month=date.getMonth()+1,day=date.getDate()
 if(month===1&&day<=7)return 'newYear'
 if(month===8&&day>=3&&day<=23)return 'summerFestival'
 if(month===10&&day>=11)return 'halloween'
 if(month===12&&day>=8&&day<=28)return 'christmas'
 return ['winter','spring','summer','autumn'][Math.floor(month%12/3)]
}

const hillHours=[5,10,16,19,24]
function hillTime(date){
 return ['night','morning','day','evening','night'][hillHours.findIndex(hour=>hour>date.getHours())]
}
function hillConditions(date){
 const preview=window.courseScenery
 return {theme:preview?.theme||windmillTheme(date),time:preview?.time||hillTime(date)}
}
function landscapeArt(base,theme,time){
 if(base==='forest'&&theme==='summer')return time==='day'?'forest.jpeg':'forest-'+time+'.jpeg'
 return base+'-'+theme+'-'+time+'.jpeg'
}
function areaArtwork(base,date=new Date()){
 const {theme,time}=hillConditions(date)
 return landscapeArt(window.courseScenery?.base||base,theme,time)
}
function windmillArtwork(date=new Date()){
 return areaArtwork('windmill',date)
}

const hillMotionPreference=matchMedia('(prefers-reduced-motion: reduce)')
const animatedHillThemes=new Set(['christmas','spring','summerFestival'])
const shelteredLandscapes=new Set(['library','workshop','kingdom','mine'])

// Stable positions and a shared clock keep the scenery continuous across quiz redraws.
const hillDots=(()=>{
  let seed=47
  const rand=()=>((seed=seed*16807%2147483647)/2147483647)
  return Array.from({length:175},()=>[rand(),rand(),rand(),rand()])
})()

function animateHill(canvas,theme){
  const {landscape,time}=canvas.parentElement.dataset
  const dusk=time==='evening'||time==='night'
  if(theme!=='spring'&&shelteredLandscapes.has(landscape))return
  if(theme==='summerFestival'&&!dusk)return
  const c=canvas.getContext('2d')
  if(!c)return
  const {sin,cos,PI,exp}=Math,tau=PI*2,dots=hillDots
  // Match the 390 x 844 artwork, with a bounded backing store on large displays.
  const scale=Math.min(1.5,window.devicePixelRatio||1)
  canvas.width=Math.round(390*scale)
  canvas.height=Math.round(844*scale)
  c.scale(canvas.width/390,canvas.height/844)
  function oval(x,y,w,h,color,a=1,r=0){
    c.globalAlpha=a;c.fillStyle=color;c.beginPath();c.ellipse(x,y,w,h,r,0,tau);c.fill()
  }
  function glow(x,y,r,color,a){
    const g=c.createRadialGradient(x,y,0,x,y,r)
    g.addColorStop(0,color);g.addColorStop(1,color+'00');oval(x,y,r,r,g,a)
  }
  function fireworks(x,y,d,col,R){
    if(d<.45){for(let i=0;i<15;i++)oval(x,y+360*(.45-d)+i*2,1,3,col,1-i/15);return}
    const u=d-.45
    if(u>2.3)return
    glow(x,y,55,col,.75*exp(-u*5))
    for(let i=0;i<48;i++){
      const b=i*2.4,l=R*(.42+.58*dots[i][0])
      for(let j=0;j<7;j++){
        const v=Math.max(0,u-j*.026),r=l*(1-exp(-v*3))
        oval(x+cos(b)*r,y+sin(b)*r+14*v*v,1.25-j*.12,1.35,j?col:'#fff9d4',(1-u/2.3)*(1-j/7))
    }}
  }
  function draw(t){
    c.clearRect(0,0,390,844)
    c.globalCompositeOperation='lighter'
    if(theme==='spring'){
      for(let i=0;i<5;i++){
        c.fillStyle='#fff7c1';c.globalAlpha=.075+.035*sin(t+i);c.beginPath()
        const x=220+i*47+18*sin(t*.6+i)
        c.moveTo(x,0);c.lineTo(x-340,475);c.lineTo(x-270,475);c.fill()
      }
    }else if(theme==='summerFestival'&&landscape==='windmill'){
      fireworks(176,66,t%16,'#ffac55',40)
      fireworks(139,90,(t+8)%16,'#ff74cb',28)
    }else if(theme==='summerFestival'&&landscape==='skyCastle'){
      fireworks(177,49,t%12,'#9ceaff',32)
    }
    if(landscape==='windmill') for(let i=0;i<32;i++){
      const x=48+dots[i][1]*115,y=235+dots[i][0]*22
      oval(x+3*sin(t*2+i),y,2+4*dots[i][3],.65,'#ffefba',.33+.32*sin(i+t*3))
    }
    c.globalCompositeOperation='source-over'
    dots.forEach(([a,b,d,e],i)=>{
      if(theme==='christmas'&&i<74){
        const x=(a*490+34*sin(t*.85+6*b)+13*sin(t*1.7+d*9))-50,y=(b*870+t*(21+55*d))%870-12
        const r=.55+3.3*d**5
        if(r>2.5)glow(x,y,r*2.6,'#ffffff',.42)
        oval(x,y,r,r,'white',.48+.4*e)
      }else if(theme==='spring'&&i<56){
        const x=(a*610+t*(27+52*d)+39*sin(t*1.3+b*6))%610-100,y=(b*900+t*(32+34*d)+24*cos(t*1.8+a*6))%900-30
        c.save();c.translate(x,y);c.rotate(t*2+e*9);c.scale((.3+d)*(.25+.75*Math.abs(cos(t*2+i))),.3+d)
        c.fillStyle=i%2?'#ffb4d2':'#ffe6ef';c.globalAlpha=.96;c.beginPath();c.moveTo(0,7);c.bezierCurveTo(-10,-1,-3,-10,0,-5);c.bezierCurveTo(4,-10,7,1,0,7);c.fill();c.restore()
      }else if(theme==='summerFestival'&&i<22){
        const x=195+205*sin(a*tau+.21*t)+17*sin(t+i),y=280+470*b+31*cos(t*.72+i)
        const p=(.5+.5*sin(t*(1+d)+i))**2
        glow(x,y,6+11*d,'#edff62',p*.7);oval(x,y,1.9,1.9,'#ffffb2',p)
      }
    })
    if(theme==='spring'){
      const leg=Math.floor(t/10),u=Math.min(1,(t%10)/7)
      const p=u*u*(3-2*u),q=leg%2?1-p:p,lift=sin(PI*p)
      const x=21+345*q,y=278+35*q-lift*(71+18*sin(tau*p+leg%2*PI)+6*sin(t*3))
      const flying=Math.min(1,8*lift),w=2.2+.65*cos(t*2)+flying*(1+5*Math.abs(sin(t*9)))
      c.save();c.translate(x,y);c.rotate((leg%2?-1:1)*.32*lift)
      oval(0,2,1.3,5.5,'#55335c')
      for(const s of [-1,1]){
        oval(s*w,0,w,5,'#664195',.96,s*-.7);oval(s*w,0,w*.8,4,'#ffdc70',1,s*-.7)
        oval(s*w*.63,6,w*.6,3.5,'#ffab45')
      }
      c.restore()
    }
  }

  let last=-Infinity
  function frame(now){
    if(!canvas.isConnected)return
    if(!document.hidden && now-last>=1000/30-1){
      draw(hillMotionPreference.matches?1.15:now/1000)
      last=now
    }
    if(!hillMotionPreference.matches)requestAnimationFrame(frame)
  }
  frame(performance.now())
}

function refreshWindmillWeather(date=new Date()){
 const {theme,time}=hillConditions(date)
 for(const layer of document.querySelectorAll('.windmillWeather,.seasonWeather')){
   const base=window.courseScenery?.base||layer.dataset.base
   const art=landscapeArt(base,theme,time)
   const previousTheme=layer.dataset.theme,previousArt=layer.dataset.art
   if(previousTheme===theme&&layer.dataset.time===time&&layer.dataset.art===art)continue
   layer.className=base==='windmill'?'windmillWeather':'seasonWeather'
   const changedBase=layer.dataset.landscape!==base
   Object.assign(layer.dataset,{theme,time,art,landscape:base})
   const battle=layer.closest('.scene')
   if(previousTheme&&previousArt!==art){
     const photo='url('+art+')'
     if(battle)battle.style.setProperty('--field',photo)
     else if(document.documentElement.classList.contains('homeCourse'))document.body.style.setProperty('--hills',photo)
     else if(document.documentElement.classList.contains('nativePath'))layer.dispatchEvent(new CustomEvent('hillArtworkChanged',{bubbles:true,detail:art}))
     else layer.closest('.lview')?.style.setProperty('--terrain',photo)
   }
   // Festival effects start at dusk and stop at dawn.
   if(previousTheme===theme&&!changedBase&&theme!=='summerFestival')continue
   if(animatedHillThemes.has(theme)){
     layer.innerHTML='<canvas class="hillMotion"></canvas>'
     animateHill(layer.querySelector('canvas'),theme)
   }else{
     layer.innerHTML=hillParticles(battle?performance.now()/1000:0)
   }
 }
}

function hillParticles(elapsed=0){
 return Array.from({length:20},(_,i)=>{
   const duration=11+i%6
   return '<i style="left:'+(3+i*37%94)+'%;--size:'+(4+i%5)+'px;animation-duration:'+duration+'s;animation-delay:-'+((i+.5)*duration/20+elapsed%duration)+'s"></i>'
 }).join('')
}

function mountWindmillWeather(container,base='windmill'){
 const layer=document.createElement('div')
 layer.className='windmillWeather'
 layer.dataset.base=base
 layer.setAttribute('aria-hidden','true')
 container.prepend(layer)
 refreshWindmillWeather()
}

hillMotionPreference.addEventListener('change',()=>{
 for(const canvas of document.querySelectorAll('.hillMotion')){
   const next=canvas.cloneNode(false)
   canvas.replaceWith(next)
   animateHill(next,next.parentElement.dataset.theme)
 }
})

let windmillTimer
function scheduleWindmillWeather(){
 clearTimeout(windmillTimer)
 if(document.hidden)return
 const now=new Date()
 refreshWindmillWeather(now)
 const next=new Date(now)
 next.setHours(hillHours.find(hour=>hour>now.getHours()),0,0,0)
 windmillTimer=setTimeout(scheduleWindmillWeather,Math.max(1,next-Date.now()))
}
document.addEventListener('visibilitychange',scheduleWindmillWeather)
scheduleWindmillWeather()
