const assert = require('node:assert/strict')
const fs = require('node:fs')
const vm = require('node:vm')
const read = path => fs.readFileSync(path,'utf8')
const source = read('qml/components/SpotifyController.qml')
const calls = []
const ctx = vm.createContext({
    volumeBlocked:false, systemVolumeAvailable:true, localSelected:true, localTransport:true,
    Local:{boundedVolume: n => Math.min(100, Math.max(0, Math.round(n)))},
    phoneVolume:{setPercent: n => calls.push(['phone',n])},
    app:{deviceId:{value:'local'},showErrorMessage(){}},
    runLocal(args){calls.push(Array.from(args))},
    Spotify:{setVolume(n,opts){calls.push(['spotify', n, opts.device_id])}},
    playbackOptions:()=>({device_id:'other'})
})
for (const name of ['setVolume','setReceiverVolume']) {
    const re = new RegExp('^    function '+name+'\\([^\\n]*\\) \\{[\\s\\S]*?^    \\}','m')
    vm.runInContext(source.match(re)[0], ctx)
}
ctx.setVolume(43)
assert.deepEqual(calls.pop(),['phone',43])
ctx.volumeBlocked = true
ctx.setVolume(55)
assert.equal(calls.length,0)
ctx.volumeBlocked = false
ctx.systemVolumeAvailable = false
ctx.setVolume(61)
assert.deepEqual(calls.pop(),['volume','61'])
ctx.localTransport = false
ctx.app.deviceId.value = ''
ctx.setVolume(22)
assert.equal(calls.length,0)
ctx.localSelected = false
ctx.setVolume(67)
assert.deepEqual(calls.pop(),['spotify',67,'other'])
assert.match(read('qml/components/SoloistVolume.qml'),/onPlaybackVolumeChanged/)
assert.match(read('qml/pages/Devices.qml'),/onPlaybackVolumeChanged/)
assert.match(read('qml/components/PlaybackState.qml'),/app.controller.playbackVolume \/ 100/)
const cpp = read('src/phonevolume.cpp')
assert.match(cpp,/call == QStringLiteral\("inactive"\)/)
assert.match(cpp,/m_requested = -1/)
assert.match(cpp,/CurrentStep/)
assert.match(cpp,/m_generation/)
console.log('PASS: media volume dispatch, remote isolation, call protection and fallback')
