const assert = require('node:assert/strict')
const fs = require('node:fs')
const vm = require('node:vm')
const read = name => fs.readFileSync(name,'utf8')
const qml = read('qml/hutspot.qml')
const src = read('src/spotify.cpp')
const api = read('qml/Spotify.js')
const listening = read('qml/components/ListeningController.qml')
const local = read('qml/components/Librespot.qml')
function functionText(s,name) {
  const r = new RegExp('^    function '+name+'\\([^\\n]*\\) \\{[\\s\\S]*?^    \\}','m')
  return s.match(r)[0]
}
const events = []
const cv = (value) => ({value, sync(){events.push('sync')}})
const c = vm.createContext({
  spotify:{disconnectAccount(){events.push('disconnect')}},
  Spotify:{_accessToken:'test',_username:'test',setAccessToken(token){this._accessToken=token;events.push('clear-metadata-cache')}},
  id:'profile',uri:'spotify:user:profile',display_name:'name',product:'premium',followers:'2',
  listening:{clearStoredListeningData(){events.push('clear-listening')}},
  clearHistory(){events.push('clear-history')}, history_store:cv(['history']),
  spConnect:{stopMDNSService(){events.push('stop-discovery')}},
  search_history:cv(['past']),genre_seeds:cv(['music']),
  deviceId:cv('device'),deviceName:cv('receiver'),
  controller:{explicitlyLocal:true,selectedSpokenEntry:{},pendingLocalSeek:{},
    playbackState:{clearState(device){assert.equal(device,null);events.push('clear-player')}}},
  Qt:{quit(){events.push('quit')}}
})
vm.runInContext(functionText(qml,'disconnectSpotifyAccount'),c)
c.disconnectSpotifyAccount()
assert.equal(c.Spotify._accessToken,null)
assert.equal(c.Spotify._username,null)
assert.equal(c.id,'')
assert.equal(c.display_name,'')
assert.equal(c.deviceId.value,'')
assert.equal(c.deviceName.value,'')
assert.equal(c.search_history.value.length,0)
assert.equal(c.genre_seeds.value.length,0)
assert.equal(c.controller.explicitlyLocal,false)
assert.equal(c.controller.pendingLocalSeek,null)
assert.equal(events[0],'disconnect')
assert.equal(events.at(-1),'quit')
assert.ok(events.includes('clear-listening'))
assert.ok(events.includes('clear-metadata-cache'))
const data = vm.createContext({
  qsTr:s=>s, app:{soloist:{spokenCallback:true,finishSpoken(){events.push("cancel-pending-playback");this.spokenCallback=null}}},
  serial:5,transitioning:true,activeEntry:{},lastSample:{},resumeGuard:{},
  connectBook:{},connectLast:{},connectState:{},connectSeek:{},
  records:{old:{}},pendingQueue:[{}],progressConfig:cv('old'),queueConfig:cv('old'),
  cancelSleep(){events.push('cancel-sleep')}, clearCompletionAnchor(){}
})
vm.runInContext(functionText(listening,'clearConnectBook'),data)
vm.runInContext(functionText(listening,'clearStoredListeningData'),data)
data.clearStoredListeningData()
assert.equal(data.serial,6)
assert.ok(events.includes("cancel-pending-playback"))
assert.equal(data.transitioning,false)
assert.equal(data.progressConfig.value,'{}')
assert.equal(data.queueConfig.value,'{}')
assert.equal(data.pendingQueue.length,0)
assert.equal(data.activeEntry,null)
assert.equal(data.connectBook,null)
assert.equal(data.connectState,null)
assert.match(src,/settings_.setValue\("spotify-pkce\/signedOut", true\);\s*clearSession\(\)/)
assert.match(src,/if \(signedOut_ \|\| pending_ \|\| server_.isListening\(\)\) return;/)
assert.match(qml,/if \(accountDisconnected \|\| !spotify.isLinked\(\)\) return/)
assert.match(qml,/if \(!spotify.isLinked\(\) \|\| accountDisconnected\) \{\s*pageStack.replace\(Qt.resolvedUrl\("pages\/GuidedSetup.qml"\)/)
assert.match(qml,/if \(accountDisconnected\) return\s*listening.saveCurrent\(\)/)
assert.match(read('qml/components/SpotifyController.qml'),/localSelected: !app.accountDisconnected && Local.selectLocal/)
assert.match(read('qml/pages/Settings.qml'),/Disconnect Spotify account/)
assert.match(read('qml/pages/Settings.qml'),/Terms.qml.*privacyOnly: true/)
assert.ok(!/console\.log\(response\)|console\.log\(JSON.stringify\(environment\)\)|console\.log\("\[stdout\]|console\.log\("\[stderr\]/.test(local))
assert.ok(!/qDebug\(\).*<< userName|qDebug\(\).*<< authData/.test(read('src/connect/spconnect.cpp')))
assert.ok(!api.includes('"user-read-email"'))
assert.ok(!api.includes('"streaming"'))
assert.ok(api.includes('"user-read-playback-position"'))
console.log('PASS: explicit sign-out, local-data erasure, safe first start, credential log removal and reduced OAuth scope')
