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
