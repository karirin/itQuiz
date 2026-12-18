;(async()=>{
try{
const ok=(test,msg)=>{if(!test)throw Error(msg)}
const tap=(q,parent=document)=>{const b=parent.querySelector(q);ok(b&&!b.disabled,'missing '+q+' in '+s.page+' chapter '+chapter+' lesson '+s.id+' step '+s.pos);b.click()}
const act=name=>tap('[data-go="'+name+'"]',screen)
async function returnAfterClear(){
 act('toMap')
 if(!reduced.matches)for(let n=0;screen.firstElementChild.inert&&n<30;n++)await wait(50)
 ok(s.page==='list'&&!screen.firstElementChild.inert&&$('.land .rider'),'back on area path')
 const panel=$('.nextArea[open]')
 const next=areas[area+1]
 ok(!!panel===(lessonIndex()===totalLessons-1&&!!next),'next area prompt '+area+' '+lessonIndex())
 if(panel){
  const boss=next.enemies.find(enemy=>enemy.rank==='中ボス')
  ok(panel.textContent.includes(next.name)&&panel.textContent.includes(next.title)&&panel.textContent.includes(boss.name),'next area details '+area)
  ok(panel.style.getPropertyValue('--next-art').includes(next.art)&&$('.nextBoss').getAttribute('src')===boss.sprite+'Attack.png','next artwork '+area)
  const bounds=q=>panel.querySelector(q).getBoundingClientRect()
  panel.style.width='320px'
  ok(bounds('.nextBoss').top<bounds('.nextScenery').top&&bounds('strong').right<bounds('.nextRank').left,'next area layout '+area)
  ok(bounds('.lsecondary').bottom<=innerHeight&&bounds('.lprimary').top>0,'next area controls '+area)
  const closed=new Promise(resolve=>panel.addEventListener('close',resolve,{once:true}))
  act('stayHere')
  await closed
  ok(!$('.nextArea')&&$('.launch .lprimary').dataset.go==='finish'&&!$('.launch').style.visibility,'stay on completed area')
 }
}
const battleFrames=()=>['.stage','.question','.prompt','.friend','.answerArea'].flatMap(selector=>{
 const {top,height}=screen.querySelector(selector).getBoundingClientRect()
 return [top,height]
})
function answer(name){
 const before=fighting()?battleFrames():null
 act(name)
 if(!before)return
 const after=battleFrames()
 ok(before.every((v,i)=>Math.abs(v-after[i])<0.5),'battle moved on answer '+chapter+' '+s.id+' '+s.pos)
 const next=screen.querySelector('.response .next').getBoundingClientRect()
 const body=screen.querySelector('.responseBody')
 body.scrollTop=body.scrollHeight
 ok(screen.querySelector('.response .note').getBoundingClientRect().bottom<=next.top+1,'unreachable explanation')
 ok(next.bottom<=innerHeight&&next.height>=44,'next button outside battle')
}
const overflow=()=>ok(document.documentElement.scrollWidth<=innerWidth+1,'overflow '+area+' '+s.page+' '+s.id)
const art=['lime','moon','bloom','sky','ice','bot','chip','royal']
window.courseChests=art.map(key=>({art:key,title:key+'の宝箱'}))
ok(s.page==='areas'&&screen.querySelectorAll('.catalog .row').length===12,'12 areas')
ok(!document.querySelector('.land,.tile'),'map visible')
const courseEnemyNames=new Set(),courseEnemySprites=new Set()
for(let i=11;i>=0;i--){
 act('area-'+i)
 ok(area===i&&s.page==='list'&&$('.pathHead h2').textContent===areas[i].name,'area '+i)
 ok(!$('.lbar,[data-go=areas],[data-go=try],[data-go=tools]'),'removed map controls '+i)
 const tiles=[...screen.querySelectorAll('.tile')].reverse()
 const names=areaLessons[i].map(l=>l.title)
 ok(tiles.length===(i===0?17:10),'length '+i)
 ok(!$('.pathStep .guide')&&screen.querySelectorAll('.disk .mapBoss').length===2,'boss placement '+i)
 ok(screen.querySelectorAll('.chestStep.locked:disabled .disk .bchest').length===(i===0?8:5),'locked chests '+i)
 if(i>=1)for(const number of [1,3,5,7,9]){
   const chest=tiles[number-1].previousElementSibling
   ok(chest.matches('.chestStep.locked:disabled')&&chest.dataset.go==='gift-'+(8+(i-1)*5+(number-1)/2)&&chest.previousElementSibling===tiles[number],'forest chest '+number)
 }
 if(i===0)for(let c=0;c<meadowStages.length;c++){
   const chest=tiles[2*c+1].previousElementSibling
   ok(chest.dataset.go==='gift-'+c&&chest.previousElementSibling===tiles[2*c+2],'chest position '+c)
   ok(chest.querySelector('.bchest').getAttribute('src')==='chest-'+art[c]+'.png','chest art '+c)
   ok(tiles[2*c+2].querySelector('.bossParty .flag small')?.textContent===(c===3?'中ボス':c===7?'ボス':undefined),'boss lesson '+c)
 }
 ok(selected===0&&!$('[data-go=prev],[data-go=forward]'),'first tile without navigation arrows')
 const pathHeight=$('.pathScroll').clientHeight
 tiles.forEach((tile,k)=>{
   const foe=opponent(k)
   ok(foe?.name&&foe.sprite&&!courseEnemyNames.has(foe.name)&&!courseEnemySprites.has(foe.sprite),'unique enemy '+i+' '+k)
   courseEnemyNames.add(foe.name)
   courseEnemySprites.add(foe.sprite)
   if(k>0)act('tile-'+k)
   ok(selected===k&&tile.getAttribute('aria-pressed')==='true'&&tile.querySelector('.rider'),'selection '+k)
   if(i===1){
     const enemy=tile.querySelector('.disk img')
     ok(areas[i].art===areaArtwork('forest')&&enemy?.getAttribute('src')==='forestEnemy'+digits(Math.floor(k/2)*5+(k%2?5:1))+'.png'&&enemy.alt,'forest enemy '+k)
   }
   if(i>=1&&(k===5||k===9)){
     ok(tile.querySelector('.bossParty .mapBoss')&&tile.querySelector('.flag small').textContent===(k===5?'中ボス':'ボス'),'forest boss '+k)
     ok(tile.querySelector('.flag strong').textContent===areas[i].enemies[k].name&&tile.querySelector('.flag').getAttribute('aria-label').includes(names[k]),'forest boss name '+k)
   }else if(i===0&&(k===8||k===16)){
     ok(tile.querySelector('.flag').getAttribute('aria-label').includes(names[k])&&tile.querySelector('.flag strong').textContent===meadowEnemies[k-1].name,'boss name '+k)
     ok(!tile.querySelector('.disk .guard')&&tile.querySelector('.mapBoss').getAttribute('src')===meadowEnemies[k-1].sprite+'.png','boss artwork '+k)
   }else ok(tile.querySelector('small').textContent.split('　')[0]==='レッスン '+(k+1)&&tile.querySelector('.flag span').textContent===names[k],'item '+i+' '+k)
   ok(!!$('.launch button')===(k===0),'access '+i+' '+k)
   ok($('.pathScroll').clientHeight===pathHeight,'path moved on selection '+i+' '+k)
   const label=tile.querySelector('.flag').getBoundingClientRect(),row=tile.getBoundingClientRect()
   ok(label.left>=row.left-1&&label.right<=row.right+1&&label.height<=row.height,'flag '+i+' '+k)
 })
 act('tile-'+(tiles.length-2));ok(selected===tiles.length-2,'previous tile')
 act('tile-'+(tiles.length-1));ok(area===i&&selected===tiles.length-1,'last tile')
 overflow()
 window.showCourseAreas()
 ok(s.page==='areas'&&$('.catalog'),'back from area '+i)
}
ok(courseScreenKey()==='basicsAreas','area analytics')
act('area-0')
ok(courseScreenKey()==='basicsPath','lesson path analytics')
ok($('.staminaBadge b').textContent==='5 / 5','full free plan')
act('stamina')
ok($('.staminaPanel[open]')&&$('[data-go=watch]').hidden,'full stamina has no ad')
const firstPose=$('.staminaLime').src
refreshStamina()
ok($('.staminaLime').src===firstPose,'timer keeps the same Lime')
act('closeStamina')
act('stamina')
ok($('.staminaLime').src!==firstPose,'new Lime when reopening')
window.setCourseUnlimited(true)
ok($('[data-go=staminaPremium]').hidden&&$('[data-go=watch]').hidden,'no offers when unlimited')
act('closeStamina')
ok($('.badgeGauge').hidden&&$('.staminaBadge b').textContent==='無制限','developer or premium')
 // A saved lesson must not replace the app's current companion or skip questions.
act('start-0')
ok(chapter===openingGroup&&s.pos===0&&$('.guideCard')&&stamina.count===5,'free opening guide')
const answers=[0,0,1,2,2,1]
for(const [i,key] of answers.entries()){
 if(!fighting())act('next')
 ok(sequence(s)[s.pos][2]===key&&$('.bstep').textContent===(i+1)+' / 6','opening question '+i)
 if(i===5)ok($('.grid').children.length===4&&$('.llabel').textContent.includes('問63'),'exam challenge')
 act('pick'+key);act('next')
}
ok(s.page==='result'&&totalDone()===1&&!pendingChest()&&lessonState(1)==='ready','old opening unlocked')
await returnAfterClear();window.showCourseAreas();completeReview(openingGroup);act('list')
switchContent(0)
s.page='list';selected=1;draw()
const originalState=s
// Only a fresh battle plays its opening skill. A redraw or resume must not replay it.
if(!window.webkit){
 const effects=[]
 const visibility=[],haptics=[]
 window.webkit={messageHandlers:{courseHaptics:{postMessage:e=>haptics.push(e)},courseSkill:{postMessage:e=>effects.push(e)},courseFullscreen:{postMessage:e=>visibility.push(e)}}}
 s=start()
 openLesson(0);draw()
 const opening=effects[0]
 ok(opening?.phase==='opening'&&opening.enemy[2]>0&&opening.player[1]>opening.enemy[1],'opening skill anchors')
 draw()
 s.resume[0]=fresh(0)
 openLesson(0);draw()
 ok(effects.length===1,'opening skill replayed')
 showSkill('impact')
 ok(effects[1]?.phase==='impact'&&effects[1].player[2]>0,'skill impact anchors')
 act('menu')
 ok(effects.at(-1).phase==='clear','menu kept a skill effect')
 act('resume')
 ok(haptics.join(',')==='tap,tap','one haptic each for menu and resume')
 if(typeof fullscreen!=='undefined'){
   ok(visibility.length===1&&visibility[0]===true,'battle, redraw and resume stay fullscreen')
   act('menu');act('list')
   ok(visibility.length===2&&visibility[1]===false,'return to map restores tabs')
   act('tile-'+selected)
   ok(haptics.join(',')==='tap,tap,tap,tap,tap','selected tile emits one haptic')
 }
 delete window.webkit
 s=originalState
 draw()
}
for(const [maxHP,level] of [[1,1],[120,1],[121,2],[240,2],[241,3]]){
 ok(monsterLevel(maxHP)===level,'level boundary '+maxHP)
}
for(const [attack,damage] of [[20,30],[21,33],[50,36],[1089,60]]){
 window.setCourseCompanion({name:'ライム',attack,maxHealth:300})
 s={...start(),page:'lesson'}
 draw()
 ok($('.health strong').textContent==='300/300'&&nextDamage()===damage,'scaled HP and counter '+attack)
 act('pick2')
 ok(s.health===300-damage&&$('.health strong').textContent===s.health+'/300','scaled counter hit')
 const resumed=restoreRound(s)
 ok(resumed.maxHealth===300&&resumed.health===s.health,'scaled HP on resume')
}
for(const [attack,normalLevel,bossLevel] of [[1,1,1],[20,1,2],[50,3,4],[1089,55,73]]){
 const name='おとも <'+attack+'>'
 window.setCourseCompanion({name,attack,idle:'rabbit.png',strike:'illustration17.png'})
 s={...start(),page:'lesson'}
 draw()
 ok($('.level').textContent==='Lv.'+normalLevel,'standard enemy level '+attack)
 s={...start(),...fresh(1),page:'lesson',done:1}
 const steps=sequence(s)
 const total=8*attack
 ok(battleHP().total===total&&battleHP().hp===total,'boss HP scales with attack')
 draw()
 ok($('.level').textContent==='Lv.'+bossLevel,'boss level '+attack)
 ok(screen.querySelector('.bird').getAttribute('aria-label')===name,'battle companion')
 let misses=0,correct=0,defeated=0
 let attempts=steps.length+2
 while(s.page==='lesson'&&attempts--){
  const q=steps[s.pos],before=battleHP().hp
  if(q[2]!=='intro'){
   if(Array.isArray(q[2])){s.order=q[2].slice();s.answer=0}
   else if(!misses){s.answer=(q[2]+1)%q[1].length;misses++}
   else s.answer=q[2]
   recordAnswer()
   if(isRight())correct++
   ok(battleHP().hp===Math.max(0,before-(isRight()?power(q):0)),'damage on retry')
  }
  const hp=battleHP().hp
  if(hp===0)defeated++
  advance()
  if(s.page==='lesson'){
   ok(!defeated&&battleHP().hp>0&&battleHP().total===total,'same opponent')
   ok(s.done===1&&correct<6,'lesson unlocked too soon')
  }else ok(hp===0&&correct===6,'unfinished battle')
 }
 ok(s.page==='result'&&misses===1&&correct===steps.filter(q=>q[2]!=='intro').length,'all required questions')
 ok(defeated===1,'one opponent per lesson')
}
// A saved answer keeps one opponent through a guide and a retry.
s={...start(),...fresh(1),page:'lesson',done:1}
draw()
act('pick0')
ok($('.foe')&&battleHP().hp===7*1089&&s.page==='lesson','first hit')
s=restore({privateContent:{...progress[chapter],enemy:{number:1,total:40,hp:0,hit:1089}}})
draw()
act('next');act('next')
ok($('.enemyName').textContent==='花尾獣ブルーミー'&&battleHP().hp===7*1089&&s.pos===2&&s.chain===1&&$('.foe'),'same enemy after intro')
act('pick1');act('next')
ok(s.health===80&&battleHP().hp===7*1089,'miss did not damage enemy')
for(let i=0;i<3;i++){act('pick0');act('next')}
for(const i of sequence(s)[s.pos][2])act('pick'+i)
act('grade');act('next')
ok(s.review&&s.pos===2&&s.health===80&&battleHP().hp===1089,'retry with same enemy')
ok($('.level').textContent==='Lv.73','level uses maximum HP on retry')
act('pick0')
ok(battleHP().hp===0&&$('.stage.empty:empty')&&$('.response .next'),'retry clears the stage and keeps the next button')
act('next')
ok(s.page==='result'&&s.done===2,'clear after retry')
const winner=$('.winPet')
ok(winner?.getAttribute('aria-label')==='おとも <1089>','selected winner')
ok(getComputedStyle(winner).backgroundImage.includes('rabbit.png'),'selected artwork')
ok(s.correct===6&&s.missed>0,'reward answers survive resume and retry')
// A follow-up survives another correct answer and resume, and affects only one counter.
const turnResult=fields=>({hp:100,incoming:0,recovered:0,prevented:0,shield:0,shieldGained:0,
                           survived:0,reduction:0,ready:0,...fields})
window.setCourseCompanion({name:'ライム',skill:'ライム',attack:1089})
s={...start(),...fresh(1),page:'lesson',done:1,pos:4}
draw()
act('pick0')
s.effect=turnResult({ready:1,gauge:100})
draw()
ok(!$('.bird.ready')&&nextDamage()===20,'no activation during answer feedback')
act('next')
s=restore({privateContent:progress[chapter]})
draw()
ok($('.bird.ready')?.textContent==='タップ'&&!$('.followup')&&nextDamage()===20,'unspent charge on resume')
ok(getComputedStyle($('.bird.ready')).backgroundImage!=='none','ready portrait artwork')
window.setCourseCompanion({name:'別のおとも',skill:'別のおとも'})
ok(!$('.bird.ready'),'another companion cannot use the charge')
window.setCourseCompanion({name:'ライム',skill:'ライム',attack:1089})
const taps=[],events=[]
window.webkit={messageHandlers:{
 courseBattle:{postMessage:request=>{taps.push(request);return turnResult({reduction:4})}},
 courseSkill:{postMessage:e=>events.push(e)}
}}
act('activate');act('activate')
await new Promise(resolve=>setTimeout(resolve,0))
ok(taps.length===1&&taps[0].turns[0][3]===1&&events.length===1&&events[0].phase==='impact','one tap, one effect')
ok(!$('.bird.ready')&&!$('.followup')&&nextDamage()===12&&battleHP().hp===4356,'tap does not advance or damage enemy')
s=restore({privateContent:progress[chapter]})
draw()
ok(!$('.bird.ready')&&s.turns[0][3]===1&&nextDamage()===12&&events.length===1,'spent charge after resume')
delete window.webkit
act('pick0');act('next')
s=restore({privateContent:progress[chapter]})
draw()
ok(s.turns.length===2&&nextDamage()===12&&battleHP().hp===3267,'resumed follow-up')
for(const damage of [12,20]){
 for(const i of sequence(s)[s.pos][2].slice().reverse())act('pick'+i)
 act('grade')
 ok(lastDamage()===damage&&!$('.response').textContent.includes('ダメージ')&&!$('.followup'),'counter damage '+damage)
 act('next')
}
ok(s.health===68&&battleHP().hp===3267&&nextDamage()===20,'one counter only')
// Native HP is already net of damage, shield absorption, survival and recovery.
window.setCourseCompanion({name:'メカベアー',skill:'メカベアー',skillTitle:'耐衝撃フレーム',initialShield:15})
s={...start(),page:'lesson'}
draw()
ok($('.followup').textContent==='シールド 15','opening shield')
s.skill=companion.skill;s.answer=1;s.turns=[[100,6,-10]]
finishAnswer(turnResult({shield:5,prevented:10}))
draw()
ok(s.health===100&&$('.followup').textContent==='シールド 5'&&!$('.response').textContent.includes('ダメージ'),'shield absorbed counter')
act('next')
s=restore({privateContent:progress[chapter]})
draw()
ok($('.followup').textContent==='シールド 5','shield after resume')
s.answer=1
finishAnswer(turnResult({hp:95,incoming:5,prevented:5}))
draw()
ok(s.health===95&&!$('.followup')&&s.effect.prevented===5&&!$('.response').textContent.includes('ダメージ'),'shield consumed once')
window.setCourseCompanion({name:'鳳凰',skill:'鳳凰',skillTitle:'金羽の再生'})
s={...start(),page:'lesson',skill:companion.skill,health:10,answer:1}
finishAnswer(turnResult({hp:16,incoming:10,recovered:16,survived:1}))
draw()
ok(s.health===16&&s.page==='lesson'&&s.effect.survived===1&&s.effect.recovered===16,'survive before game over')
finishAnswer(turnResult({hp:0,incoming:6}))
ok(courseScreenKey().startsWith('basicsGameOver:'),'game over analytics')
ok(s.page==='gameOver'&&s.health===0,'exhausted survival')
window.setCourseCompanion({name:'ロボン',skill:'ロボン',skillTitle:'自動パッチ'})
s={...start(),page:'lesson',skill:companion.skill,health:90,answer:0}
finishAnswer(turnResult({recovered:10}))
draw()
ok(s.health===100&&s.effect.recovered===10&&battleHP().hp===100,'healing does not change enemy HP')
// All six legacy completion boundaries, including a save without a pending round.
window.setCourseCompanion({attack:20})
for(let done=0;done<=5;done++){
 s=restore({privateContent:{v:6,done,claimed:done>=3,reviewed:done===5}})
 ok(s.done===[0,0,0,1,1,2][done]&&s.claimed===(done>=3)&&s.reviewed===(done===5),'legacy boundary '+done)
 if(done===5)continue
 openLesson(s.done)
 ok(s.pos===[1,3,6,0,4][done],'next section '+done)
 ok(battleHP().hp===[6,4,2,8,5][done]*20,'legacy HP '+done)
}
const legacyRound=(old,fields)=>({v:6,done:old,resume:{[old]:{...fresh(0),id:old,...fields}}})
// A second load must not apply the section offset again, even in another topic.
for(let c=0;c<meadowStages.length;c++){
 selectChapter(c)
 for(const [old,part] of [...current.parts,lessons[2]].entries()){
  for(const [pos,q] of part.steps.entries()){
   if(q[2]==='intro')continue
   const migrated=migrateTopic(legacyRound(old,{pos}),current)
   s=restore({privateContent:JSON.parse(JSON.stringify(migrated))})
   openLesson(s.done)
   ok(s.page==='lesson'&&sequence(s)[s.pos]===q,'legacy question '+[c,old,pos])
  }
 }
}
selectChapter(0)
s=restore({privateContent:legacyRound(2,{pos:1,answer:0})})
openLesson(0)
ok(battleHP().hp===20,'legacy answer')
advance()
ok(battleHP().hp===20&&s.pos===8,'legacy answer after next')
window.setCourseCompanion({attack:1})
draw()
act('pick0')
ok(battleHP().hp===0&&$('.stage.empty:empty'),'weaker companion can finish without a banner')
act('next')
ok(s.page==='result'&&s.done===1,'no extra questions')
s=restore({privateContent:legacyRound(1,{pos:1,pending:[1],review:true})})
openLesson(0)
ok(s.pos===4&&s.review&&battleHP().hp===3,'legacy retry')
draw();act('pick0');act('next')
s=restore({privateContent:progress[chapter]});openLesson(0);draw()
ok(s.pos===6&&!s.review&&$('.guideCard .experiment')&&battleHP().hp===2,'unseen questions after retry')
s=restore({privateContent:legacyRound(4,{pos:2,order:[1,2]})})
openLesson(1)
ok(s.pos===6&&s.order.join('')==='12'&&battleHP().hp===3,'legacy sort')
// A defeat ends only the current attempt, including on a repeat or a boss question.
for(const id of [0,1]){
 window.setCourseUnlimited(false)
 Object.assign(stamina,restoreStamina({count:1,started:[courseLessons[id+1].admission]}))
 s={...start(),...fresh(id),page:'lesson',done:id,claimed:id===1,resume:id?{0:fresh(0)}:{}}
 draw()
 if(id===1){
  for(let i=0;i<5;i++){act('pick0');act('next');if(!fighting())act('next')}
 }
 const damage=nextDamage()
 for(let hp=100;hp>0;){
  hp=Math.max(0,hp-damage)
  if(!fighting())act('next')
  const q=sequence(s)[s.pos]
  if(Array.isArray(q[2])){
   for(const i of q[2].slice().reverse())act('pick'+i)
   act('grade')
  }else act('pick'+((q[2]+1)%q[1].length))
  ok(s.health===hp&&battleHP().hp>0,'counterattack '+hp)
  if(hp){
   ok(s.page==='lesson'&&s.resume[id].health===hp,'lost live battle')
   act('next')
  }
 }
 ok(s.page==='gameOver'&&s.review&&s.done===id,'defeat during retry')
 ok($('#finishTitle').textContent==='ゲームオーバー'&&!$('[data-go=next]'),'game over controls')
 ok(!$('.finishCard .clearPet'),'no celebration on defeat')
 ok($('.finishCard').textContent.includes(sequence(s)[s.pos][3]),'final explanation')
 const restored=restore({privateContent:progress[chapter]})
 ok(!restored.resume[id]&&(!id||restored.resume[0])&&restored.done===id&&restored.claimed===s.claimed,'saved defeat')
 const legacy=restore({privateContent:{...s,page:'lesson',resume:{[id]:{...fresh(id),health:0}}}})
 ok(!legacy.resume[id]&&legacy.done===id,'zero HP save from previous version')
 ok(stamina.count===1&&!stamina.started.length,'defeat releases admission without spending')
 if(id===0){
  stamina.count=0
  stamina.next=Date.now()+refillMs
  act('again')
  ok(s.page==='gameOver'&&$('.staminaPanel[open]'),'empty stamina blocks retry')
  act('closeStamina')
  stamina.count=1
  act('again')
 }
 else {act('list');act('start-2')}
 ok(stamina.count===0&&stamina.started.includes(courseLessons[id+1].admission)&&root.querySelector('.staminaCost b')?.textContent==='1 → 0','retry spends one')
 const gauge=root.querySelector('.staminaCost .costGauge')
 ok(gauge.children.length===capacity&&gauge.firstElementChild.classList.contains('spent')&&!gauge.querySelector('.filled'),'last stamina slot drains')
 Object.assign(stamina,restoreStamina(null))
 window.setCourseUnlimited(true)
 ok(s.page==='lesson'&&s.pos===(id===0?1:0)&&$('.foe')&&s.health===100&&s.answer===-1&&!s.pending.length&&!s.review&&!s.best,'fresh attempt')
 ok(battleHP().hp===battleHP().total&&s.done===id&&s.claimed===(id===1),'restart progress')
}
s=originalState
selected=1
window.setCourseCompanion(window.courseCompanion)
draw()
// Skip the opening guide on resume. Later sections still show inline guides.
s=restore({privateContent:legacyRound(0,{pos:0})})
openLesson(0);draw()
ok($('.foe')&&s.pos===1&&$('.bstep').textContent==='1 / 6','saved introduction')
ok($('.track').children.length===6&&$('.grid').children.length>=3,'six battle questions')
act('pick2');act('next')
s=restore({privateContent:progress[chapter]})
openLesson(0);draw()
ok(s.pending[0]===1&&s.health===90&&$('.bstep').textContent==='2 / 6','resume second question')
act('pick0');act('next')
for(let i=0;i<4;i++){
 if(!fighting())act('next')
 act('pick0');act('next')
}
ok(s.review&&s.pos===1&&$('.foe'),'retry the first battle question')
act('menu');act('again')
ok(s.health===100&&!s.review&&!s.pending.length&&$('.foe')&&$('.bstep').textContent==='1 / 6','restart battle')
s=originalState
draw()
ok(stamina.count===5&&!stamina.next,'unlimited does not spend')
window.setCourseUnlimited(false)
Object.assign(stamina,restoreStamina(null))
act('start-1');act('menu');act('list');window.showCourseAreas()
act('area-11');window.showCourseAreas();act('area-0');act('start-1')
window.showCourseAreas()
ok(s.page==='lesson','late back action ignored')
ok(s.pos===1,'resume lost')
act('list');window.showCourseAreas();act('flow');ok(screen.querySelector('.lflow'),'summary');act('list')
act('start-1');act('menu');act('list')
ok(s.done===0&&s.resume[0].pos===1,'menu exit changed progress')
act('start-1')
ok(stamina.count===4,'restart and resume are free')
const firstDue=stamina.next
ok(firstDue-Date.now()<=10800000&&firstDue-Date.now()>10700000,'3 hour timer')
let passed=0
const prompts=new Set()
for(const topic of meadowStages){
 ok(topic.lessons.map(l=>l.questions.length).join()==='6,6,6','two lessons and review')
 const checked=new Set()
 for(const l of topic.lessons)for(const step of l.steps){
  if(l===topic.lessons[2]&&checked.has(step))continue
  checked.add(step)
  const [prompt,options,key,answer,hint]=step
  if(key==='intro'){ok(l.sections.find(part=>part.steps.some(q=>q[0]===prompt)).diagram.length===4&&options.length>10,'intro '+prompt);continue}
  ok(!prompts.has(prompt),'duplicate '+prompt)
  prompts.add(prompt)
  ok(options.length>=3&&options.every(o=>o.trim())&&options.length===new Set(options).size && answer.length>6,'invalid '+prompt)
  if(Array.isArray(key))ok([...key].sort().join('')==='012','order '+prompt)
  else ok(options[key]&&hint,'question '+prompt)
 }
}
ok(prompts.size===104,'question count '+prompts.size)
function completeReview(group){
 act('recall-'+group)
 const steps=lessons[reviewID].steps
 ok(steps.length===6&&new Set(steps.map(q=>q[0])).size===6,'six distinct review questions '+group)
 for(const [i,q] of steps.entries()){
  ok(s.page==='lesson'&&s.pos===i&&questionCounter(i)===(i+1)+' / 6','review progress '+group)
  act('pick'+q[2]);act('next')
 }
 ok(s.reviewed&&s.page==='result','review '+group)
}
const seenEnemies=new Set()
ok(new Set(meadowEnemies.map(e=>e.sprite)).size===16,'distinct monster art')
ok(meadowEnemies[7].name==='風車番のゼンマイバク'&&meadowEnemies[15].name==='雲海の帆鯨ヴェント','new area 1 bosses')
for(let c=0;c<8;c++){
 ok(chapter===c,'chapter '+c)
 for(let i=0;i<2;i++){
  const index=c*2+i
  const rank=index===7?'中ボス':index===15?'ボス':''
  ok(lastCourseScreen==='basics'+(rank?'Boss':'Question')+':'+(index+2),'lesson analytics '+lastCourseScreen)
  ok(s.page==='lesson'&&lessonIndex()===index+1&&s.id===i&&chapter===c,'direct transition '+index)
  ok(screen.textContent.includes('レッスン '+(index+2)),'number '+index)
  ok($('.stage .foe')&&$('.friend .bird')&&$('.grid button')&&!$('.guideShade,.lbody'),'direct battle '+index)
  const expectedSprite='meadowEnemy'+String(index+1).padStart(2,'0')
  for(const [css,suffix] of [['--foe',''],['--strike','Attack'],['--hurt','Hit']]){
   const spriteStyle=$('.dns-phone').style.getPropertyValue(css)
   ok(spriteStyle.includes(expectedSprite+suffix+'.png'),'area 1 custom pose '+index+' '+css)
  }
  seenEnemies.add($('.enemyName').textContent)
  ok(seenEnemies.size===index+1,'distinct enemy '+index)
  ok($('.level').textContent.startsWith((rank?rank+' ':'')+'Lv.'),'enemy rank '+index)
  ok(!!$('.dns-phone.boss')===!!rank,'boss schedule '+index)
  ok(getComputedStyle($('.scene'),'::before').backgroundImage.includes(areas[area].art),'area background '+index)
  ok($('.bstep').textContent==='1 / 6'&&$('.track .on')&&$('.track').children.length===6,'question count '+index)
  act('menu')
  const menu=$('.bmenu[open]')
  ok(menu?.querySelector('h3').textContent==='メニュー','practice menu title '+index)
  ok([...menu.querySelectorAll('button')].map(b=>b.dataset.go).join()==='resume,again,list','battle actions '+index)
  ok(!menu.querySelector('details,summary,.studyPairs')&&!menu.textContent.includes('バトルの見本を見る'),'unexpected help '+index)
  menu.click()
  ok(!menu.open&&s.pos===firstPosition(i),'dismiss from backdrop '+index)
  act('menu')
  act('resume')
  ok(!$('.bmenu').open&&s.answer===-1&&s.pos===firstPosition(i),'return to question '+index)
  let seen=0,guides=0
  let limit=15
  while(s.page==='lesson'&&limit--){
   overflow()
   const q=sequence(s)[s.pos]
   if(q[2]==='intro'){
    guides++
    ok($('.guideCard .studyPairs,.guideCard .experiment')&&$('#guideTitle').textContent===q[0],'mid-battle guide '+index)
    if(c===0&&i===0&&guides===2){
     tap('.guideCard [data-quantity="4"]',screen)
     ok($('.guideCard output').textContent.includes('480円'),'register')
    }
   }else if(!s.review){
    seen++
    ok($('.bstep').textContent===seen+' / 6'&&screen.querySelectorAll('.track .on').length===seen,'counter '+index)
   }
   if(Array.isArray(q[2])){
    const checkRanks=order=>{
     const badges=[...screen.querySelectorAll('.sort button b')]
     ok(badges.length===q[1].length,'missing order badges')
     const first=badges[0].getBoundingClientRect()
     for(const [i,badge] of badges.entries()){
      const box=badge.getBoundingClientRect()
      ok(box.width>0&&box.width===box.height&&box.width===first.width&&box.left===first.left,'misaligned order badge '+i)
      ok(badge.textContent===(order.includes(i)?String(order.indexOf(i)+1):'–'),'wrong rank '+i)
     }
    }
    checkRanks([])
    for(const [index,v] of q[2].entries()){
     act('pick'+v)
     checkRanks(q[2].slice(0,index+1))
    }
    answer('grade')
   }
   else if(q[2]!=='intro'){
    const choices=screen.querySelectorAll('.grid button')
    ok(choices.length>=3&&choices.length===q[1].length,'missing choices '+q[0])
    if(i===1&&s.pos===0&&!s.review){act('hint');ok(hints[i][s.pos],'missing hint');answer('pick'+((q[2]+1)%4))}
    else if(i===1&&s.pos===2&&!s.review)answer('pick2')
    else answer('pick'+q[2])
   }
   act('next')
  }
  ok(lastCourseScreen==='basicsClear:'+(index+2),'clear analytics '+lastCourseScreen)
  ok(s.page==='result'&&s.done===i+1&&seen===6&&guides===(i?1:2),'result '+index)
  if(!i)ok(s.best===6&&restore({privateContent:progress[chapter]}).best===6,'six combo saved')
  ok($('.courseVictory')&&$('.winPet'),'completion panel')
  passed++
  ok(clearTier()===(passed===16?2:passed===8?1:0),'clear tier '+passed)
  if(passed<=5)ok(stamina.count===5-passed&&stamina.next===firstDue,'one per new lesson '+passed)
  await returnAfterClear()
  if(!i){
   const gift='gift-'+chapter
   ok($('.chestStep.ready .rider')&&$('.launch .lprimary').dataset.go===gift,'focus chest '+passed)
   if(passed===1){
    let opened=false
    window.webkit={messageHandlers:{courseTreasure:{postMessage:async()=>opened}}}
    await showTreasure(chapter)
    ok($('.chestStep.ready .rider'),'dismiss stays on chest')
    opened=true
    await showTreasure(chapter)
    ok($('.chestStep.done')&&$('.launch .lprimary').dataset.go==='start-2','continue after opening')
    s.claimed=false
    delete window.webkit
   }else act('tile-'+(passed+1))
  }
  if(passed===5){
   act('start-6')
   ok(s.page==='list'&&$('.staminaPanel[open]'),'map gate')
   act('closeStamina');act('tile-1');act('start-1')
   ok(s.page==='lesson'&&!stamina.count,'review lesson at zero')
   act('list');act('tile-6');act('start-6')
   let savedState,confirm,requests=0,plans=0
   window.webkit={messageHandlers:{
    coursePremium:{postMessage:()=>plans++},
    courseProgress:{postMessage:value=>{savedState=JSON.parse(value)}},
    courseReward:{postMessage:async action=>{if(action==='watch'){requests++;return new Promise(resolve=>confirm=resolve)}}}
   }}
   const tick=()=>new Promise(resolve=>setTimeout(resolve,0))
   act('staminaPremium');ok(plans===1,'open premium plan')
   act('watch');ok($('[data-go=watch]').disabled,'ad in progress')
   await watchReward()
   confirm(false);await tick()
   ok(!stamina.count&&requests===1&&!watching,'cancel and double tap')
   act('watch');confirm(true);await tick()
   ok(stamina.count===1&&stamina.next===firstDue&&requests===2,'reward one without timer reset')
   ok(savedState.stamina.count===1&&restoreStamina(savedState.stamina).started.length===5,'saved admissions')
   delete window.webkit
   act('closeStamina')
  }
  if(passed===6){
   ok(stamina.count===0,'ad grants exactly one lesson')
   recover(firstDue-1);ok(!stamina.count,'not due yet')
   recover(firstDue);ok(stamina.count===1&&stamina.next===firstDue+10800000,'exactly 3 hours')
   recover(firstDue+21601234);ok(stamina.count===3&&stamina.next===firstDue+32400000,'partial time carries')
   recover(firstDue+86400000);ok(stamina.count===5&&stamina.next===null,'full cap')
   stamina.count=0;stamina.next=firstDue
   window.setCourseUnlimited(true)
  }
  if(passed<16)act('start-'+(passed+1))
 }
}
ok(stamina.count===0,'unlimited can finish without stamina')
window.setCourseUnlimited(false)
act('finish')
ok(totalDone()===17&&screen.textContent.includes('全17レッスン完了'),'finish')
ok(!screen.textContent.includes(areas[1].name),'automatic area change')
act('areas');act('area-0')
ok(screen.querySelectorAll('.tile.done').length===17,'completed rows')
await showTreasure(0)
ok(!busy&&!record(0).claimed&&$('.staminaPanel[open]'),'bridge unavailable leaves chest unclaimed')
$('.staminaPanel[open]').close()
let requested=[],savedCourse,reply
window.webkit={messageHandlers:{
 courseProgress:{postMessage:json=>{savedCourse=JSON.parse(json)}},
 courseTreasure:{postMessage:c=>new Promise(resolve=>{requested.push(c);reply=resolve})}
}}
act('gift-0');act('gift-0')
ok(requested.length===1&&busy,'ignore repeated taps')
reply(false);await Promise.resolve()
ok(!busy&&!record(0).claimed,'dismiss before opening')
for(let c=0;c<8;c++){
 if(c%2)window.showCourseAreas()
 const previous=chapter
 act('gift-'+c)
 ok(requested.at(-1)===c&&busy&&!record(c).claimed&&savedCourse.progress[c].done===2,'request chest '+c)
 reply(true);await Promise.resolve()
 ok(chapter===previous&&record(c).claimed&&savedCourse.progress[c].claimed&&totalDone()===17,'saved chest '+c)
 if(c%2){
  ok(!$('[data-go="gift-'+c+'"]'),'removed extras entry '+c)
  act('area-0')
 }
 ok($('.chestStep.done[data-go="gift-'+c+'"]:disabled'),'claimed chest '+c)
 await showTreasure(c)
 ok(requested.length===c+2,'cannot reopen chest '+c)
 window.showCourseAreas();completeReview(c);act('list')
 ok(s.reviewed&&stamina.count===0,'review at zero')
}
delete window.webkit
window.showCourseAreas();act('finish');act('areas')
ok(s.page==='areas'&&totalDone()===17,'return to areas')
// A learner could previously start in a later topic without finishing the first.
selectChapter(2)
for(const key of Object.keys(progress))delete progress[key]
s=restore({privateContent:legacyRound(1,{pos:1})})
s.page='areas'
draw()
act('area-0')
ok(screen.querySelector('.launch [data-go="start-5"]'),'resume legacy lesson 6')
act('start-5')
ok(s.pos===4&&s.done===0&&lessonLabel()==='レッスン 6','restore legacy question')
act('menu');act('list');window.showCourseAreas();act('area-5');window.showCourseAreas();act('area-0')
ok(selected===0&&lessonState(5)==='resume','keep later checkpoint');act('start-0');act('list');act('tile-5');act('start-5')
ok(s.pos===4&&totalDone()===0,'independent saved progress')
act('menu');act('list');window.showCourseAreas()
window.webkit={messageHandlers:{courseTreasure:{postMessage:async()=>true}}}
ok(Object.keys(allChapters).length===64&&new Set(areaLessons.flat().map(l=>l.admission)).size===127,'unique course progress')
for(let a=1;a<areas.length;a++){
 stamina.count=5
 stamina.next=null
 act('area-'+a)
 ok(totalDone()===0&&totalLessons===10&&reviewID===2,'new area '+a)
 for(const group of groups()){
  ok(allChapters[group].lessons.map(l=>l.questions.length).join()==='6,6,6','lesson sizes '+group)
  for(let done=0;done<=5;done++){
   const migrated=migrateTopic({v:7,done,claimed:done>=3,reviewed:done===5},allChapters[group])
   ok(migrated.v===8&&migrated.done===[0,0,0,1,1,2][done]&&migrated.claimed===(done>=3)&&migrated.reviewed===(done===5),'migration '+group+' '+done)
  }
 }
 const legacy={v:7,done:4,claimed:true,resume:{4:{...fresh(1),id:4,pos:2,pending:[0]}}}
 const merged=restore({privateContent:legacy})
 ok(merged.done===1&&merged.resume[1].pos===6&&merged.resume[1].pending[0]===4,'merged checkpoint '+a)
 legacy.resume[4].pos=6
 ok(restore({privateContent:legacy}).resume[1].pos===7,'removed recap '+a)
 for(let i=0;i<10;i++){
  if(s.page==='list'&&selected!==i)act('tile-'+i)
  act('start-'+i)
  ok(lessonIndex()===i&&s.page==='lesson'&&$('.foe'),'start '+a+' '+i)
  if(!i){
   ok(stamina.count===4,'independent stamina '+a)
   window.setCourseUnlimited(true)
  }
  let limit=12
  while(s.page==='lesson'&&limit--){
   const q=sequence(s)[s.pos]
   if(q[2]==='intro')ok($('.studyPairs'),'guide '+i)
   else{
    ok(new Set(q[1]).size===3&&q[4]&&q[3],'valid choices '+q[0])
    act('pick'+q[2])
   }
   if(i===3&&s.pos===2){
    const resumed=restore({privateContent:JSON.parse(JSON.stringify(progress[chapter]))})
    ok(resumed.resume[1].pos===2&&resumed.resume[1].answer===0&&resumed.claimed,'resume after chest '+a)
   }
   act('next')
  }
  ok(s.page==='result'&&totalDone()===i+1,'clear '+a+' '+i)
  await returnAfterClear()
  if(i===5||i===9)ok(selected===Math.min(i+1,9),'boss destination '+a+' '+i)
  if(i%2===0){
   ok($('.chestStep.ready .rider'),'new chest '+i)
   await showTreasure(chapter)
   ok(s.claimed&&continueAt()===i+1,'claim '+i)
  }
 }
 act('finish')
 ok(screen.textContent.includes(areas[a].name),'area result '+a)
 act('areas')
 for(const group of groups()){
  completeReview(group)
  act('list');window.showCourseAreas()
 }
 window.setCourseUnlimited(false)
}
delete window.webkit
act('area-0')
ok(lessonState(5)==='resume','saved progress after all areas')
showNextArea($('.launch'))
act('area-1')
ok(area===1&&homeArea===1&&s.page==='list'&&!$('.nextArea')&&totalDone()===totalLessons,'enter next area with saved progress')
document.body.innerHTML='PASS 12 independent areas / 127 lessons / '+(passed+1)+' consecutive lessons / 110 meadow questions / 110 lessons beyond meadow / 64 reviews. Width '+innerWidth
}catch(e){document.body.innerHTML='FAIL '+e.stack+' '+e.message}

})()
