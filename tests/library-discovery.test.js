const assert = require('node:assert/strict')
const fs = require('node:fs')
const vm = require('node:vm')
const read = path => fs.readFileSync(path,'utf8')
const load = path => {
    const ctx = vm.createContext({console})
    vm.runInContext(read(path).replace(/^\.pragma library\s*/m,''),ctx)
    return ctx
}
const L = load('qml/LibraryState.js')
const S = load('qml/SpokenAudio.js')
const Listen = load('qml/ListeningState.js')
const Util = load('qml/Util.js')
const Category = load('qml/SearchCategory.js')
const api = load('qml/Spotify.js')
const asJson = value => JSON.parse(JSON.stringify(value))
const song = (id,name) => ({id,name,type:'track',uri:'spotify:track:'+id,artists:[{name:'Singer'}],album:{images:[{url:'https://example.test/art'}]}})
const first = L.musicRow('tracks',{track:song('t1','Zebra')})
const second = L.musicRow('tracks',{track:song('t2','Apple')})
assert.equal(L.musicRow('tracks',{track:null}),null)
assert.equal(first.subtitle,'Singer')
assert.deepEqual(asJson(L.displayRows([first,second],'',1,false)).map(x=>x.name),['Apple','Zebra'])
assert.equal(L.displayRows([first,second],'singer',0,false).length,2)
assert.equal(L.displayRows([first,second],'zEB',0,false)[0].name,'Zebra')
assert.equal(L.mergeRows([first],[first,second]).length,2)
assert.equal(L.musicRow('recent',{track:song('t1','Zebra'),played_at:'a'}).key,'track:t1:a')
assert.equal(L.nextPage('tracks',{items:[null,{}],next:'next',offset:10},{offset:10}).offset,12)
assert.equal(L.nextPage('artists',{items:[{}],next:'next',cursors:{after:'abc'}},{cursor:'',offset:0}).cursor,'abc')
assert.equal(L.nextPage('artists',{items:[{}],next:'next',cursors:{after:'abc'}},{cursor:'abc',offset:0}).more,false)
assert.equal(L.nextPage('recent',{items:[{}],next:'next',cursors:{before:'123'}},{offset:0}).cursor,'123')
assert.equal(L.nextPage('tracks',{items:[{}],next:'next',offset:0},{offset:1}).more,false)
L.resetAccount('A')
L.remember('A','tracks',{rows:[first],pagination:{more:false}},1000)
assert.equal(L.cached('A','tracks',1001).rows[0].key,'track:t1')
assert.equal(L.cached('A','tracks',301000),null)
L.remember('A','tracks',{rows:[first]},302000)
assert.equal(L.cached('B','tracks',302001),null)
L.remember('A','tracks',{rows:[first]},302002)
assert.equal(L.cached('B','tracks',302003),null)
assert.equal(L.cached('A','tracks',302004),null)
const now=Date.parse('2026-12-20T12:00:00Z')
assert.equal(L.recentEpisode({release_date:'2026-12-19',release_date_precision:'day'},now),true)
assert.equal(L.recentEpisode({release_date:'2026-11-01',release_date_precision:'day'},now),false)
assert.equal(L.recentEpisode({release_date:'2026-12',release_date_precision:'month'},now),false)
assert.equal(L.recentEpisode({release_date:'2026-12-21',release_date_precision:'day'},now),false)
assert.equal(Category.spokenRequest(3,' news ').kind,'episode')
assert.equal(Category.spokenRequest(0,'music'),null)
console.log('PASS: normalized library rows, sorting, filtering, cursor paging, account-isolated expiring cache and episode dates')

// Test the actual current API request mappings rather than a simulated success UI.
let request
api._performRequest = (r,cb)=>{request=r;cb(null,r.params && r.params.uris ? r.params.uris.split(',').map(()=>true) : [])}
api.addToMySavedAlbums(['a'],()=>{});assert.equal(request.url,'https://api.spotify.com/v1/me/library');assert.equal(request.type,'PUT');assert.equal(request.params.uris,'spotify:album:a')
api.removeFromMySavedAlbums(['a'],()=>{});assert.equal(request.type,'DELETE')
api.followArtists(['b'],()=>{});assert.equal(request.params.uris,'spotify:artist:b');assert.equal(request.type,'PUT')
api.unfollowArtists(['b'],()=>{});assert.equal(request.type,'DELETE')
api.isFollowingArtists(['b'],(err,res)=>{assert.equal(err,null);assert.equal(res[0],true)});assert.equal(request.url,'https://api.spotify.com/v1/me/library/contains')
api.containsMySavedAlbums(['a'],(err,res)=>assert.equal(res[0],true));assert.equal(request.params.uris,'spotify:album:a')
api.getFollowedArtists({limit:50,after:'a'},()=>{});assert.equal(request.params.after,'a');assert.equal(request.params.type,'artist')
api.getMyRecentlyPlayedTracks({limit:50,before:'123'},()=>{});assert.equal(request.params.before,'123')
console.log('PASS: current Spotify library endpoints and cursor parameters')

