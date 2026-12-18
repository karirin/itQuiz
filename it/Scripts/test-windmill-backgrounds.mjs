import assert from 'node:assert/strict'
import { execFileSync } from 'node:child_process'
import { cpSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { join } from 'node:path'
import { pathToFileURL } from 'node:url'

const work = mkdtempSync(join(tmpdir(), 'windmill-background-'))
try {
    const folder = join(work, 'bundle')
    cpSync('Quiz/ITBasics.bundle', folder, { recursive: true })
    const source = readFileSync(join(folder, 'course.js'), 'utf8')
    const samples = [[1, 2, 'newYear'], [1, 8, 'winter'], [4, 1, 'spring'],
        [7, 1, 'summer'], [8, 3, 'summerFestival'], [9, 1, 'autumn'],
        [10, 11, 'halloween'], [12, 8, 'christmas']]
    const periods = [[5, 'morning'], [10, 'day'], [16, 'evening'], [19, 'night']]
    const landscapes = ['fortress','mine','canal','library','workshop','castleTown','market','kingdom','future','skyCastle']
    const forestName = (theme,time) => theme==='summer'
        ? (time==='day'?'forest.jpeg':'forest-'+time+'.jpeg')
        : 'forest-'+theme+'-'+time+'.jpeg'
    for (const [, , theme] of samples) for (const [, period] of periods) {
        for (const name of [`windmill-${theme}-${period}.jpeg`, forestName(theme,period),
            ...landscapes.map(base => `${base}-${theme}-${period}.jpeg`)]) {
            assert.equal(readFileSync(join(folder,name)).readUInt16BE(0), 0xffd8, name)
        }
    }
    const checks = `
      const ok=(condition,label)=>{if(!condition)throw new Error(label)}
      const click=(key)=>{const b=screen.querySelector('[data-go="'+key+'"]');ok(b,"missing "+key+" area "+area+" "+s.page);b.click()}
      const forestName=${forestName}
      const samples=${JSON.stringify(samples)}
      const periods=${JSON.stringify(periods)}
      try {
        window.setCourseUnlimited(true)
        click('area-0')
        ok(s.page==='list'&&area===0,'enter windmill map')
        const weather=screen.querySelector('.windmillWeather')
        ok(weather && areas[0].art===windmillArtwork(),'initial backdrop')
        for(const [month,day,theme] of samples) for(const [hour,time] of periods){
          const date=new Date(2026,month-1,day,hour)
          const name='windmill-'+theme+'-'+time+'.jpeg'
          refreshWindmillWeather(date)
          ok(windmillArtwork(date)===name,'matching art '+name)
          ok(weather.dataset.theme===theme&&weather.dataset.time===time,'theme and time '+name)
          if(window.testNative)ok(window.lastPath.art===name,'native swap '+name)
          else ok(screen.firstElementChild.style.getPropertyValue('--terrain').includes(name),'web swap '+name)
        }
        ok(hillTime(new Date(2026,0,1,0))==='night'&&hillTime(new Date(2026,0,1,23,59))==='night','night across midnight')
        window.showCourseAreas()
        click('area-1')
        const forest=screen.querySelector('.seasonWeather')
        ok(forest&&forest.dataset.base==='forest'&&!screen.querySelector('.windmillWeather'),'forest base')
        for(const [month,day,theme] of samples) for(const [hour,time] of periods){
          refreshWindmillWeather(new Date(2026,month-1,day,hour))
          ok(forest.dataset.theme===theme&&forest.dataset.time===time,'forest '+theme+' '+time)
          const name=forestName(theme,time)
          ok(forest.dataset.art===name,'forest art '+name)
          ok(!forest.querySelector('.seasonTint,.hillGarland'),'no duplicate decorations')
          ok(forest.querySelector('.hillMotion,i'),'forest effects '+theme)
          if(window.testNative)ok(window.lastPath.art===name,'native forest')
          else ok(screen.firstElementChild.style.getPropertyValue('--terrain').includes(name),'web forest')
        }
        window.showCourseAreas()
        for(const [i,base] of ${JSON.stringify(landscapes)}.entries()){
          click('area-'+(i+2))
          const art=areas[i+2].art
          const verify=(parent)=>{
            const layer=screen.querySelector(parent+' .seasonWeather')
            ok(layer?.dataset.base===base,'base '+base)
            const variants=new Set()
            for(const [month,day,theme] of samples) for(const [hour,time] of periods){
              refreshWindmillWeather(new Date(2026,month-1,day,hour))
              const name=base+'-'+theme+'-'+time+'.jpeg'
              ok(layer.dataset.art===name&&layer.dataset.time===time&&layer.dataset.theme===theme,name)
              ok(!layer.hidden&&layer.querySelector('.hillMotion,i'),name+' particles')
              if(parent==='.scene')ok(layer.closest(parent).style.getPropertyValue('--field').includes(name),'battle '+name)
              else if(window.testNative)ok(window.lastPath.art===name,'native '+name)
              else ok(screen.firstElementChild.style.getPropertyValue('--terrain').includes(name),'web '+name)
              variants.add(layer.dataset.art)
            }
            ok(variants.size===32,base+' combinations '+variants.size)
          }
          verify('.land')
          window.setCourseScenery({base:'forest',time:'morning',theme:'winter'})
          ok(screen.querySelector('.seasonWeather')?.dataset.art==='forest-winter-morning.jpeg','preview forest')
          window.setCourseScenery({})
          ok(window.testNative?window.lastPath.art===art:screen.firstElementChild.style.getPropertyValue('--terrain').includes(art),'restore '+base)
          click('start-0')
          verify('.scene')
          click('menu');click('list');window.showCourseAreas()
        }
        click('area-0')
        click('start-0')
        const scene=screen.querySelector('.scene')
        const before=JSON.stringify(s)
        for(const [, ,theme] of samples) for(const [,time] of periods){
          window.setCourseScenery({base:'forest',theme,time})
          const layer=scene.querySelector('.seasonWeather')
          ok(layer.dataset.time===time&&layer.dataset.theme===theme,'battle override '+theme+time)
          ok(layer.dataset.art===forestName(theme,time),'battle art '+theme+time)
          ok(scene.style.getPropertyValue('--field').includes(layer.dataset.art),'battle image')
        }
        window.setCourseScenery({})
        ok(scene.querySelector('.windmillWeather').dataset.art===windmillArtwork(),'restore actual area')
        ok(JSON.stringify(s)===before,'preview leaves progress intact')
        document.body.append('PASS windmill 32')
      }catch(error){document.body.append('FAIL windmill '+error.message)}
    `
    for (const native of [false, true]) {
        const bridge = native ? 'window.testNative=true;window.webkit={messageHandlers:{coursePath:{postMessage(value){window.lastPath=value}}}};' : ''
        const js = bridge + source.replace(/\}\)\(\)\s*$/, () => checks + '\n})()')
        assert(js.includes(checks))
        writeFileSync(join(folder, 'course.js'), js)
        const got = execFileSync('/Applications/Google Chrome.app/Contents/MacOS/Google Chrome', [
            '--headless', '--force-prefers-reduced-motion', '--disable-background-networking',
            '--disable-extensions', '--disable-sync', '--no-first-run', '--no-default-browser-check',
            '--user-data-dir=' + join(work, 'chrome'), '--window-size=430,900',
            '--virtual-time-budget=2500', '--dump-dom', pathToFileURL(join(folder, 'index.html')).href
        ], { encoding:'utf8', stdio:['ignore','pipe','ignore'], timeout:60000, maxBuffer:6000000 })
        assert(got.includes('PASS windmill 32'), got.slice(-450))
        console.log('PASS areas 1-12, 32 combinations each through ' + (native ? 'native map bridge' : 'standalone map'))
    }
} finally {
    rmSync(work, { recursive: true, force: true })
}
