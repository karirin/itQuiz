const one = selector => document.querySelector(selector)
const ok = (value, message) => { if(!value) throw Error(message) }
const act = name => {
    const button = one('[data-go="'+name+'"]')
    ok(button && !button.disabled, 'missing '+name)
    button.scrollIntoView({block:'center'})
    const rect = button.getBoundingClientRect()
    const target = document.elementFromPoint(rect.left+rect.width/2, rect.top+rect.height/2)
    ok(button.contains(target), 'covered '+name)
    button.click()
}
const rows=()=>[...document.querySelectorAll('.catalog .row')]
// macOS WebKit has no status bar or home indicator. Simulate both on the Pro Max viewport.
const safeTop=innerWidth===440?62:0
if(safeTop){
    document.documentElement.style.setProperty('--top',safeTop+'px')
    document.documentElement.style.setProperty('--bottom','34px')
}
ok(rows().length===12 && !one('.land,.tile'), 'area directory')
ok(rows().every(r=>r.scrollWidth<=r.clientWidth+1),'directory width')
const tiles=()=>[...document.querySelectorAll('.tile')].reverse()
async function enter(name){
    const screen=one('#lime-screen')
    const path=screen.getBoundingClientRect()
    const checkBattleBounds=()=>{
        const box=one('.scene').getBoundingClientRect()
        ok(box.left===path.left&&box.right===path.right,'battle width changed from map')
        ok(Math.abs(box.top)<1&&box.bottom>=innerHeight-1,'battle bounds '+box.top+'..'+box.bottom+' for '+innerHeight)
        const hud=one('.scene .hud').getBoundingClientRect()
        ok(Math.abs(hud.top-box.top-safeTop-4)<1,'battle HUD must clear the status bar exactly once')
    }
    act(name)
    if(!matchMedia('(prefers-reduced-motion: reduce)').matches){
        ok(screen.inert&&one('.lessonEntrance .token')&&document.querySelectorAll('.lessonEntrance .ring').length===3,'ripple and companion')
        checkBattleBounds()
        if(phase===0&&window.webkit?.messageHandlers?.courseFullscreen){
            const token=one('.lessonEntrance .token')
            for(let i=0;innerHeight!==818&&i<20;i++)await new Promise(resolve=>setTimeout(resolve,10))
            const landing=one('.lessonEntrance .landing')
            const landingError=()=>{
                const bird=one('.friend .bird').getBoundingClientRect()
                return Math.abs(parseFloat(landing.style.top)-bird.top-bird.height/2)
            }
            // The viewport can resize before WebKit delivers the resize event.
            // Require alignment while the original jump is still in progress.
            for(let i=0;i<20&&screen.inert&&landingError()>=1;i++)await new Promise(resolve=>setTimeout(resolve,10))
            ok(innerHeight===818&&screen.inert&&token.isConnected,'expansion interrupted the original jump')
            ok(landingError()<1,'landing did not follow expanded battle')
        }
        one('.grid button').click()
        ok(!one('.response'),'blocked input during jump')
        for(let i=0;screen.inert&&i<30;i++)await new Promise(resolve=>setTimeout(resolve,50))
    }
    ok(!screen.inert&&!one('.lessonEntrance,.arrival,.land')&&one('.friend .bird'),'clean battle after jump')
    checkBattleBounds()
}
act('area-0')
const badge=one('.staminaBadge')
ok(badge.textContent==='5 / 5','stamina survives WebKit reload and resume')
ok(badge.offsetHeight>=44&&badge.getBoundingClientRect().right<=innerWidth,'stamina button bounds')
act('stamina')
const panel=one('.staminaPanel[open]')
ok(panel&&panel.scrollWidth<=panel.clientWidth&&panel.scrollHeight<=panel.clientHeight,'stamina panel layout')
ok(one('[data-go=watch]').hidden,'recovery status')
act('closeStamina')
const artwork=getComputedStyle(one('.lview')).backgroundImage
ok(artwork.includes(windmillArtwork())&&!artwork.includes('gradient'),'uncovered meadow behind header')
ok(!one('.lbar,[data-go=tools],[data-go=try],[data-go=areas]'),'removed map buttons')
ok(one('.pathHead h2').textContent==='赤い風車の丘'&&!one('.pathHead').textContent.includes('コンピュータの仕組み'),'map heading')
for(const selector of ['.pathHead','.launch']){
    const style=getComputedStyle(one(selector))
    ok(style.backgroundColor==='rgba(0, 0, 0, 0)'&&style.backgroundImage==='none','opaque '+selector)
}
const footer=one('.launch').getBoundingClientRect()
const launch=one('.launch button')
const rect=launch.getBoundingClientRect()
ok(!one('[data-go=prev],[data-go=forward]')&&one('.launch').childElementCount===1,'single lesson action')
ok(rect.left-footer.left<=12&&footer.right-rect.right<=12&&rect.height>=44,'full width lesson action')
for(const x of [footer.left+30,footer.right-30]){
    ok(launch.contains(document.elementFromPoint(x,rect.top+rect.height/2)),'tap at lesson button edge')
}
ok(one('.rider')&&one('.pathScroll').scrollTop>0,'start position')
const pathScroll=one('.pathScroll')
const mapBounds=pathScroll.getBoundingClientRect()
const heading=one('.pathHead').getBoundingClientRect()
ok(Math.abs(mapBounds.top)<1&&Math.abs(mapBounds.bottom-innerHeight)<1,'map fills viewport behind controls')
ok(heading.top>=safeTop&&footer.bottom<=innerHeight,'controls inside safe area')
for(const layer of [one('.land'),pathScroll,one('.tiles')]){
    ok(getComputedStyle(layer).maskImage==='none','map must not fade out')
}
const pathEnd=pathScroll.scrollHeight-pathScroll.clientHeight
ok(Math.abs(pathScroll.scrollTop-pathEnd)<2,'start at bottom')
ok(tiles()[0].getBoundingClientRect().bottom<=footer.top+1,'first lesson clear of launch button')
pathScroll.scrollTop=0
ok(tiles()[16].getBoundingClientRect().top>=heading.bottom-1,'last lesson clear of heading')
const chest=one('[data-go=gift-4] .disk')
for(const y of [heading.bottom,rect.top]){
    pathScroll.scrollTop+=chest.getBoundingClientRect().top+chest.offsetHeight/2-y
    const box=chest.getBoundingClientRect()
    ok(box.top<y&&box.bottom>y&&getComputedStyle(chest).opacity==='1','chest crosses control edge')
    ok(one('.pathHead').getBoundingClientRect().top===heading.top&&launch.getBoundingClientRect().top===rect.top,'fixed map controls')
    const b=badge.getBoundingClientRect()
    ok(badge.contains(document.elementFromPoint(b.left+b.width/2,b.top+b.height/2)),'stamina stays on top')
    ok(launch.contains(document.elementFromPoint(rect.left+rect.width/2,rect.top+6)),'launch stays above path')
}
pathScroll.scrollTop=pathEnd
ok(tiles().length===17 && tiles()[3].textContent.includes('CPUの仕組みと性能'),'continuous lessons')
ok(tiles()[16].textContent.includes('レッスン 17'),'numbering')
for(const piece of document.querySelectorAll('.disk .mapBoss,.disk .bchest')){
    const box=piece.getBoundingClientRect()
    const disk=piece.parentElement.getBoundingClientRect()
    ok(box.width>=44&&Math.abs(box.left+box.width/2-disk.left-disk.width/2)<1,'centered path artwork')
    ok(box.bottom>disk.top&&box.bottom<disk.bottom,'artwork sits on disk')
}
ok(one('[data-go=gift-0]').disabled,'locked chest')
act('tile-8')
ok(getComputedStyle(one('[data-go=tile-8] .mapBoss')).visibility==='visible','selected boss visible')
act('tile-0')
if(phase===0){
    await enter('tile-0')
    ok(one('.guideCard').textContent.includes('フィッシング'),'opening guide')
    act('next')
    ok(one('.foe')&&one('.friend .bird')&&one('.prompt').textContent.includes('偽サイト'),'opening battle')
    ok(one('.bstep').textContent==='1 / 6'&&!one('.guideShade,.lbody'),'first question')
    return 'opened lesson'
}
ok(one('.tile.resume').textContent.includes('続きから'),'resume status')
await enter('start-0')
if(innerWidth<=440)ok(one('.scene').getBoundingClientRect().width===innerWidth,'side gutters')
if(innerWidth===440){
    ok(one('.grid button:last-child').getBoundingClientRect().bottom<=innerHeight-34,'home indicator overlap')
    document.documentElement.style.removeProperty('--top')
    document.documentElement.style.removeProperty('--bottom')
}
ok(one('.grid')&&one('.foe')&&one('.friend .bird')&&one('.bstep').textContent==='1 / 6','saved battle')
const choices=[...document.querySelectorAll('.grid button')]
ok(choices.length>=3,'at least three choices')
if(choices.length===3){
    const boxes=choices.map(b=>b.getBoundingClientRect())
    ok(boxes.every((box,i)=>box.height>=44&&(!i||box.top>=boxes[i-1].bottom)),'three stacked choices')
}
for(const selector of ['.foe','.bird','.grid button:last-child']){
    const box=one(selector).getBoundingClientRect()
    ok(box.width>0&&box.height>0&&box.top>=0&&box.bottom<=innerHeight+1,'offscreen '+selector+' '+box.bottom)
}
act('menu')
const menu=one('.bmenu[open]')
ok(menu.offsetWidth===Math.min(320,innerWidth-40)&&menu.scrollWidth===menu.clientWidth,'menu width')
ok(menu.querySelector('[data-go=resume]').getAttribute('aria-label')==='バトルに戻る','close button label')
for(const button of menu.querySelectorAll('button')){
    ok(button.offsetWidth>=44&&button.offsetHeight>=44&&button.scrollWidth===button.clientWidth,'menu touch target')
}
act('resume')
ok(!menu.open&&one('.bstep').textContent==='1 / 6','return to battle')
if(innerWidth===390){
    act('pick0')
    for(let i=0;!one('.response')&&i<60;i++)await new Promise(resolve=>setTimeout(resolve,75))
    ok(one('.response .result')?.textContent.startsWith('正解'),'first correct answer')
    act('next')
    ok(one('.bstep').textContent==='2 / 6'&&one('.enemyBar b').textContent==='100 / 120','second battle question')
    act('menu')
    act('again');act('next')
    ok(one('.bstep').textContent==='1 / 6'&&one('.enemyBar b').textContent==='120 / 120','restart in battle')
}
act('menu')
act('list')
window.showCourseAreas()
act('area-11')
ok(getComputedStyle(one('.lview')).backgroundImage.includes('skyCastle-'),'switched scenery')
ok(tiles().length===10 && tiles()[0].textContent.includes('画像の利用ルールの基礎'),'independent area')
ok(one('[data-go="start-0"]'),'available questions')
act('tile-1')
ok(one('[data-go=tile-1] .rider'),'select second lesson')
act('tile-0')
ok(one('[data-go=tile-0] .rider'),'reselect first lesson')
act('tile-4')
ok(one('[data-go=tile-4] .rider'),'tap')
window.showCourseAreas()
ok(rows().length===12,'back to area directory')
ok(document.documentElement.scrollWidth<=innerWidth,'width')
return 'PASS directory, independent areas, continuous lessons and saved question'
