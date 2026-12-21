const assert=require('node:assert/strict')
const fs=require('node:fs'),vm=require('node:vm')
const read=p=>fs.readFileSync(p,'utf8')
function load(p,extra={}){const ctx=vm.createContext({...extra,console});vm.runInContext(read(p).replace(/^\.pragma library\s*/m,''),ctx);return ctx}
const Library=load('qml/LibraryState.js'), Search=load('qml/SearchCategory.js')
const plain=x=>JSON.parse(JSON.stringify(x))
const song=(id,name,artist='Singer')=>({id,name,type:'track',uri:'spotify:track:'+id,artists:[{name:artist}],album:{name:'A fine album',images:[{url:'large',width:640},{url:'medium',width:300},{url:'small',width:64}]}})
const rows=[{type:3,name:'Zebra',item:song('z','Zebra','Taylor')},{type:3,name:'Apple',item:song('a','Apple','Other')}]
assert.deepEqual(plain(Search.filterMusicRows(rows,'taylor zebra',0)).map(x=>x.name),['Zebra'])
assert.deepEqual(plain(Search.filterMusicRows(rows,'fine album',1)).map(x=>x.name),['Apple','Zebra'])
assert.equal(Search.filterMusicRows(rows,'zebra other',0).length,0)
assert.deepEqual(rows.map(x=>x.name),['Zebra','Apple'])
assert.equal(Library.artworkUrl(song('x','X').album.images,160),'medium')
assert.equal(Library.artworkUrl([{url:'small',width:64},{url:'medium',width:120}],160),'medium')
assert.equal(Library.artworkUrl([{url:'no dimensions'}],160),'no dimensions')
assert.equal(Library.artworkUrl([null,{}],160),'')
assert.equal(Library.artworkUrl({count:2,get(i){return [{url:'small',width:100},{url:'medium',width:160}][i]}},160),'medium')
assert.equal(Library.previewRows([Library.musicRow('recent',{track:song('x','X'),played_at:'today'}),Library.musicRow('recent',{track:song('x','X'),played_at:'yesterday'}),Library.musicRow('recent',{track:song('y','Y')})],4).length,2)
console.log('PASS: local multi-word searching, sorting, artwork selection and deduplicated previews')

// Actual request helper: cache only permitted music catalogue reads.
let now=1000,requests=[]
class XHR {
    constructor(){requests.push(this)}
    open(type,url){this.type=type;this.url=url}
    setRequestHeader(){}
    send(){}
    abort(){}
    getResponseHeader(){return null}
    respond(status,data){this.status=status;this.responseText=JSON.stringify(data);this.readyState=4;this.onreadystatechange()}
}
const api=load('qml/Spotify.js',{XMLHttpRequest:XHR,qsTr:s=>s,Date:{now:()=>now,parse:Date.parse}})
let result
const cb=(error,data)=>{result={error,data}}
api.setAccessToken('test-account-A')
api.getAlbum('a',{market:'GB'},cb);requests.at(-1).respond(200,{id:'a',name:'Album'})
result.data.name='changed'
api.getAlbum('a',{market:'GB'},cb)
assert.equal(requests.length,1);assert.equal(result.data.name,'Album')
api.getAlbum('a',{market:'US'},cb);requests.at(-1).respond(200,{id:'a',name:'US'})
assert.equal(requests.length,2)
now+=120001
api.getAlbum('a',{market:'GB'},cb);assert.equal(requests.length,3);requests.at(-1).respond(200,{id:'a'})
api.setAccessToken('test-account-B')
api.getAlbum('a',{market:'GB'},cb);assert.equal(requests.length,4);const old=requests.at(-1)
api.setAccessToken('test-account-C');old.respond(200,{id:'old'});assert.equal(result.error.status,401)
api.getAlbum('a',{market:'GB'},cb);assert.equal(requests.length,5);requests.at(-1).respond(403,{})
api.getAlbum('a',{market:'GB'},cb);assert.equal(requests.length,6);requests.at(-1).respond(200,{id:'new'})
api.getMySavedTracks({},cb);requests.at(-1).respond(200,{items:[]})
const before=requests.length
api.getMySavedTracks({},cb);assert.equal(requests.length,before+1);requests.at(-1).respond(200,{items:[]})
api.getSpokenDetails('chapter','chapter',cb);requests.at(-1).respond(200,{resume_point:{resume_position_ms:123}})
const spokenCount=requests.length
api.getSpokenDetails('chapter','chapter',cb);assert.equal(requests.length,spokenCount+1);requests.at(-1).respond(200,{resume_point:{resume_position_ms:456}})
assert.equal(result.data.resume_point.resume_position_ms,456)
api.search('test',['track'],{limit:10,offset:0},cb);requests.at(-1).respond(200,{tracks:{items:[]}})
const searchCount=requests.length
api.search('test',['track'],{offset:0,limit:10},cb);assert.equal(requests.length,searchCount)
api.searchSpoken('test','show',{},cb);requests.at(-1).respond(200,{shows:{items:[]}})
const spokenSearchCount=requests.length
api.searchSpoken('test','show',{},cb);assert.equal(requests.length,spokenSearchCount+1);requests.at(-1).respond(200,{shows:{items:[]}})
api.getAlbum('inflight',{},cb);const inflight=requests.at(-1);api.clearCatalogCache();inflight.respond(200,{id:'inflight'})
const clearCount=requests.length;api.getAlbum('inflight',{},cb);assert.equal(requests.length,clearCount+1);requests.at(-1).respond(200,{id:'inflight'})
for(let i=0;i<60;i++){api.getTrack('id'+i,{},cb);requests.at(-1).respond(200,{id:'id'+i})}
assert.equal(api._catalogKeys.length,48)
api.setAccessToken(null);assert.equal(api._catalogKeys.length,0)
assert.match(api.discoveryError({status:403}),/developer application/)
assert.match(api.discoveryError({status:429}),/rate limiting/)
console.log('PASS: isolated bounded catalogue cache, expiry, invalidation, rejected requests and live spoken resume metadata')

