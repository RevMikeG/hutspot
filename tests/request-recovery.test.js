const assert = require('node:assert/strict')
const fs = require('node:fs')
const vm = require('node:vm')
let now = 1700000000000
const requests = []
class XHR {
  constructor() { requests.push(this); this.readyState = 0; this.headers = {}; this.status = 0 }
  open(type, url) { this.type = type; this.url = url }
  setRequestHeader(name, value) { this.headers[name] = value }
  getResponseHeader(name) { return name === 'Retry-After' ? this.retry : null }
  send(data) { this.body = data }
  abort() { this.aborted = true; this.respond(0, '') }
  respond(status, data, retry) { this.status = status; this.responseText = data; this.retry = retry; this.readyState = 4; this.onreadystatechange() }
}
const context = vm.createContext({ XMLHttpRequest: XHR, qsTr: s => s,
  Date: {now: () => now, parse: Date.parse}, console: {error(){}} })
vm.runInContext(fs.readFileSync('qml/Spotify.js','utf8').replace(/^\.pragma library/m,''), context)
const api = (type='GET') => ({type,url:'https://api.spotify.com/v1/me'})
const results = []
const cb = (error, data) => results.push({error,data})
context.setAccessToken('fake-token')
let pending = false
context._pendingChanged = value => { pending = value }
context._networkAvailable = false
context._performRequest(api(), cb)
assert.equal(results.pop().error.status,0)
assert.equal(requests.length,0)
context._networkAvailable = true
context._performRequest(api(), cb)
assert.equal(pending,true)
requests.at(-1).respond(429,'{}','120')
assert.equal(pending,false)
assert.equal(results.pop().error.retryAfter,120)
context._performRequest(api('PUT'), cb)
assert.equal(requests.length,1)
assert.equal(results.pop().error.status,429)
now += 119000
context._performRequest(api(), cb)
assert.equal(results.pop().error.retryAfter,1)
assert.equal(requests.length,1)
now += 1000
context._performRequest(api(), cb)
requests.at(-1).respond(200,'{"id":"user"}')
assert.equal(results.pop().data.id,'user')
assert.equal(pending,false)
assert.equal(context.retrySeconds('',now),60)
assert.equal(context.retrySeconds(new Date(now+90000).toUTCString(),now),90)
// A burst of 401s triggers only one refresh. Commands are not replayed.
let refreshes = 0
context._authRequired = () => refreshes++
context._performRequest(api('POST'),cb)
context._performRequest(api(),cb)
const before = requests.length
requests.at(-2).respond(401,'{}')
requests.at(-1).respond(401,'{}')
assert.equal(refreshes,1)
context._performRequest(api(),cb)
assert.equal(requests.length,before)
assert.equal(results.pop().error.status,401)
context.setAccessToken('new-token')
context._performRequest(api(),cb)
requests.at(-1).respond(204,'')
assert.equal(results.pop().error,null)
// A timed-out request releases its caller and aborts exactly once.
context._performRequest(api(),cb)
const hung = requests.at(-1)
const resultCount = results.length
context.expireRequests(now+31000)
assert.equal(hung.aborted,true)
assert.equal(results.length,resultCount+1)
assert.equal(results.pop().error.status,0)
assert.equal(pending,false)
hung.respond(200,'{}')
assert.equal(results.length,resultCount)
// Broken JSON is an error, not a successful empty response.
context._performRequest(api(),cb)
requests.at(-1).respond(200,'not-json')
assert.equal(results.pop().error.status,200)
// Only command-only playback endpoints accept non-JSON acknowledgements.
// Confirm the actual public API helpers set the command flag.
context.play({uris:['spotify:episode:Episode']},cb)
requests.at(-1).respond(200,'OK')
assert.equal(results.pop().error,null)
context.pause({},cb)
requests.at(-1).respond(200,'   \n')
assert.equal(results.pop().error,null)
context.setShuffle(true,{},cb)
requests.at(-1).respond(403,'{"error":{"message":"Restriction violated"}}')
assert.equal(results.pop().error.status,403)
context.getSpokenDetails('episode','Episode',cb)
requests.at(-1).respond(200,'OK')
assert.equal(results.pop().error.status,200,'metadata still requires JSON')
// Old token replies cannot populate the new account.
context._performRequest(api(),cb)
context.setAccessToken('third-token')
requests.at(-1).respond(200,'{"id":"old"}')
assert.equal(results.pop().error.status,401)
assert.equal(refreshes,1)
// Wi-Fi -> cellular handovers cancel pending disconnects.
const network = fs.readFileSync('qml/components/NetworkConnection.qml','utf8')
const fn = network.match(/^    function updateConnection\([^\n]*\) \{[\s\S]*?^    \}/m)[0]
const states={Unknown:0,Connected:1,Disconnected:2}
const n = vm.createContext({Util:{NetworkState:states}, networkConnected:0,
  connmanConnections:{wifi:0,cellular:0},disconnectDelay:{active:false,stop(){this.active=false},restart(){this.active=true}}})
vm.runInContext(fn,n)
n.updateConnection('wifi',true);n.updateConnection('cellular',false)
assert.equal(n.networkConnected,1)
n.updateConnection('wifi',false)
assert.equal(n.disconnectDelay.active,true)
n.updateConnection('cellular',true)
assert.equal(n.disconnectDelay.active,false)
assert.equal(n.networkConnected,1)
const qml = fs.readFileSync('qml/hutspot.qml','utf8')
const handler = qml.slice(qml.indexOf('    NetworkConnection {'))
assert.ok(!/Qt\.quit\(|stopManagedPlayback\(/.test(handler))
assert.match(qml,/running: !accountDisconnected[\s\S]*?if \(spotifyNetworkAvailable && \(!hasValidToken \|\| diff < 10\*60\)\) spotify\.refreshToken\(\)/)
console.log('PASS: offline gating, handover debounce, Retry-After, one-shot auth recovery, stale replies and watchdog')
// Reminders escalate once at each milestone for the same installed build.
const solo = fs.readFileSync('qml/components/Soloist.qml','utf8')
const notify = solo.match(/^    function notifyExpiry\([^\n]*\) \{[\s\S]*?^    \}/m)[0]
const notices=[]
const expiry=vm.createContext({app:{useSoloist:true,showErrorMessage(_,msg){notices.push(msg)}},
  Qt:{application:{active:true}},maintenanceBusy:false,expiryBand:0,daysRemaining:30,
  buildVersion:'build A',notifiedBuild:'',notifiedExpiryBand:-1,qsTr:s=>s.replace('%1','')})
// QString.arg is a QML extension; use a tiny test stand-in.
vm.runInContext('String.prototype.arg = function(value) { return this.replace("%1",value) }',expiry)
expiry.qsTr=vm.runInContext('(s) => s',expiry)
vm.runInContext(notify,expiry)
expiry.notifyExpiry();expiry.notifyExpiry()
assert.equal(notices.length,1)
expiry.expiryBand=1;expiry.daysRemaining=7;expiry.notifyExpiry()
assert.equal(notices.length,2)
expiry.expiryBand=2;expiry.daysRemaining=0;expiry.notifyExpiry();expiry.notifyExpiry()
assert.equal(notices.length,3)
assert.match(notices.at(-1),/expired/)
console.log('PASS: 30-day, seven-day and expiry notifications are deduplicated')
