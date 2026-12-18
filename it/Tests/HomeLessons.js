// Runs inside the course closure with a native-home bridge, a fresh save and both motion settings.
;(async()=>{
 try{
  const ok=(v,message)=>{if(!v)throw Error(message)}
  const action=name=>window.openFromHome(name,[150,245,170])
  const tap=name=>{
    const b=$('[data-go="'+name+'"]')
    ok(b&&!b.disabled,'missing '+name)
    b.click()
  }
  const info=()=>JSON.parse(window.lastHome)
  const settle=async selector=>{
    if(!reduced.matches){
      ok(screen.inert&&$(selector),'transition '+selector)
      for(let i=0;screen.inert&&i<25;i++)await new Promise(resolve=>setTimeout(resolve,50))
    }
    ok(!screen.inert&&!$('.mapFlight,.lessonEntrance'),'transition cleanup')
  }
  ok(info().area==='赤い風車の丘'&&info().number===1&&info().count===17&&info().title===securityOpening.title&&info().next==='コンピュータの基本機能','home lesson')
  const weather=$('.homeScene .windmillWeather')
  ok(weather&&getComputedStyle(weather).pointerEvents==='none','home weather')
  for(const [month,start,end,event,season] of [
    [1,1,7,'newYear','winter'],[8,3,23,'summerFestival','summer'],
    [10,11,31,'halloween','autumn'],[12,8,28,'christmas','winter']
  ]){
    for(const day of [start-1,start,end,end+1]){
      refreshWindmillWeather(new Date(2026,month-1,day))
      const active=day>=start&&day<=end
      const theme=active?event:season
      const effect=['summerFestival','christmas'].includes(theme)?'canvas.hillMotion':'i'
      ok(weather.dataset.theme===theme&&weather.querySelector(effect),event+' '+day)
      ok(getComputedStyle(document.body).backgroundImage.includes('windmill-'+theme+'-night.jpeg'),'art '+event+' '+day)
    }
  }
  for(const [hour,time] of [[4,'night'],[5,'morning'],[9,'morning'],[10,'day'],[15,'day'],[16,'evening'],[18,'evening'],[19,'night']]){
    refreshWindmillWeather(new Date(2026,3,1,hour))
    ok(weather.dataset.time===time,'light '+hour)
    ok(getComputedStyle(document.body).backgroundImage.includes('windmill-spring-'+time+'.jpeg'),'spring '+time+' photo')
  }
  ok(weather.dataset.theme==='spring','spring petals')
  ok(weather.querySelector('canvas.hillMotion'),'spring weather canvas')
  action('map')
  await settle('.mapFlight')
  ok($('.land .windmillWeather')?.dataset.theme===windmillTheme(new Date()),'map weather')
  ok($('.hillRoad')&&$('.rider')&&screen.querySelectorAll('.launch .lprimary').length===1,'map controls')
  ok(screen.querySelectorAll('.homeBack').length===2,'upper and lower home controls')
  const dots=[...screen.querySelectorAll('.pebbles use')].filter(el=>+el.getAttribute('opacity')>.2)
  ok(dots.length>20,'path')
  const front=dots[0].getBoundingClientRect(),last=dots.at(-1).getBoundingClientRect()
  ok(front.width>last.width&&last.y<innerHeight*.32,'vanishing point')
  for(const index of [8,16]){
    const tile=$('[data-go="tile-'+index+'"]')
    selectTile(index,false)
    // Repaint the projected trail after the synchronous scroll.
    const projection=mountHillTrail($(".land"))
    projection.dispose()
    const box=selector=>tile.querySelector(selector).getBoundingClientRect()
    const boss=box('.mapBoss'),flag=box('.flag'),chest=tile.nextElementSibling.querySelector('.bchest').getBoundingClientRect()
    ok(!tile.querySelector('.guard'),'boss appears alone '+index)
    ok(boss.bottom<flag.top&&flag.bottom<chest.top,'boss spacing '+[index,boss.bottom,flag.top,flag.bottom,chest.top])
    ok(getComputedStyle(tile.querySelector('.flag')).backgroundColor==='rgb(69, 40, 65)','selected boss contrast '+index)
  }
  tap('tile-1')
  ok(!$('.launch .lprimary')&&$('.launch .homeBack'),'locked lesson keeps exit')
  const messages=[]
  const mapSize=getComputedStyle(document.body).backgroundSize
  ok(mapSize.endsWith('px')&&getComputedStyle(document.body).backgroundPosition==='50% 0%','fixed scenery anchored at top')
  // Headless virtual time can skip directly to the flight timeout.
  const raf=window.requestAnimationFrame
  window.requestAnimationFrame=callback=>setTimeout(()=>callback(performance.now()),16)
  const post=homeBridge.postMessage
  homeBridge.postMessage=value=>{
    if(JSON.parse(value).returning){
      const poses=$('.mapFlight i').getAnimations().flatMap(a=>a.effect.getKeyframes()).filter(k=>k.transform)
      const end=new DOMMatrix(poses.at(-1).transform)
      const board=screen.getBoundingClientRect()
      ok(Math.abs(end.e+board.left-150)<0.01&&Math.abs(end.f+board.top-245)<0.01&&Math.abs(end.a-1.7)<0.001,'home landing geometry')
      ok(poses.at(-2).transform===poses.at(-1).transform,'settled before handoff')
    }
    messages.push([JSON.parse(value).returning,screen.inert,!!$('.mapFlight')])
    post(value)
  }
  $('.launch .homeBack').click()
  await settle('.mapFlight')
  window.requestAnimationFrame=raf
  homeBridge.postMessage=post
  const expected=reduced.matches?[[false,false,false]]:[[true,true,true],[false,false,false]]
  ok(JSON.stringify(messages)===JSON.stringify(expected),'home handoff '+JSON.stringify(messages))
  ok(getComputedStyle(document.body).backgroundSize===mapSize,'same scenery size on home')
  ok(s.page==='home'&&info().number===1,'home from locked lesson')
  action('start')
  ok($('.guideCard')&&stamina.count===5,'start free opening')
  action('start')
  ok(stamina.count===5,'double tap')
  await settle('.lessonEntrance')
  tap('next')
  const scene=$('.dns-phone .scene'),particles=scene.querySelector('.windmillWeather')
  ok(particles?.dataset.theme===windmillTheme(new Date())&&getComputedStyle(particles).pointerEvents==='none','battle weather')
  ok(particles.dataset.time===hillTime(new Date()),'battle time')
  const particle=particles.querySelector('i')
  ok(particle ? getComputedStyle(particle).animationName===(reduced.matches?'none':'hillDrift') : particles.querySelector('canvas.hillMotion'),'battle particles')
  ok(getComputedStyle(scene,'::before').animationName===(reduced.matches?'none':'battlePan'),'battle background motion')
  tap('menu');tap('list');tap('home');await settle('.mapFlight')
  ok(info().state==='resume'&&info().stamina==='5 / 5','resume offered')
  action('start')
  ok(stamina.count===5&&$('.friend .bird'),'resume is free')
  await settle('.lessonEntrance')
  tap('menu');tap('list');tap('areas')
  ok(screen.querySelectorAll('.catalog .row').length===12,'area selection')
  tap('area-3')
  for(const index of [2,3]){
    const title=$('[data-go="tile-'+index+'"] .flag>span')
    ok(title.textContent.startsWith('タップが伝わるまで')&&title.getClientRects().length===1,'mine title fits one line '+index)
  }
  tap('areas')
  tap('area-0')
  ok(!screen.inert,'directory opens immediately')
  showNextArea($('.launch'))
  tap('area-1')
  await settle('.mapFlight .departingMap')
  ok(area===1&&!$('.rider').style.visibility,'land in next area')
  tap('home');await settle('.mapFlight')
  ok(info().area===areas[1].name&&info().state==='ready','forest ready')
  ok(!$('.windmillWeather'),'weather limited to windmill')
  ok(JSON.parse(window.lastProgress).area===1&&document.body.style.getPropertyValue('--hills').includes(areas[1].art),'saved area scenery')
  action('start')
  await settle('.lessonEntrance')
  ok($('.scene .seasonWeather')&&chapter===8&&stamina.count===4,'forest battle from home')
  tap('menu');tap('list');tap('home');await settle('.mapFlight')
  ok(info().state==='resume'&&info().title==='家のWi-Fiの基礎','forest resume')
  action('areas');tap('area-0');tap('home');await settle('.mapFlight')
  ok(info().state==='resume','progress survived switching areas')
  ok(info().staminaCount===4&&info().staminaCapacity===5,'home gauge values')
  action('stamina')
  ok($('.staminaPanel[open]'),'stamina panel')
  ok(screen.querySelectorAll('.badgeGauge .full').length===4&&$('.staminaBadge').getBoundingClientRect().right<=innerWidth,'map gauge')
  tap('closeStamina');tap('home');await settle('.mapFlight')
  action('map')
  await settle('.mapFlight')
  tap('start-0')
  await settle('.lessonEntrance')
  ok(stamina.count===4&&$('.friend .bird'),'map resume')
  s.done=1
  switchContent(0)
  s.done=1;s.claimed=true
  const requests=[]
  window.webkit.messageHandlers.courseClear={postMessage:async data=>{
    requests.push(data)
    if(requests.length===1)throw Error('lost reply')
    return {coins:10,experience:20,otomo:65}
  }}
  openLesson(1)
  s.correct=6;s.missed=1
  s.pos=sequence(s).length-1
  s.answer=0;s.order=sequence(s)[s.pos][2].slice()
  draw()
  tap('next');tap('next')
  await wait(10)
  ok(requests.length===1&&s.page==='lesson'&&s.done===1,'lost reply keeps last answer')
  tap('next')
  await wait(10)
  ok(requests.length===2&&requests[0].session&&requests[0].session===requests[1].session,'stable reward receipt')
  ok(requests[1].correct===6&&requests[1].missed===1&&requests[1].tier===0,'graded answers')
  delete window.webkit.messageHandlers.courseClear
  ok($('.courseVictory .winPet')&&!$('.homeScene')&&$('.winRewards').children.length===3,'clear with companion')
  for(let i=0;i<55&&(s.page!=='list'||screen.firstElementChild.inert);i++)await wait(100)
  ok(s.page==='list'&&$('[data-go="tile-3"] .rider')&&!$('.homeScene'),'move to lesson 4')
  ok($('.launch .lprimary').dataset.go==='start-3'&&!screen.firstElementChild.inert,'ready for next lesson')
  tap('start-3')
  await settle('.lessonEntrance')
  ok(lessonIndex()===3&&s.page==='lesson'&&!$('.finishCard'),'start next lesson directly')
  tap('menu');tap('list');tap('areas')
  tap('area-11');tap('home');await settle('.mapFlight')
  ok(info().title==='画像の利用ルールの基礎'&&info().count===10,'sky castle ready')
  action('start');await settle('.lessonEntrance')
  ok(chapter===58&&$('.scene .seasonWeather').dataset.base==='skyCastle','sky castle battle')
  tap('menu');tap('list');tap('home');await settle('.mapFlight')
  ok(info().state==='resume'&&JSON.parse(window.lastProgress).area===11,'sky castle resume')
  // Guided entry always targets lesson 1, even with a different area selected.
  delete progress[0] // Remove the simulated later battles above.
  progress[openingGroup].done=0
  const revealMessages=[]
  homeBridge.postMessage=value=>{revealMessages.push(value);post(value)}
  action('tutorial')
  if(!reduced.matches)ok(revealMessages.join()==='expanded','keep home dimmed during first ripple frame')
  await settle('.lessonEntrance')
  ok(revealMessages.join()==='expanded,tutorialReveal','reveal lesson exactly once')
  homeBridge.postMessage=post
  ok(area===0&&chapter===openingGroup&&s.pos===1,'tutorial resumes first lesson')
  tap('menu');tap('list')
  ok(s.page==='home'&&info().state==='resume','exit guide without completing')
  action('tutorial');await settle('.lessonEntrance')
  ok(window.lastHome==='tutorialReveal','reveal on re-entry')
  let remainingSteps=15
  while(s.page==='lesson'&&remainingSteps--){
    if(fighting())tap('pick'+sequence(s)[s.pos][2])
    tap('next')
  }
  ok(s.page==='result'&&!$('[data-go=start-1]')&&s.done===1,'tutorial ends at clear')
  const delivery=[]
  homeBridge.postMessage=value=>delivery.push(value)
  tap('tutorial-finish')
  ok(s.page==='home'&&JSON.parse(delivery[0]).number===2&&delivery[1]==='tutorialFinished','next before reminder '+JSON.stringify(delivery))
  document.body.textContent='PASS home, trail, map, challenge, resume, area, stamina. Reduced motion: '+reduced.matches
 }catch(e){document.body.textContent='FAIL '+e.message+' '+e.stack}
})()