// Exercise the actual Home handlers with mocked Spotify callbacks.
const pending=[],calls=[]
const app={id:'A',hasValidToken:true,listening:{account:'A',recentEntries(){return []}}}
const home=vm.createContext({Library,Spotify:{
    getMyRecentlyPlayedTracks(o,cb){calls.push('recent');pending.push(cb)},
    getMySavedTracks(o,cb){calls.push('tracks');pending.push(cb)},
    getUserPlaylists(o,cb){calls.push('playlists');pending.push(cb)},
    discoveryError:api.discoveryError
},app,generation:0,account:'',sections:[],spokenRows:[],loading:false,dirty:true,lastLoad:0,Date:{now:()=>now},qsTr:s=>s})
vm.runInContext(read('qml/pages/Home.qml').match(/^    function \w+\([^\n]*\) \{[\s\S]*?^    \}/gm).join('\n'),home)
home.reload(true)
const stale=pending.shift()
home.reload(true)
stale(null,{items:[{track:song('old','Old')}],next:null})
assert.equal(home.sections[0].rows.length,0)
pending.shift()(null,{items:[{track:song('a','Recent'),played_at:'date'}],next:null})
assert.equal(home.sections[0].rows[0].name,'Recent')
pending.shift()({status:403})
assert.match(home.sections[1].error,/developer application/)
pending.shift()(null,{items:[{id:'p',name:'Playlist',type:'playlist',owner:{display_name:'Owner'}}],next:null})
assert.equal(home.sections[2].rows[0].name,'Playlist')
assert.equal(home.loading,false)
const callsBefore=calls.length
home.reload(false)
assert.equal(calls.length,callsBefore+1,'only failed section retries')
pending.shift()(null,{items:[],next:null})
assert.equal(home.loading,false)
app.id='B';app.listening.account='B';home.reload(false)
assert.equal(home.sections[0].rows.length,0)
pending.shift()({status:429})
assert.equal(home.loading,false)
assert.match(home.sections[2].error,/rate limiting/)
assert.match(read('qml/hutspot.qml'),/case "HomePage":\s*pageUrl = Qt.resolvedUrl\("pages\/Home.qml"\)/)
for (const p of ['qml/pages/NavigationMenu.qml','qml/components/NavigationMenuDialog.qml']) assert.match(read(p),/ShowHomePage/)
assert.match(read('hutspot.pro'),/qml\/pages\/Home.qml/)
console.log('PASS: Home request generations, cache reuse, per-section error handling and account isolation')
