const assert = require('node:assert/strict')
const fs = require('node:fs')
const vm = require('node:vm')
const qml = fs.readFileSync('qml/components/SpotifyController.qml','utf8')
const source = name => qml.match(new RegExp('^    function '+name+'\\([^\\n]*\\) \\{[\\s\\S]*?^    \\}','m'))[0]
let now=10000, commands=[], errors=[], refreshes=0
const playlist={uri:'spotify:playlist:Playlist'}
const controller=vm.createContext({
    pendingShuffle:null,shuffleRequestSerial:0,verifiedLocalDeviceId:'',localSelected:false,localTransport:false,localSnapshot:null,
    currentPlaying:true,currentItem:{uri:'spotify:episode:Podcast'},
    playbackState:{device:{id:'phone',name:'Phone',is_active:true},context:{uri:'spotify:show:Show'}},
    devicesModel:{count:0,get(){}},Local:{deviceName:'Jolla (Soloist)'},
    app:{accountDisconnected:false,deviceId:{value:'phone'},deviceName:{value:'Phone'},listening:{
        serial:0,userSelection(){this.serial++}},
        showErrorMessage(err,msg){errors.push({err,msg})}},
    Spotify:{play(options,cb){commands.push({type:'play',options,cb})}},
    runLocal(args,cb){commands.push({type:'local',args:Array.from(args),cb})},
    setShuffle(value,cb){commands.push({type:'shuffle',value,cb})},
    refreshPlaybackState(){refreshes++},reloadDevices(){refreshes++},
    qsTr:s=>s,Date:{now:()=>now}
})
for (const name of ['playContext','checkPendingShuffle','getDeviceId'])
    vm.runInContext(source(name),controller)
controller.playContext(playlist,true)
assert.equal(commands[0].type,'play')
assert.equal(commands[0].options.context_uri,playlist.uri)
assert.equal(commands[0].options.device_id,'phone')
commands[0].cb(null,'OK')
assert.ok(controller.pendingShuffle)
controller.checkPendingShuffle()
assert.equal(commands.length,1,'never enable shuffle on a podcast')
controller.currentItem={uri:'spotify:track:Music'}
controller.playbackState.context={uri:'spotify:playlist:Different'}
controller.checkPendingShuffle()
assert.equal(commands.length,1,'never enable shuffle on a different playlist')
controller.playbackState.context={uri:playlist.uri}
controller.checkPendingShuffle()
assert.equal(commands.at(-1).type,'shuffle')
assert.equal(controller.pendingShuffle,null)
commands.at(-1).cb({status:403})
assert.match(errors.at(-1).msg,/Playlist started/)
controller.playContext(playlist,true)
commands.at(-1).cb(null)
controller.app.listening.userSelection()
controller.checkPendingShuffle()
assert.equal(controller.pendingShuffle,null,'cancelled by new selection')
controller.playContext(playlist,true)
const prior=commands.at(-1)
controller.shuffleRequestSerial++
prior.cb(null)
assert.equal(controller.pendingShuffle,null,'a cancelled write cannot start delayed shuffle')
controller.playContext(playlist,true)
commands.at(-1).cb(null)
controller.currentItem={uri:'spotify:episode:Podcast'}
now+=13000
controller.checkPendingShuffle()
assert.equal(controller.pendingShuffle,null)
assert.match(errors.at(-1).msg,/Shuffle was not changed/)
// Local target cannot accidentally select the remote device ID.
controller.localSelected=true
controller.app.deviceName.value='Jolla (Soloist)'
controller.app.deviceId.value=''
assert.equal(controller.getDeviceId(),'')
const before=commands.length
controller.playContext(playlist,true)
assert.equal(commands.length,before)
controller.devicesModel={count:1,get(){return {id:'soloist',name:'Jolla (Soloist)'}}}
assert.equal(controller.getDeviceId(),'soloist')
controller.playContext(playlist,true)
assert.equal(commands.at(-1).options.device_id,'soloist')
commands.at(-1).cb(null)
controller.currentItem={uri:'spotify:track:Music'}
controller.localTransport=true
controller.localSnapshot={is_active:true,status:'buffering'}
controller.checkPendingShuffle()
assert.equal(commands.at(-1).type,'play')
controller.localSnapshot.status='playing'
controller.checkPendingShuffle()
assert.equal(commands.at(-1).type,'shuffle')
assert.match(fs.readFileSync('qml/pages/Playlist.qml','utf8'),/playContext\(playlist, true\)/)
assert.match(fs.readFileSync('qml/pages/Playlists.qml','utf8'),/playContext\(item, true\)/)
console.log('PASS: start playlist before shuffle, confirm track and receiver, respect cancellation and restrictions')

controller.localTransport=true
controller.app.deviceId.value=''
controller.devicesModel={count:0,get(){}}
controller.playContext(playlist,true)
assert.deepEqual(commands.at(-1).args,['play',playlist.uri])
commands.at(-1).cb(null)
controller.verifiedLocalDeviceId='alias'
controller.checkPendingShuffle()
assert.equal(commands.at(-1).type,'shuffle','learning local identity must not cancel local shuffle')
for(const name of ['playTrack','playTrackInContext'])
    vm.runInContext(source(name),controller)
controller.playTrack({uri:'spotify:track:Music'})
assert.deepEqual(commands.at(-1).args,['play','spotify:track:Music'])
controller.playTrackInContext({uri:'spotify:track:Music'},playlist,2)
assert.equal(commands.at(-1).options.device_id,'alias')
assert.equal(commands.at(-1).options.offset.position,2)
controller.localSelected=false
controller.localTransport=false
controller.app.deviceId.value='speaker'
controller.playTrack({uri:'spotify:track:Music'})
assert.equal(commands.at(-1).options.device_id,'speaker')
console.log('PASS: direct local music, verified context offset, remote routing')
