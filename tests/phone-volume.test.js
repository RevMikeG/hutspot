const assert = require('node:assert/strict')
const fs = require('node:fs')
const vm = require('node:vm')
const read = path => fs.readFileSync(path,'utf8')
const source = read('qml/components/SpotifyController.qml')
const calls = [], errors = []
const timer = () => ({restart(){this.running=true},stop(){this.running=false}})
const ctx = vm.createContext({
    localSelected:true, localTransport:true, volumeAvailable:true,
    receiverVolume:40, pendingLocalVolume:-1, volumeCommandBusy:false, volumeSession:0,
    Local:{boundedVolume: n => Math.min(100, Math.max(0, Math.round(n)))},
    phoneVolume:{percent:0,stepCount:11,callActive:false},
    observeHardwareVolume:true, lastPhoneVolume:-1,lastPhoneStepCount:0,lastPhoneRoute:-2,lastVolumeKeyAt:0,
    app:{audioOutputRoute:0,deviceId:{value:'local'},showErrorMessage(_,e){errors.push(e)},
        soloist:{control(args,cb){calls.push({args:Array.from(args),cb})}}},
    volumeSend:timer(),volumeConfirmation:timer(),localRefresh:timer(),
    updateVolume(){},
    Spotify:{setVolume(n,opts){calls.push({args:['spotify', n, opts.device_id]})}},
    playbackOptions:()=>({device_id:'other'})
})
Object.defineProperty(ctx,'playbackVolume',{get(){return ctx.localSelected && ctx.pendingLocalVolume>=0 ? ctx.pendingLocalVolume : ctx.receiverVolume}})
for (const name of ['setVolume','flushLocalVolume','cancelLocalVolume','observePhoneVolume','resetPhoneVolumeBaseline']) {
    const re = new RegExp('^    function '+name+'\\([^\\n]*\\) \\{[\\s\\S]*?^    \\}','m')
    vm.runInContext(source.match(re)[0], ctx)
}
// Zero system volume must never replace a receiver reporting 40%.
assert.equal(ctx.playbackVolume,40)
ctx.observePhoneVolume()
assert.equal(ctx.pendingLocalVolume,-1)
ctx.phoneVolume.percent=10
ctx.lastVolumeKeyAt=Date.now()
ctx.observePhoneVolume()
assert.equal(ctx.pendingLocalVolume,-1,'system change after key event is not counted twice')
ctx.lastVolumeKeyAt=0
ctx.phoneVolume.percent=20
ctx.observePhoneVolume()
assert.equal(ctx.playbackVolume,50)
ctx.setVolume(55)
ctx.setVolume(60)
ctx.flushLocalVolume()
assert.deepEqual(calls[0].args,['volume','60'])
ctx.setVolume(65)
ctx.flushLocalVolume()
assert.equal(calls.length,1,'only one receiver command in flight')
calls[0].cb(null)
ctx.flushLocalVolume()
assert.deepEqual(calls[1].args,['volume','65'])
ctx.receiverVolume=65
calls[1].cb(null)
assert.equal(ctx.pendingLocalVolume,-1)
assert.equal(ctx.playbackVolume,65)
ctx.phoneVolume.callActive=true
ctx.phoneVolume.percent=20
ctx.observePhoneVolume()
assert.equal(ctx.pendingLocalVolume,-1)
ctx.phoneVolume.callActive=false
ctx.app.audioOutputRoute=2
ctx.phoneVolume.percent=60
ctx.observePhoneVolume()
assert.equal(ctx.pendingLocalVolume,-1,'route changes establish a new baseline')
ctx.setVolume(45)
ctx.flushLocalVolume()
const stale=calls[2]
ctx.localSelected=false
ctx.localTransport=false
ctx.cancelLocalVolume()
stale.cb('stale')
assert.equal(errors.length,0)
ctx.setVolume(67)
assert.deepEqual(calls[3].args,['spotify',67,'other'])
ctx.volumeAvailable=false
ctx.setVolume(33)
assert.equal(calls.length,4,'unsupported Connect receiver cannot receive a volume request')
ctx.localSelected=true
ctx.app.deviceId.value=''
ctx.setVolume(22)
assert.equal(calls.length,4,'local selection must not fall back to Spotify')
ctx.localTransport=true
ctx.setVolume(22)
ctx.flushLocalVolume()
assert.deepEqual(calls[4].args,['volume','22'])
assert.match(source,/localSnapshot\.volume/)
assert.match(source,/volumeKeys[\s\S]*onAdjustmentRequested:/)
assert.match(read('qml/components/SoloistVolume.qml'),/onPlaybackVolumeChanged/)
assert.match(read('qml/pages/Devices.qml'),/onPlaybackVolumeChanged/)
assert.match(read('qml/components/PlaybackState.qml'),/app.controller.playbackVolume \/ 100/)
const cpp = read('src/phonevolume.cpp')
assert.match(cpp,/QStringLiteral\("Get"\)\);\s*message.setArguments\(\{volumeInterface, QStringLiteral\("CallState"\)\}\)/)
assert.doesNotMatch(cpp,/QStringLiteral\("Set"\)/)
assert.doesNotMatch(cpp,/state.value\(QStringLiteral\("CallState"\)\)/)
const keys = read('src/volumekeys.h')
assert.match(keys,/ScaleButtonResource/)
assert.match(keys,/Qt::ApplicationActive/)
assert.match(keys,/m_acquired/)
assert.match(keys,/set->release\(\)/)
console.log('PASS: receiver volume is authoritative, relative hardware changes, coalescing, stale commands, calls, routing and remote isolation')
