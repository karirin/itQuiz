import { strict as assert } from 'node:assert'
import { execFileSync } from 'node:child_process'
import { mkdtempSync, cpSync, readFileSync, writeFileSync, rmSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { join } from 'node:path'
import { pathToFileURL } from 'node:url'
const temp = mkdtempSync(join(tmpdir(), 'basics-'))
try {
    const dir = join(temp, 'course')
    cpSync(process.argv.slice(2).find(arg=>arg!=='--home') || 'Quiz/ITBasics.bundle', dir, { recursive:true })
    const js = join(dir, 'course.js')
    const original = readFileSync(js, 'utf8')
    const home = process.argv.includes('--home')
    const test = readFileSync(home ? 'Tests/HomeLessons.js' : 'Tests/BasicsCourseLessons.js', 'utf8')
    const bridge = home ? 'window.webkit={messageHandlers:{courseHome:{postMessage(v){window.lastHome=v}},courseProgress:{postMessage(v){window.lastProgress=v}}}};\n' : ''
    // Skip visual delays so all possible lesson and retry transitions can run synchronously.
    const source = bridge + original.replace('function startImpact(){','function startImpact(){draw(true);return;')
        .replace(/\}\)\(\)\s*$/, () => test+'\n})()')
    assert(source.includes(test))
    writeFileSync(js,source)
    for (const width of (home ? [390, 440] : [1150, 500])) {
        const motion = home && width === 440
        const result = execFileSync('/Applications/Google Chrome.app/Contents/MacOS/Google Chrome',[
            '--headless', ...(motion ? [] : ['--force-prefers-reduced-motion']), '--disable-extensions','--no-first-run','--no-default-browser-check',
            '--disable-background-networking','--disable-sync','--user-data-dir='+join(temp,'chrome'),
            '--hide-scrollbars','--window-size='+width+','+(motion ? 956 : 844),'--virtual-time-budget='+(motion ? 28000 : 4000),'--dump-dom',
            pathToFileURL(join(dir,'index.html')).href
        ], { encoding:'utf8', stdio:['ignore','pipe','ignore'], timeout:90000,maxBuffer:6000000 })
        console.log(result.slice(-340))
        assert(result.includes(home ? 'PASS home' : 'PASS 12'), result.slice(-300))
    }
} finally {
    rmSync(temp,{recursive:true,force:true})
}