function funcs(path) {
    return read(path).match(/^    function \w+\([^\n]*\) \{[\s\S]*?^    \}/gm).join('\n')
}
function model() {
    const m={rows:[],clear(){this.rows=[]},append(r){this.rows.push(r)},get(i){return this.rows[i]},setProperty(i,k,v){this.rows[i][k]=v}}
    Object.defineProperty(m,'count',{get(){return this.rows.length}})
    return m
}
const pending=[], calls=[]
const app={id:'A',hasValidToken:true}
let requests = {
    discoveryError(error){return error && error.status === 429 ? 'Spotify is rate limiting requests.' : 'Could not load this library section.'},
    getMySavedTracks(options,cb){calls.push(['tracks',options]);pending.push(cb)},
    getFollowedArtists(options,cb){calls.push(['artists',options]);pending.push(cb)},
    getSavedSpoken(kind,options,cb){calls.push([kind,options]);pending.push(cb)},
    getSpokenChildren(kind,id,options,cb){calls.push([kind,id,options]);pending.push(cb)}
}
const page = vm.createContext({console,Library:L,Spoken:S,Listen,Util,Spotify:requests,app,
    category:'tracks',rows:[],pagination:{offset:0,cursor:'',more:true}, loading:false,
    generation:0,dirty:false,feedback:'',failedShows:0,loadAccount:'',filterText:'',sortOrder:0,
    results:model(),qsTr:s=>s,Date:{now:()=>now}})
vm.runInContext(funcs('qml/pages/MyStuff.qml'),page)
page.reload(true)
const outdated = pending.shift()
page.reload(true)
outdated(null,{items:[{track:song('old','Old')}],next:null})
assert.equal(page.results.count,0)
pending.shift()(null,{items:[null,{track:song('new','Newest')}],next:'next',offset:0})
assert.equal(page.results.count,1)
assert.equal(page.pagination.offset,2)
page.append()
assert.equal(calls.at(-1)[1].offset,2)
pending.shift()(null,{items:[{track:song('next','Next')}],next:null,offset:2})
assert.equal(page.results.count,2)
const callsBefore=calls.length
page.reload(false)
assert.equal(calls.length,callsBefore)
assert.equal(page.results.count,2)
app.id='B'
page.reload(false)
assert.equal(page.results.count,0)
pending.shift()(null,{items:[],next:null})
page.category='artists'
page.reload(true)
pending.shift()(null,{artists:{items:[{id:'artist',type:'artist',name:'An Artist'}],next:'next',cursors:{after:'artist'}}})
page.append()
assert.equal(calls.at(-1)[1].after,'artist')
pending.shift()(null,{artists:{items:[],next:null}})
page.category='episodes'
page.reload(true)
assert.equal(calls.at(-1)[0],'audiobook','build the book index before showing episodes')
pending.shift()(null,{items:[{id:'bookAlias',type:'show',name:'Book',uri:'spotify:show:bookAlias'}],next:null})
assert.equal(calls.at(-1)[1].limit,5)
pending.shift()(null,{items:[
    {show:{id:'bookAlias',type:'show',name:'Book',uri:'spotify:show:bookAlias'}},
    {show:{id:'show1',type:'show',name:'Show',uri:'spotify:show:show1'}}
],next:'next',offset:0})
assert.equal(calls.at(-1)[1],'show1')
assert.equal(calls.at(-1)[2].limit,10)
pending.shift()(null,{items:[
    {id:'ep1',type:'episode',name:'New ep',uri:'spotify:episode:ep1',release_date:'2026-12-19',release_date_precision:'day'},
    {id:'ep2',type:'episode',name:'Old ep',uri:'spotify:episode:ep2',release_date:'2026-10-22',release_date_precision:'day'}]})
assert.equal(page.results.count,1)
assert.equal(JSON.parse(page.results.get(0).payload).entry.parentId,'show1')
assert.equal(page.pagination.offset,2)
page.append()
pending.shift()(null,{items:[{show:{id:'show2',type:'show',name:'Show 2',uri:'spotify:show:show2'}}],next:'more',offset:2})
pending.shift()({status:429})
assert.equal(page.loading,false)
assert.equal(page.pagination.offset,2)
assert.match(page.feedback,/rate limiting/)
console.log('PASS: live library controller pagination, stale replies, cache reuse, isolated account, episode batches and retry on rate limit')

// Real Search.qml handler: caps API limit, discards stale results, tracks raw
// offsets even when Spotify returns null items and uses the submitted query.
const searchRequests=[]
const searchModel=model()
const search = vm.createContext({console,Util,SearchCategory:Category,Spotify:{
    search(q,t,o,cb){searchRequests.push({q,t,o,cb})},
    containsLibraryIds(type,ids,cb){cb(null,ids.map(()=>true))}
},app:{id:'A',hasValidToken:true,query_for_market:{value:false},spotifyDataCache:{
    isAlbumSaved(){return false},isArtistFollowed(){return false},isPlaylistFollowed(){return false}
}},searchCategory:0,_itemClass:3,submittedMusicQuery:'',_loading:false,showBusy:false,searchModel,
    moreAvailable:false,musicGeneration:0,nextOffset:0,searchError:'',favoriteRevision:0,loadedRows:[],filterText:'',sortOrder:0,qsTr:s=>s})
vm.runInContext(funcs('qml/pages/Search.qml'),search)
search.refresh('first')
search.refresh('second')
searchRequests[0].cb(null,{tracks:{items:[song('stale','Stale')],next:null}})
assert.equal(searchModel.count,0)
searchRequests[1].cb(null,{tracks:{items:[null,song('t1','Fresh')],next:'more'}})
assert.equal(searchModel.count,1)
assert.equal(searchModel.get(0).saved,true)
search.append()
assert.equal(searchRequests[2].o.offset,2)
assert.equal(searchRequests[2].o.limit,10)
assert.equal(searchRequests[2].q,'second*')
searchRequests[2].cb(null,{tracks:{items:[],next:null}})
assert.equal(search.moreAvailable,false)
search.filterText='no match';search.rebuildResults();assert.equal(searchModel.count,0)
search.applyFavoriteValues(3,['t1'],[false]);search.filterText='Fresh';search.rebuildResults()
assert.equal(searchModel.count,1);assert.equal(searchModel.get(0).saved,false)
console.log('PASS: real search handler stable submitted queries, API limits, raw offsets, favorites and stale responses')
