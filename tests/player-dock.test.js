const assert = require('node:assert/strict')
const fs = require('node:fs')
const vm = require('node:vm')
const read = path => fs.readFileSync(path, 'utf8')
const panel = read('qml/components/ControlPanel.qml')
const page = read('qml/components/PlayerDockPage.qml')
const appQml = read('qml/hutspot.qml')
const pages = ['Album','Artist','GenreMood','GenreMoodPlaylist','History','NewAndFeatured',
    'Recommended','TopStuff','ContinueListening','Devices','MyStuff','NavigationMenu',
    'Playlist','Playlists','Search','SpokenAudio']

assert.match(page, /ControlPanel\s*\{[\s\S]*anchors.bottom: parent.bottom/)
assert.match(page, /hasPlayerDock: app.navigation_menu_type.value === 3/)
assert.match(page, /dockSpace: hasPlayerDock \? playerDock.height : app.dockedPanel.visibleSize/)
assert.match(page, /enabled: visible && root.status === PageStatus.Active/)
assert.match(page, /propagateComposedEvents: !hasPlayerDock/)
for (const name of pages) {
    const qml = read('qml/pages/'+name+'.qml')
    assert.match(qml, /^PlayerDockPage\s*\{/m, name)
    assert.match(qml, /height - dockSpace/, name)
    assert.ok(!qml.includes('app.dockedPanel.visibleSize'), name)
}
assert.ok(read('hutspot.pro').includes('qml/components/PlayerDockPage.qml'))
assert.match(appQml, /legacyPanel: navigation_menu_type.value === 1 \|\| navigation_menu_type.value === 2/)
assert.match(appQml, /visible: legacyPanel\s+enabled: legacyPanel/)
assert.ok(!appQml.includes('return "components/ControlPanel.qml"'))
assert.match(appQml, /function doAutoStuff\(\)\s*\{\s*return navigation_menu_type.value === 2/)

// Exercise the actual button handlers: the mini player must dispatch to the
// same controller as the full Playing page, and the menu must be centralized.
const calls = []
const controller = {
    previous(){calls.push('previous')},
    playPause(){calls.push('playPause')},
    next(){calls.push('next')}
}
const ctx = vm.createContext({app:{controller,openMainMenu(){calls.push('menu')}}})
const buttons = [...panel.matchAll(/IconButton\s*\{([\s\S]*?)\n        \}/g)]
assert.equal(buttons.length, 4)
for (const button of buttons) {
    assert.match(button[1], /width: row.itemWidth/)
    assert.match(button[1], /height: row.height/)
    const handler = button[1].match(/onClicked: (.+)/)[1]
    vm.runInContext(handler,ctx)
}
assert.deepEqual(calls,['previous','playPause','next','menu'])
assert.match(panel, /duration > 0 \?[\s\S]*Math.max\(0, Math.min\(1,/)

// Extract and execute the central menu function with a simulated PageStack.
let pushes = 0, selection = [], handler
const dialog = {objectName:'NavigationMenuDialog', selectedMenuItem:-1,
    done:{connect(cb){handler=cb}}}
const stack = {currentPage:{objectName:'SearchPage'},busy:false,
    push(){pushes++;this.currentPage=dialog;return dialog}}
const menuCtx = vm.createContext({pageStack:stack,Qt:{resolvedUrl:s=>s},
    app:{doSelectedMenuItem(index){selection.push(index)}}})
const source = appQml.match(/^    function openMainMenu\(\) \{[\s\S]*?^    \}/m)[0]
vm.runInContext(source,menuCtx)
menuCtx.openMainMenu()
menuCtx.openMainMenu()
assert.equal(pushes,1,'repeated menu tap must not push another dialog')
dialog.selectedMenuItem=4
handler()
assert.deepEqual(selection,[4])
stack.currentPage={objectName:'SearchPage'}
stack.busy=true
menuCtx.openMainMenu()
assert.equal(pushes,1,'do not push a second page while navigating')
stack.busy=false
menuCtx.openMainMenu()
assert.equal(pushes,2)
dialog.selectedMenuItem=-1
handler()
assert.deepEqual(selection,[4],'dismissed menu must not navigate')
const menu = read('qml/components/NavigationMenuDialog.qml')
assert.match(menu, /objectName: "NavigationMenuDialog"/)
assert.match(menu, /if \(closingMenu \|\| pageStack.currentPage !== menuDialog\) return/)
assert.match(menu, /closingMenu = true/)
console.log('PASS: page-local dock, independent full-height controls, central menu, duplicate-navigation guard and legacy panel isolation')


// Run the actual controller seek function in a mock QML context. The
// Web API model is intentionally stale; the active local chapter wins.
const Local = vm.createContext({})
vm.runInContext(read('qml/SoloistState.js').replace(/^\.pragma library\s*/m,''), Local)
const controllerQml = read('qml/components/SpotifyController.qml')
const seekSource = controllerQml.match(/^    function seek\(position, expectedUri\) \{[\s\S]*?^    \}/m)[0]
const requests = [], errors = [], confirmed = []
const chapter = {uri:'spotify:episode:Chapter',duration_ms:120000}
let now = 100000
const seekCtx = vm.createContext({
    Local, currentItem: chapter, canSeekCurrentItem:true, localSelected:true,
    localSeekSerial:0, playheadNow:now, pendingLocalSeek:null,
    localSnapshot:{type:'playback_state',item:{uri:chapter.uri}},
    playbackState:{item:{uri:'spotify:track:Old',duration_ms:1000},progress_ms:0},
    app:{listening:{userSeek(){},rememberConnectSeek(){}},showErrorMessage(_,error){errors.push(error)}},
    Date:{now:()=>now}, qsTr:s=>s,
    refreshPlaybackState(){}, updateLocalState(){}, seekConfirmed(position){confirmed.push(position)},
    runLocal(args,cb){requests.push({args:Array.from(args),cb})},
    Spotify:{seek(value,options,cb){requests.push({args:['remote',value],cb})}},
    playbackOptions:()=>({})
})
vm.runInContext(seekSource,seekCtx)
seekCtx.seek(85000,chapter.uri)
assert.deepEqual(requests[0].args,['seek','85000'])
assert.equal(seekCtx.pendingLocalSeek.uri,chapter.uri)
assert.equal(seekCtx.playbackState.progress_ms,85000)
assert.equal(seekCtx.pendingLocalSeek.acknowledged,false)
now+=500
requests[0].cb(null)
assert.equal(seekCtx.pendingLocalSeek.acknowledged,true)
assert.equal(seekCtx.pendingLocalSeek.until,now+8000)
seekCtx.seek(110000,'spotify:track:Old')
assert.equal(requests.length,1,'do not seek after the item changed')
seekCtx.seek(60000,chapter.uri)
seekCtx.seek(35000,chapter.uri)
requests[1].cb('stale error')
assert.equal(seekCtx.pendingLocalSeek.position,35000)
assert.equal(errors.length,0)
requests[2].cb('seek failed')
assert.equal(seekCtx.pendingLocalSeek,null)
assert.deepEqual(errors,['seek failed'])
seekCtx.localSelected=false
seekCtx.seek(120000,chapter.uri)
assert.deepEqual(requests[3].args,['remote',119999])
requests[3].cb(null)
assert.deepEqual(confirmed,[119999])
const playing = read('qml/pages/Playing.qml')
assert.match(playing,/preventStealing: true/)
assert.match(playing,/onCanceled: progressSlider.scrubbing = false/)
assert.match(playing,/if \(valid\) app.controller.seek\(target, uri\)/)
assert.match(playing,/value: progressSlider.scrubbing \? progressSlider.previewPosition : app.controller.currentPosition/)
assert.match(controllerQml,/if \(state && state.is_active\) \{[\s\S]*?updateLocalState\(state\)/)
console.log('PASS: real seek handler uses active URI, retains pending target, rejects stale actions and supports remote seeking')

const relative = controllerQml.match(/^    function seekRelative\(delta\) \{[\s\S]*?^    \}/m)[0]
vm.runInContext(relative,seekCtx)
seekCtx.localSelected=true
seekCtx.currentPosition=5000
seekCtx.seekRelative(-15000)
assert.deepEqual(requests.at(-1).args,['seek','0'])
seekCtx.currentPosition=110000
seekCtx.seekRelative(30000)
assert.deepEqual(requests.at(-1).args,['seek','120000'])
assert.match(playing,/seekRelative\(-1000 \* Spoken.skipSeconds\(app.spokenBack.value, 15\)\)/)
assert.match(playing,/seekRelative\(1000 \* Spoken.skipSeconds\(app.spokenForward.value, 30\)\)/)
console.log('PASS: spoken-audio relative seeks use the current item and clamp to its duration')
