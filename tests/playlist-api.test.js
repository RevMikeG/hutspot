const assert = require('assert')
const fs = require('fs')
const vm = require('vm')
const ctx = vm.createContext({console})
vm.runInContext(fs.readFileSync('qml/Spotify.js','utf8').replace(/^\.pragma library$/m,''),ctx)
let calls = [], response
ctx._performRequest = (req, callback) => {
    calls.push(JSON.parse(JSON.stringify(req)))
    callback(null,response)
}
const get = () => calls[calls.length-1]
response = {items:[{id:'p',items:{total:1,items:[{item:{id:'t'}}]}}]}
ctx.getUserPlaylists({},(e,d)=>assert.equal(d.items[0].tracks.items[0].track.id,'t'))
assert(get().url.endsWith('/me/playlists'))
response = {items:[null,{item:{id:'t'}},{track:{id:'old'}}],next:null}
ctx.getPlaylistTracks('p',{},(e,d)=>{assert.equal(d.items[1].track.id,'t');assert.equal(d.items[2].track.id,'old')})
assert(get().url.endsWith('/playlists/p/items'))
response={id:'new',items:{total:0}}
ctx.createPlaylist('me',{name:'Test'},(e,d)=>assert.equal(d.tracks.total,0))
assert(get().url.endsWith('/me/playlists'));assert.equal(get().type,'POST')
ctx.addTracksToPlaylist('p',['spotify:track:t'],{position:2},()=>{})
assert(get().url.endsWith('/items'));assert.equal(get().postData.position,2)
ctx.reorderTracksInPlaylist('p',2,4,{snapshot_id:'abc'},()=>{})
assert.equal(get().postData.range_start,2);assert.equal(get().postData.insert_before,4)
ctx.followPlaylist('p',()=>{});assert(get().url.endsWith('/me/library'));assert.equal(get().params.uris,'spotify:playlist:p')
ctx.unfollowPlaylist('p',()=>{});assert.equal(get().type,'DELETE')
ctx.areFollowingPlaylist('p',['me'],()=>{});assert(get().url.endsWith('/me/library/contains'))
response=[true]
let count=0
ctx._performRequest=(req,cb)=>{count++;cb(null,req.params.uris.split(',').map(()=>true))}
ctx.containsMySavedTracks(Array.from({length:81},(_,i)=>String(i)),(e,d)=>{assert.equal(d.length,81)})
assert.equal(count,3)
console.log('Playlist API regression checks passed')
