/**
 * Code copied from https://github.com/JMPerez/spotify-web-api-js
 */


.pragma library

var _baseUri = 'https://api.spotify.com/v1';
var _accessToken = null;
var _username = null;
var _networkAvailable = true;
var _retryAfterUntil = 0;
var _rejectedToken = null;
var _authRequired = null;
var _pendingChanged = null;
var _pendingRequests = [];

// Bounded, short-lived music catalogue cache. No account library, playback,
// queue, spoken resume metadata, authentication or write requests are cached.
// Store serialized snapshots so a caller cannot mutate the cached response.
var _catalogCache = {};
var _catalogKeys = [];
var _catalogGeneration = 0;
var _catalogToken = null;
var _catalogTtl = 120000;
var _catalogLimit = 48;

function clearCatalogCache() {
    _catalogCache = {};
    _catalogKeys = [];
    ++_catalogGeneration;
    _catalogToken = _accessToken;
}

function catalogueKey(requestData) {
    if ((requestData.type || 'GET') !== 'GET' || requestData.playbackCommand) return '';
    var url = String(requestData.url || '');
    if (url.indexOf(_baseUri + '/') !== 0) return '';
    var path = url.slice(_baseUri.length);
    var params = requestData.params || {};
    var allowed = /^\/(?:albums(?:\/[A-Za-z0-9]+(?:\/tracks)?)?|artists(?:\/[A-Za-z0-9]+(?:\/(?:albums|top-tracks|related-artists))?)?|tracks(?:\/[A-Za-z0-9]+)?|browse\/new-releases)$/.test(path);
    if (path === '/search') {
        // Do not cache spoken searches (their resume fields may change).
        allowed = /^(?:album|artist|playlist|track)(?:,(?:album|artist|playlist|track))*$/.test(String(params.type || ''));
    }
    if (!allowed) return '';
    var ordered = Object.keys(params).sort().map(function(key) {
        return encodeURIComponent(key) + '=' + encodeURIComponent(params[key]);
    });
    return path + '?' + ordered.join('&');
}

function readCatalogue(key, now) {
    var hit = key && _catalogCache[key];
    if (!hit) return null;
    var index = _catalogKeys.indexOf(key);
    if (index !== -1) _catalogKeys.splice(index,1);
    if (now >= hit.expires) { delete _catalogCache[key]; return null; }
    _catalogKeys.push(key);
    return JSON.parse(hit.body);
}

function rememberCatalogue(key, body, now, generation) {
    if (!key || generation !== _catalogGeneration || !body || body.length > 250000) return;
    var old = _catalogKeys.indexOf(key);
    if (old !== -1) _catalogKeys.splice(old,1);
    _catalogKeys.push(key);
    _catalogCache[key] = {body:body,expires:now+_catalogTtl};
    while (_catalogKeys.length > _catalogLimit) delete _catalogCache[_catalogKeys.shift()];
}

// Use clear, actionable messages for optional discovery/library requests.
// Keep transport errors distinct; this never turns a failed request into success.
function discoveryError(error, fallback) {
    var status = error && Number(error.status);
    if (status === 401) return qsTr("Spotify sign-in expired. Wait for reconnection or sign in again from Settings.");
    if (status === 403 || status === 404) return qsTr("Spotify does not provide this feature or item to your account or developer application.");
    if (status === 429) return qsTr("Spotify is rate limiting requests. Please try again later.");
    if (error && status === 0) return qsTr("Could not reach Spotify. Check your connection and try again.");
    return fallback || qsTr("Could not load Spotify results. Try again.");
}

function trackRequest(entry) {
    _pendingRequests.push(entry);
    if (_pendingChanged) _pendingChanged(true);
}

function untrackRequest(entry) {
    var index = _pendingRequests.indexOf(entry);
    if (index !== -1) _pendingRequests.splice(index, 1);
    if (_pendingChanged) _pendingChanged(_pendingRequests.length > 0);
}

function expireRequests(now) {
    _pendingRequests.slice().forEach(function(entry) {
        if (entry.deadline <= now) entry.expire();
    });
}

function setAccessToken(token) {
    var changed = _accessToken !== token;
    _accessToken = token;
    if (changed || !token) clearCatalogCache();
    _rejectedToken = null;
}

function isTokenRejected() {
    return !!_accessToken && _rejectedToken === _accessToken;
}

function retrySeconds(header, now) {
    var value = String(header || '').trim();
    if (/^\d+$/.test(value) && isFinite(Number(value)))
        return Math.max(1, Number(value));
    if (value) {
        var date = Date.parse(value);
        if (isFinite(date) && date > now) return Math.ceil((date - now) / 1000);
    }
    return 60;
}

function rateLimitError(now) {
    return {status: 429, retryAfter: Math.max(1, Math.ceil((_retryAfterUntil - now) / 1000)),
        message: qsTr("Spotify is temporarily limiting requests. Try again later.")};
}

var scopes_array = [
  "user-library-modify",
  "user-follow-modify",
  "playlist-read-collaborative",
  "playlist-read-private",
  "playlist-modify-private",
  "playlist-modify-public",
  "user-read-recently-played",
  "user-read-private",
  "user-modify-playback-state",
  "user-read-playback-state",
  "user-read-currently-playing",
  "user-read-playback-position",
  "user-library-read",
  "user-follow-read",
  "user-top-read",
];
var _scope = scopes_array.join(" ");


//
// Request Stuff
//

function _extend() {
  var args = Array.prototype.slice.call(arguments);
  var target = args[0];
  var objects = args.slice(1);
  target = target || {};
  objects.forEach(function(object) {
    for (var j in object) {
      if (object.hasOwnProperty(j)) {
        target[j] = object[j];
      }
    }
  });
  return target;
}


function _buildUrl(url, parameters) {
  var qs = '';
  for (var key in parameters) {
    if (parameters.hasOwnProperty(key)) {
      var value = parameters[key];
      qs += encodeURIComponent(key) + '=' + encodeURIComponent(value) + '&';
    }
  }
  if (qs.length > 0) {
    // chop off last '&'
    qs = qs.substring(0, qs.length - 1);
    url = url + '?' + qs;
  }
  return url;
}

function _performRequest(requestData, callback) {
    var cb = typeof callback === 'function' ? callback : function() {};
    var token = _accessToken;
    var now = Date.now();
    if (!_networkAvailable) {
        cb({status: 0, message: qsTr("No network connection. Try again when connected.")});
        return;
    }
    if (_retryAfterUntil > now) { cb(rateLimitError(now)); return; }
    if (!token || isTokenRejected()) {
        cb({status: 401, message: qsTr("Spotify sign-in is unavailable or refreshing. Try again shortly.")});
        return;
    }
    if (_catalogToken !== token) clearCatalogCache();
    var cacheKey = catalogueKey(requestData), cacheGeneration = _catalogGeneration;
    var cached = readCatalogue(cacheKey, now);
    if (cached !== null) { cb(null,cached); return; }
    var req = new XMLHttpRequest();
    var type = requestData.type || 'GET';
    var finished = false;
    var entry = {deadline: now + 30000, expire: function() {
        if (finished) return;
        try { fail({status: 0, message: qsTr("Spotify request timed out. Try again.")}); }
        finally { req.abort(); }
    }};
    function finish(error, data) {
        if (finished) return;
        finished = true;
        untrackRequest(entry);
        cb(error, data);
    }
    function fail(issue) { finish(issue); }
    try {
        req.open(type, _buildUrl(requestData.url, requestData.params));
        req.setRequestHeader('Authorization', 'Bearer ' + token);
        if (requestData.contentType || requestData.postData)
            req.setRequestHeader('Content-Type', requestData.contentType || 'application/json');
        req.onreadystatechange = function() {
            if (req.readyState !== 4 || finished) return;
            // Never apply a reply to a different or disconnected account.
            // A token change may also be a refresh, so conservatively request a reload.
            if (token !== _accessToken) {
                fail({status: 401, message: qsTr("Spotify session changed. Reload and try again.")});
                return;
            }
            if (req.status === 429) {
                var header = '';
                try { header = req.getResponseHeader('Retry-After'); } catch (e) {}
                var time = Date.now();
                _retryAfterUntil = Math.max(_retryAfterUntil, time + retrySeconds(header, time) * 1000);
                fail(rateLimitError(time));
                return;
            }
            if (req.status === 401) {
                // Refresh only once for a rejected token. Never replay writes or
                // transport actions, since their outcome may be ambiguous.
                if (_rejectedToken !== token) {
                    _rejectedToken = token;
                    if (_authRequired) _authRequired();
                }
                fail({status: 401, message: qsTr("Spotify sign-in expired. Reconnecting…")});
                return;
            }
            if (req.status === 0) {
                fail({status: 0, message: qsTr("Could not reach Spotify. Check your connection.")});
                return;
            }
            // Playback commands do not return a JSON resource. A successful
            // HTTP acknowledgement may have an empty, whitespace-only or
            // plain-text body. Only opt-in command endpoints may ignore it.
            if (requestData.playbackCommand && req.status >= 200 && req.status < 300) {
                finish(null, '');
                return;
            }
            var data = null;
            var body = String(req.responseText || '').trim();
            try { data = body ? JSON.parse(body) : ''; }
            catch (e) {
                fail({status: req.status, message: qsTr("Spotify returned an unreadable response.")});
                return;
            }
            if (req.status >= 200 && req.status < 300) {
                if (data && typeof data === "object") rememberCatalogue(cacheKey, body, Date.now(), cacheGeneration);
                finish(null, data);
            } else {
                var issue = {status: req.status, message: qsTr("Spotify request failed")};
                if (data && data.error && typeof data.error === 'object')
                    issue.message = data.error.message || issue.message;
                fail(issue);
                console.error("Spotify request status: " + issue.status);
            }
        };
        var postData = null;
        if (type !== 'GET' && requestData.postData)
            postData = requestData.contentType === 'image/jpeg' ? requestData.postData : JSON.stringify(requestData.postData);
        trackRequest(entry);
        req.send(postData);
    } catch (e) {
        // Do not print URLs, headers, bodies or raw exception details.
        if (!finished) fail({status: 0, message: qsTr("Could not send the Spotify request.")});
        else throw e;
    }
}

function _checkParamsAndPerformRequest(requestData, options, callback, optionsAlwaysExtendParams) {
  var opt = {};
  var cb = null;

  if (typeof options === 'object') {
    opt = options;
    cb = callback;
  } else if (typeof options === 'function') {
    cb = options;
  }

  // options extend postData, if any. Otherwise they extend parameters sent in the url
  var type = requestData.type || 'GET';
  if (type !== 'GET' && requestData.postData && !optionsAlwaysExtendParams) {
    requestData.postData = _extend(requestData.postData, opt);
  } else {
    requestData.params = _extend(requestData.params, opt);
  }
  return _performRequest(requestData, cb);
}

//
// Spotify API
//

/**
 * Fetches information about the current user.
 * See [Get Current User's Profile](https://developer.spotify.com/web-api/get-current-users-profile/) on
 * the Spotify Developer site for more information about the endpoint.
 *
 * @param {Object} options A JSON object with options that can be passed
 * @param {function(Object,Object)} callback An optional callback that receives 2 parameters. The first
 * one is the error object (null if no error), and the second is the value if the request succeeded.
 * @return {Object} Null if a callback is provided, a `Promise` object otherwise
 */
function getMe(options, callback) {
  var requestData = {
    url: _baseUri + '/me'
  };
  return _checkParamsAndPerformRequest(requestData, options, callback);
};

/**
 * Fetches current user's saved tracks.
 * See [Get Current User's Saved Tracks](https://developer.spotify.com/web-api/get-users-saved-tracks/) on
 * the Spotify Developer site for more information about the endpoint.
 *
 * @param {Object} options A JSON object with options that can be passed
 * @param {function(Object,Object)} callback An optional callback that receives 2 parameters. The first
 * one is the error object (null if no error), and the second is the value if the request succeeded.
 * @return {Object} Null if a callback is provided, a `Promise` object otherwise
 */
function getMySavedTracks(options, callback) {
  var requestData = {
    url: _baseUri + '/me/tracks'
  };
  return _checkParamsAndPerformRequest(requestData, options, callback);
};

/**
 * Adds a list of tracks to the current user's saved tracks.
 * See [Save Tracks for Current User](https://developer.spotify.com/web-api/save-tracks-user/) on
 * the Spotify Developer site for more information about the endpoint.
 *
 * @param {Array<string>} trackIds The ids of the tracks. If you know their Spotify URI it is easy
 * to find their track id (e.g. spotify:track:<here_is_the_track_id>)
 * @param {Object} options A JSON object with options that can be passed
 * @param {function(Object,Object)} callback An optional callback that receives 2 parameters. The first
 * one is the error object (null if no error), and the second is the value if the request succeeded.
 * @return {Object} Null if a callback is provided, a `Promise` object otherwise
 */
function addToMySavedTracks(trackIds, options, callback) {
    return setSpokenSaved(trackIds.map(function(id) { return 'spotify:track:' + id }).join(','), true,
                          typeof options === 'function' ? options : callback)
}

/**
 * Remove a list of tracks from the current user's saved tracks.
 * See [Remove Tracks for Current User](https://developer.spotify.com/web-api/remove-tracks-user/) on
 * the Spotify Developer site for more information about the endpoint.
 *
 * @param {Array<string>} trackIds The ids of the tracks. If you know their Spotify URI it is easy
 * to find their track id (e.g. spotify:track:<here_is_the_track_id>)
 * @param {Object} options A JSON object with options that can be passed
 * @param {function(Object,Object)} callback An optional callback that receives 2 parameters. The first
 * one is the error object (null if no error), and the second is the value if the request succeeded.
 * @return {Object} Null if a callback is provided, a `Promise` object otherwise
 */
function removeFromMySavedTracks(trackIds, options, callback) {
    return setSpokenSaved(trackIds.map(function(id) { return 'spotify:track:' + id }).join(','), false,
                          typeof options === 'function' ? options : callback)
}

/**
 * Checks if the current user's saved tracks contains a certain list of tracks.
 * See [Check Current User's Saved Tracks](https://developer.spotify.com/web-api/check-users-saved-tracks/) on
 * the Spotify Developer site for more information about the endpoint.
 *
 * @param {Array<string>} trackIds The ids of the tracks. If you know their Spotify URI it is easy
 * to find their track id (e.g. spotify:track:<here_is_the_track_id>)
 * @param {Object} options A JSON object with options that can be passed
 * @param {function(Object,Object)} callback An optional callback that receives 2 parameters. The first
 * one is the error object (null if no error), and the second is the value if the request succeeded.
 * @return {Object} Null if a callback is provided, a `Promise` object otherwise
 */
function containsMySavedTracks(trackIds, options, callback) {
    if (typeof options === 'function') callback = options
    var values = []
    function next(offset) {
        if (offset >= trackIds.length) { callback(null, values); return }
        var uris = trackIds.slice(offset, offset + 40).map(function(id) { return 'spotify:track:' + id })
        spokenLibraryContains(uris.join(','), function(error, data) {
            if (error || !Array.isArray(data)) { callback(error || {message: 'Invalid library response'}); return }
            values = values.concat(data)
            next(offset + uris.length)
        })
    }
    next(0)
}

/**
 * Get a list of the albums saved in the current Spotify user's "Your Music" library.
 * See [Get Current User's Saved Albums](https://developer.spotify.com/web-api/get-users-saved-albums/) on
 * the Spotify Developer site for more information about the endpoint.
 *
 * @param {Object} options A JSON object with options that can be passed
 * @param {function(Object,Object)} callback An optional callback that receives 2 parameters. The first
 * one is the error object (null if no error), and the second is the value if the request succeeded.
 * @return {Object} Null if a callback is provided, a `Promise` object otherwise
 */
function getMySavedAlbums(options, callback) {
  var requestData = {
    url: _baseUri + '/me/albums'
  };
  return _checkParamsAndPerformRequest(requestData, options, callback);
};

/**
 * Save one or more albums to the current user's "Your Music" library.
 * See [Save Albums for Current User](https://developer.spotify.com/web-api/save-albums-user/) on
 * the Spotify Developer site for more information about the endpoint.
 *
 * @param {Array<string>} albumIds The ids of the albums. If you know their Spotify URI, it is easy
 * to find their album id (e.g. spotify:album:<here_is_the_album_id>)
 * @param {Object} options A JSON object with options that can be passed
 * @param {function(Object,Object)} callback An optional callback that receives 2 parameters. The first
 * one is the error object (null if no error), and the second is the value if the request succeeded.
 * @return {Object} Null if a callback is provided, a `Promise` object otherwise
 */
function addToMySavedAlbums(albumIds, options, callback) {
    return setSpokenSaved(albumIds.map(function(id) { return 'spotify:album:' + id }).join(','), true,
                          typeof options === 'function' ? options : callback)
}

/**
 * Remove one or more albums from the current user's "Your Music" library.
 * See [Remove Albums for Current User](https://developer.spotify.com/web-api/remove-albums-user/) on
 * the Spotify Developer site for more information about the endpoint.
 *
 * @param {Array<string>} albumIds The ids of the albums. If you know their Spotify URI, it is easy
 * to find their album id (e.g. spotify:album:<here_is_the_album_id>)
 * @param {Object} options A JSON object with options that can be passed
 * @param {function(Object,Object)} callback An optional callback that receives 2 parameters. The first
 * one is the error object (null if no error), and the second is the value if the request succeeded.
 * @return {Object} Null if a callback is provided, a `Promise` object otherwise
 */
function removeFromMySavedAlbums(albumIds, options, callback) {
    return setSpokenSaved(albumIds.map(function(id) { return 'spotify:album:' + id }).join(','), false,
                          typeof options === 'function' ? options : callback)
}

/**
 * Check if one or more albums is already saved in the current Spotify user's "Your Music" library.
 * See [Check User's Saved Albums](https://developer.spotify.com/web-api/check-users-saved-albums/) on
 * the Spotify Developer site for more information about the endpoint.
 *
 * @param {Array<string>} albumIds The ids of the albums. If you know their Spotify URI, it is easy
 * to find their album id (e.g. spotify:album:<here_is_the_album_id>)
 * @param {Object} options A JSON object with options that can be passed
 * @param {function(Object,Object)} callback An optional callback that receives 2 parameters. The first
 * one is the error object (null if no error), and the second is the value if the request succeeded.
 * @return {Object} Null if a callback is provided, a `Promise` object otherwise
 */
function containsMySavedAlbums(albumIds, options, callback) {
    return containsLibraryIds('album', albumIds, typeof options === 'function' ? options : callback)
}

/**
 * Get the current user’s top artists based on calculated affinity.
 * See [Get a User’s Top Artists](https://developer.spotify.com/web-api/get-users-top-artists-and-tracks/) on
 * the Spotify Developer site for more information about the endpoint.
 *
 * @param {Object} options A JSON object with options that can be passed
 * @param {function(Object,Object)} callback An optional callback that receives 2 parameters. The first
 * one is the error object (null if no error), and the second is the value if the request succeeded.
 * @return {Object} Null if a callback is provided, a `Promise` object otherwise
 */
function getMyTopArtists(options, callback) {
  var requestData = {
    url: _baseUri + '/me/top/artists'
  };
  return _checkParamsAndPerformRequest(requestData, options, callback);
};

/**
 * Get the current user’s top tracks based on calculated affinity.
 * See [Get a User’s Top Tracks](https://developer.spotify.com/web-api/get-users-top-artists-and-tracks/) on
 * the Spotify Developer site for more information about the endpoint.
 *
 * @param {Object} options A JSON object with options that can be passed
 * @param {function(Object,Object)} callback An optional callback that receives 2 parameters. The first
 * one is the error object (null if no error), and the second is the value if the request succeeded.
 * @return {Object} Null if a callback is provided, a `Promise` object otherwise
 */
function getMyTopTracks(options, callback) {
  var requestData = {
    url: _baseUri + '/me/top/tracks'
  };
  return _checkParamsAndPerformRequest(requestData, options, callback);
};

/**
 * Get tracks from the current user’s recently played tracks.
 * See [Get Current User’s Recently Played Tracks](https://developer.spotify.com/web-api/web-api-personalization-endpoints/get-recently-played/) on
 * the Spotify Developer site for more information about the endpoint.
 *
 * @param {Object} options A JSON object with options that can be passed
 * @param {function(Object,Object)} callback An optional callback that receives 2 parameters. The first
 * one is the error object (null if no error), and the second is the value if the request succeeded.
 * @return {Object} Null if a callback is provided, a `Promise` object otherwise
 */
function getMyRecentlyPlayedTracks(options, callback) {
  var requestData = {
    url: _baseUri + '/me/player/recently-played'
  };
  return _checkParamsAndPerformRequest(requestData, options, callback);
};

/**
 * Adds the current user as a follower of one or more other Spotify users.
 * See [Follow Artists or Users](https://developer.spotify.com/web-api/follow-artists-users/) on
 * the Spotify Developer site for more information about the endpoint.
 *
 * @param {Array<string>} userIds The ids of the users. If you know their Spotify URI it is easy
 * to find their user id (e.g. spotify:user:<here_is_the_user_id>)
 * @param {function(Object,Object)} callback An optional callback that receives 2 parameters. The first
 * one is the error object (null if no error), and the second is an empty value if the request succeeded.
 * @return {Object} Null if a callback is provided, a `Promise` object otherwise
 */
function followUsers(userIds, callback) {
  var requestData = {
    url: _baseUri + '/me/following/',
    type: 'PUT',
    params: {
      ids: userIds.join(','),
      type: 'user'
    }
  };
  return _checkParamsAndPerformRequest(requestData, callback);
};

/**
 * Adds the current user as a follower of one or more artists.
 * See [Follow Artists or Users](https://developer.spotify.com/web-api/follow-artists-users/) on
 * the Spotify Developer site for more information about the endpoint.
 *
 * @param {Array<string>} artistIds The ids of the artists. If you know their Spotify URI it is easy
 * to find their artist id (e.g. spotify:artist:<here_is_the_artist_id>)
 * @param {function(Object,Object)} callback An optional callback that receives 2 parameters. The first
 * one is the error object (null if no error), and the second is an empty value if the request succeeded.
 * @return {Object} Null if a callback is provided, a `Promise` object otherwise
 */
function followArtists(artistIds, callback) {
    return setSpokenSaved(artistIds.map(function(id) { return 'spotify:artist:' + id }).join(','), true, callback)
}

/**
 * Add the current user as a follower of one playlist.
 * See [Follow a Playlist](https://developer.spotify.com/web-api/follow-playlist/) on
 * the Spotify Developer site for more information about the endpoint.
 *
 * @param {string} playlistId The id of the playlist. If you know the Spotify URI it is easy
 * to find the playlist id (e.g. spotify:user:xxxx:playlist:<here_is_the_playlist_id>)
 * @param {Object} options A JSON object with options that can be passed. For instance,
 * whether you want the playlist to be followed privately ({public: false})
 * @param {function(Object,Object)} callback An optional callback that receives 2 parameters. The first
 * one is the error object (null if no error), and the second is an empty value if the request succeeded.
 * @return {Object} Null if a callback is provided, a `Promise` object otherwise
 */
 function followPlaylist(playlistId, options, callback) {
    return setSpokenSaved('spotify:playlist:' + playlistId, true,
                          typeof options === 'function' ? options : callback)
}

/**
 * Removes the current user as a follower of one or more other Spotify users.
 * See [Unfollow Artists or Users](https://developer.spotify.com/web-api/unfollow-artists-users/) on
 * the Spotify Developer site for more information about the endpoint.
 *
 * @param {Array<string>} userIds The ids of the users. If you know their Spotify URI it is easy
 * to find their user id (e.g. spotify:user:<here_is_the_user_id>)
 * @param {function(Object,Object)} callback An optional callback that receives 2 parameters. The first
 * one is the error object (null if no error), and the second is an empty value if the request succeeded.
 * @return {Object} Null if a callback is provided, a `Promise` object otherwise
 */
function unfollowUsers(userIds, callback) {
  var requestData = {
    url: _baseUri + '/me/following/',
    type: 'DELETE',
    params: {
      ids: userIds.join(','),
      type: 'user'
    }
  };
  return _checkParamsAndPerformRequest(requestData, callback);
};

/**
 * Removes the current user as a follower of one or more artists.
 * See [Unfollow Artists or Users](https://developer.spotify.com/web-api/unfollow-artists-users/) on
 * the Spotify Developer site for more information about the endpoint.
 *
 * @param {Array<string>} artistIds The ids of the artists. If you know their Spotify URI it is easy
 * to find their artist id (e.g. spotify:artist:<here_is_the_artist_id>)
 * @param {function(Object,Object)} callback An optional callback that receives 2 parameters. The first
 * one is the error object (null if no error), and the second is an empty value if the request succeeded.
 * @return {Object} Null if a callback is provided, a `Promise` object otherwise
 */
function unfollowArtists(artistIds, callback) {
    return setSpokenSaved(artistIds.map(function(id) { return 'spotify:artist:' + id }).join(','), false, callback)
}

/**
 * Remove the current user as a follower of one playlist.
 * See [Unfollow a Playlist](https://developer.spotify.com/web-api/unfollow-playlist/) on
 * the Spotify Developer site for more information about the endpoint.
 *
 * @param {string} playlistId The id of the playlist. If you know the Spotify URI it is easy
 * to find the playlist id (e.g. spotify:user:xxxx:playlist:<here_is_the_playlist_id>)
 * @param {function(Object,Object)} callback An optional callback that receives 2 parameters. The first
 * one is the error object (null if no error), and the second is an empty value if the request succeeded.
 * @return {Object} Null if a callback is provided, a `Promise` object otherwise
 */
function unfollowPlaylist(playlistId, callback) {
    return setSpokenSaved('spotify:playlist:' + playlistId, false, callback)
}

/**
 * Checks to see if the current user is following one or more other Spotify users.
 * See [Check if Current User Follows Users or Artists](https://developer.spotify.com/web-api/check-current-user-follows/) on
 * the Spotify Developer site for more information about the endpoint.
 *
 * @param {Array<string>} userIds The ids of the users. If you know their Spotify URI it is easy
 * to find their user id (e.g. spotify:user:<here_is_the_user_id>)
 * @param {function(Object,Object)} callback An optional callback that receives 2 parameters. The first
 * one is the error object (null if no error), and the second is an array of boolean values that indicate
 * whether the user is following the users sent in the request.
 * @return {Object} Null if a callback is provided, a `Promise` object otherwise
 */
function isFollowingUsers(userIds, callback) {
  var requestData = {
    url: _baseUri + '/me/following/contains',
    type: 'GET',
    params: {
      ids: userIds.join(','),
      type: 'user'
    }
  };
  return _checkParamsAndPerformRequest(requestData, callback);
};

/**
 * Checks to see if the current user is following one or more artists.
 * See [Check if Current User Follows](https://developer.spotify.com/web-api/check-current-user-follows/) on
 * the Spotify Developer site for more information about the endpoint.
 *
 * @param {Array<string>} artistIds The ids of the artists. If you know their Spotify URI it is easy
 * to find their artist id (e.g. spotify:artist:<here_is_the_artist_id>)
 * @param {function(Object,Object)} callback An optional callback that receives 2 parameters. The first
 * one is the error object (null if no error), and the second is an array of boolean values that indicate
 * whether the user is following the artists sent in the request.
 * @return {Object} Null if a callback is provided, a `Promise` object otherwise
 */
function isFollowingArtists(artistIds, callback) {
    return containsLibraryIds('artist', artistIds, callback)
}

/**
 * Check to see if one or more Spotify users are following a specified playlist.
 * See [Check if Users Follow a Playlist](https://developer.spotify.com/web-api/check-user-following-playlist/) on
 * the Spotify Developer site for more information about the endpoint.
 *
 * @param {string} playlistId The id of the playlist. If you know the Spotify URI it is easy
 * to find the playlist id (e.g. spotify:user:xxxx:playlist:<here_is_the_playlist_id>)
 * @param {Array<string>} userIds The ids of the users. If you know their Spotify URI it is easy
 * to find their user id (e.g. spotify:user:<here_is_the_user_id>)
 * @param {function(Object,Object)} callback An optional callback that receives 2 parameters. The first
 * one is the error object (null if no error), and the second is an array of boolean values that indicate
 * whether the users are following the playlist sent in the request.
 * @return {Object} Null if a callback is provided, a `Promise` object otherwise
 */
function areFollowingPlaylist(playlistId, userIds, callback) {
    return spokenLibraryContains('spotify:playlist:' + playlistId, callback)
}

/**
 * Get the current user's followed artists.
 * See [Get User's Followed Artists](https://developer.spotify.com/web-api/get-followed-artists/) on
 * the Spotify Developer site for more information about the endpoint.
 *
 * @param {Object} [options] Options, being after and limit.
 * @param {function(Object,Object)} callback An optional callback that receives 2 parameters. The first
 * one is the error object (null if no error), and the second is an object with a paged object containing
 * artists.
 * @returns {Promise|undefined} A promise that if successful, resolves to an object containing a paging object which contains
 * artists objects. Not returned if a callback is given.
 */
function getFollowedArtists(options, callback) {
  var requestData = {
    url: _baseUri + '/me/following',
    type: 'GET',
    params: {
      type: 'artist'
    }
  };
  return _checkParamsAndPerformRequest(requestData, options, callback);
};

/**
 * Fetches information about a specific user.
 * See [Get a User's Profile](https://developer.spotify.com/web-api/get-users-profile/) on
 * the Spotify Developer site for more information about the endpoint.
 *
 * @param {string} userId The id of the user. If you know the Spotify URI it is easy
 * to find the id (e.g. spotify:user:<here_is_the_id>)
 * @param {Object} options A JSON object with options that can be passed
 * @param {function(Object,Object)} callback An optional callback that receives 2 parameters. The first
 * one is the error object (null if no error), and the second is the value if the request succeeded.
 * @return {Object} Null if a callback is provided, a `Promise` object otherwise
 */
function getUser(userId, options, callback) {
  var requestData = {
    url: _baseUri + '/users/' + encodeURIComponent(userId)
  };
  return _checkParamsAndPerformRequest(requestData, options, callback);
};

/**
 * Fetches a list of the current user's playlists.
 * See [Get a List of a User's Playlists](https://developer.spotify.com/web-api/get-list-users-playlists/) on
 * the Spotify Developer site for more information about the endpoint.
 *
 * @param {string} userId An optional id of the user. If you know the Spotify URI it is easy
 * to find the id (e.g. spotify:user:<here_is_the_id>). If not provided, the id of the user that granted
 * the permissions will be used.
 * @param {Object} options A JSON object with options that can be passed
 * @param {function(Object,Object)} callback An optional callback that receives 2 parameters. The first
 * one is the error object (null if no error), and the second is the value if the request succeeded.
 * @return {Object} Null if a callback is provided, a `Promise` object otherwise
 */
// Keep the old internal tracks/track aliases for existing pages and queue consumers.
function normalizePlaylistPage(page) {
    if (!page || !Array.isArray(page.items)) return page
    page.items.forEach(function(row) {
        if (row && typeof row.track === "undefined") row.track = row.item || null
    })
    return page
}

function normalizePlaylist(playlist) {
    if (!playlist) return playlist
    if (playlist.items && !playlist.tracks) playlist.tracks = playlist.items
    normalizePlaylistPage(playlist.tracks)
    return playlist
}

function getUserPlaylists(userId, options, callback) {
    if (typeof userId !== 'string') {
        callback = options
        options = userId
    }
    return _checkParamsAndPerformRequest({url: _baseUri + '/me/playlists'}, options,
        function(error, data) {
            if (data && data.items) data.items.forEach(normalizePlaylist)
            callback(error, data)
        })
}

/**
 * Fetches a specific playlist.
 * See [Get a Playlist](https://developer.spotify.com/web-api/get-playlist/) on
 * the Spotify Developer site for more information about the endpoint.
 *
 * @param {string} playlistId The id of the playlist. If you know the Spotify URI it is easy
 * to find the playlist id (e.g. spotify:user:xxxx:playlist:<here_is_the_playlist_id>)
 * @param {Object} options A JSON object with options that can be passed
 * @param {function(Object,Object)} callback An optional callback that receives 2 parameters. The first
 * one is the error object (null if no error), and the second is the value if the request succeeded.
 * @return {Object} Null if a callback is provided, a `Promise` object otherwise
 */
function getPlaylist(playlistId, options, callback) {
    if (typeof options === 'function') { callback = options; options = {} }
    return _checkParamsAndPerformRequest({url: _baseUri + '/playlists/' + playlistId}, options,
        function(error, data) { callback(error, normalizePlaylist(data)) })
}

/**
 * Fetches the tracks from a specific playlist.
 * See [Get a Playlist's Tracks](https://developer.spotify.com/web-api/get-playlists-tracks/) on
 * the Spotify Developer site for more information about the endpoint.
 *
 * @param {string} playlistId The id of the playlist. If you know the Spotify URI it is easy
 * to find the playlist id (e.g. spotify:user:xxxx:playlist:<here_is_the_playlist_id>)
 * @param {Object} options A JSON object with options that can be passed
 * @param {function(Object,Object)} callback An optional callback that receives 2 parameters. The first
 * one is the error object (null if no error), and the second is the value if the request succeeded.
 * @return {Object} Null if a callback is provided, a `Promise` object otherwise
 */
function getPlaylistTracks(playlistId, options, callback) {
    if (typeof options === 'function') { callback = options; options = {} }
    return _checkParamsAndPerformRequest({url: _baseUri + '/playlists/' + playlistId + '/items'}, options,
        function(error, data) { callback(error, normalizePlaylistPage(data)) })
}

/**
 * Creates a playlist and stores it in the current user's library.
 * See [Create a Playlist](https://developer.spotify.com/web-api/create-playlist/) on
 * the Spotify Developer site for more information about the endpoint.
 *
 * @param {string} userId The id of the user. If you know the Spotify URI it is easy
 * to find the id (e.g. spotify:user:<here_is_the_id>) * @param {Object} options A JSON object with options that can be passed
 * @param {function(Object,Object)} callback An optional callback that receives 2 parameters. The first
 * one is the error object (null if no error), and the second is the value if the request succeeded.
 * @return {Object} Null if a callback is provided, a `Promise` object otherwise
 */
function createPlaylist(userId, options, callback) {
    return _performRequest({url: _baseUri + '/me/playlists', type: 'POST', postData: options},
        function(error, data) { callback(error, normalizePlaylist(data)) })
}

/**
 * Change a playlist's name and public/private state
 * See [Change a Playlist's Details](https://developer.spotify.com/web-api/change-playlist-details/) on
 * the Spotify Developer site for more information about the endpoint.
 *
 * @param {string} playlistId The id of the playlist. If you know the Spotify URI it is easy
 * to find the playlist id (e.g. spotify:user:xxxx:playlist:<here_is_the_playlist_id>)
 * @param {Object} data A JSON object with the data to update. E.g. {name: 'A new name', public: true}
 * @param {function(Object,Object)} callback An optional callback that receives 2 parameters. The first
 * one is the error object (null if no error), and the second is the value if the request succeeded.
 * @return {Object} Null if a callback is provided, a `Promise` object otherwise
 */
function changePlaylistDetails(playlistId, data, callback) {
  var requestData = {
      url: _baseUri + '/playlists/' + playlistId,
    type: 'PUT',
    postData: data
  };
  return _checkParamsAndPerformRequest(requestData, data, callback);
};

/**
 * Add tracks to a playlist.
 * See [Add Tracks to a Playlist](https://developer.spotify.com/web-api/add-tracks-to-playlist/) on
 * the Spotify Developer site for more information about the endpoint.
 *
 * @param {string} playlistId The id of the playlist. If you know the Spotify URI it is easy
 * to find the playlist id (e.g. spotify:user:xxxx:playlist:<here_is_the_playlist_id>)
 * @param {Array<string>} uris An array of Spotify URIs for the tracks
 * @param {Object} options A JSON object with options that can be passed
 * @param {function(Object,Object)} callback An optional callback that receives 2 parameters. The first
 * one is the error object (null if no error), and the second is the value if the request succeeded.
 * @return {Object} Null if a callback is provided, a `Promise` object otherwise
 */
function addTracksToPlaylist(playlistId, uris, options, callback) {
  var requestData = {
      url: _baseUri + '/playlists/' + playlistId + '/items',
    type: 'POST',
    postData: {
      uris: uris
    }
  };
  return _checkParamsAndPerformRequest(requestData, options, callback);
};

/**
 * Replace the tracks of a playlist
 * See [Replace a Playlist's Tracks](https://developer.spotify.com/web-api/replace-playlists-tracks/) on
 * the Spotify Developer site for more information about the endpoint.
 *
 * @param {string} playlistId The id of the playlist. If you know the Spotify URI it is easy
 * to find the playlist id (e.g. spotify:user:xxxx:playlist:<here_is_the_playlist_id>)
 * @param {Array<string>} uris An array of Spotify URIs for the tracks
 * @param {function(Object,Object)} callback An optional callback that receives 2 parameters. The first
 * one is the error object (null if no error), and the second is the value if the request succeeded.
 * @return {Object} Null if a callback is provided, a `Promise` object otherwise
 */
function replaceTracksInPlaylist(playlistId, uris, callback) {
  var requestData = {
      url: _baseUri + '/playlists/' + playlistId + '/items',
    type: 'PUT',
    postData: { uris: uris }
  };
  return _checkParamsAndPerformRequest(requestData, {}, callback);
};

/**
 * Reorder tracks in a playlist
 * See [Reorder a Playlist’s Tracks](https://developer.spotify.com/web-api/reorder-playlists-tracks/) on
 * the Spotify Developer site for more information about the endpoint.
 *
 * @param {string} playlistId The id of the playlist. If you know the Spotify URI it is easy
 * to find the playlist id (e.g. spotify:user:xxxx:playlist:<here_is_the_playlist_id>)
 * @param {number} rangeStart The position of the first track to be reordered.
 * @param {number} insertBefore The position where the tracks should be inserted. To reorder the tracks to
 * the end of the playlist, simply set insert_before to the position after the last track.
 * @param {Object} options An object with optional parameters (range_length, snapshot_id)
 * @param {function(Object,Object)} callback An optional callback that receives 2 parameters. The first
 * one is the error object (null if no error), and the second is the value if the request succeeded.
 * @return {Object} Null if a callback is provided, a `Promise` object otherwise
 */
function reorderTracksInPlaylist(playlistId, rangeStart, insertBefore, options, callback) {
  /* eslint-disable camelcase */
  var requestData = {
      url: _baseUri + '/playlists/' + playlistId + '/items',
    type: 'PUT',
    postData: {
      range_start: rangeStart,
      insert_before: insertBefore
    }
  };
  /* eslint-enable camelcase */
  return _checkParamsAndPerformRequest(requestData, options, callback);
};

/**
 * Remove tracks from a playlist
 * See [Remove Tracks from a Playlist](https://developer.spotify.com/web-api/remove-tracks-playlist/) on
 * the Spotify Developer site for more information about the endpoint.
 *
 * @param {string} playlistId The id of the playlist. If you know the Spotify URI it is easy
 * to find the playlist id (e.g. spotify:user:xxxx:playlist:<here_is_the_playlist_id>)
 * @param {Array<Object>} uris An array of tracks to be removed. Each element of the array can be either a
 * string, in which case it is treated as a URI, or an object containing the properties `uri` (which is a
 * string) and `positions` (which is an array of integers).
 * @param {function(Object,Object)} callback An optional callback that receives 2 parameters. The first
 * one is the error object (null if no error), and the second is the value if the request succeeded.
 * @return {Object} Null if a callback is provided, a `Promise` object otherwise
 */
function removeTracksFromPlaylist(playlistId, uris, callback) {

  var dataToBeSent = uris.map(function(uri) {
    if (typeof uri === 'string') {
      return { uri: uri };
    } else {
      return uri;
    }
  });

  var requestData = {
    url: _baseUri + '/playlists/' + playlistId + '/items',
    type: 'DELETE',
    postData: { items: dataToBeSent }
  };
  return _checkParamsAndPerformRequest(requestData, {}, callback);
};

/**
 * Remove tracks from a playlist, specifying a snapshot id.
 * See [Remove Tracks from a Playlist](https://developer.spotify.com/web-api/remove-tracks-playlist/) on
 * the Spotify Developer site for more information about the endpoint.
 *
 * @param {string} playlistId The id of the playlist. If you know the Spotify URI it is easy
 * to find the playlist id (e.g. spotify:user:xxxx:playlist:<here_is_the_playlist_id>)
 * @param {Array<Object>} uris An array of tracks to be removed. Each element of the array can be either a
 * string, in which case it is treated as a URI, or an object containing the properties `uri` (which is a
 * string) and `positions` (which is an array of integers).
 * @param {string} snapshotId The playlist's snapshot ID against which you want to make the changes
 * @param {function(Object,Object)} callback An optional callback that receives 2 parameters. The first
 * one is the error object (null if no error), and the second is the value if the request succeeded.
 * @return {Object} Null if a callback is provided, a `Promise` object otherwise
 */
function removeTracksFromPlaylistWithSnapshotId(playlistId, uris, snapshotId, callback) {
  var dataToBeSent = uris.map(function(uri) {
    if (typeof uri === 'string') {
      return { uri: uri };
    } else {
      return uri;
    }
  });
  /* eslint-disable camelcase */
  var requestData = {
      url: _baseUri + '/playlists/' + playlistId + '/items',
    type: 'DELETE',
    postData: {
      items: dataToBeSent,
      snapshot_id: snapshotId
    }
  };
  /* eslint-enable camelcase */
  return _checkParamsAndPerformRequest(requestData, {}, callback);
};

/**
 * Remove tracks from a playlist, specifying the positions of the tracks to be removed.
 * See [Remove Tracks from a Playlist](https://developer.spotify.com/web-api/remove-tracks-playlist/) on
 * the Spotify Developer site for more information about the endpoint.
 *
 * @param {string} playlistId The id of the playlist. If you know the Spotify URI it is easy
 * to find the playlist id (e.g. spotify:user:xxxx:playlist:<here_is_the_playlist_id>)
 * @param {Array<number>} positions array of integers containing the positions of the tracks to remove
 * from the playlist.
 * @param {string} snapshotId The playlist's snapshot ID against which you want to make the changes
 * @param {function(Object,Object)} callback An optional callback that receives 2 parameters. The first
 * one is the error object (null if no error), and the second is the value if the request succeeded.
 * @return {Object} Null if a callback is provided, a `Promise` object otherwise
 */
function removeTracksFromPlaylistInPositions(playlistId, positions, snapshotId, callback) {
  /* eslint-disable camelcase */
  var requestData = {
      url: _baseUri + '/playlists/' + playlistId + '/items',
    type: 'DELETE',
    postData: {
      positions: positions,
      snapshot_id: snapshotId
    }
  };
  /* eslint-enable camelcase */
  return _checkParamsAndPerformRequest(requestData, {}, callback);
};

/**
 * Upload a custom playlist cover image.
 * See [Upload A Custom Playlist Cover Image](https://developer.spotify.com/web-api/upload-a-custom-playlist-cover-image/) on
 * the Spotify Developer site for more information about the endpoint.
 *
 * @param {string} playlistId The id of the playlist. If you know the Spotify URI it is easy
 * to find the playlist id (e.g. spotify:user:xxxx:playlist:<here_is_the_playlist_id>)
 * @param {string} imageData Base64 encoded JPEG image data, maximum payload size is 256 KB.
 * @param {function(Object,Object)} callback An optional callback that receives 2 parameters. The first
 * one is the error object (null if no error), and the second is the value if the request succeeded.
 * @return {Object} Null if a callback is provided, a `Promise` object otherwise
 */
function uploadCustomPlaylistCoverImage(playlistId, imageData, callback) {
  var requestData = {
      url: _baseUri + '/playlists/' + playlistId + '/images',
    type: 'PUT',
    postData: imageData.replace(/^data:image\/jpeg;base64,/, ''),
    contentType: 'image/jpeg'
  };
  return _checkParamsAndPerformRequest(requestData, {}, callback);
};

/**
 * Fetches an album from the Spotify catalog.
 * See [Get an Album](https://developer.spotify.com/web-api/get-album/) on
 * the Spotify Developer site for more information about the endpoint.
 *
 * @param {string} albumId The id of the album. If you know the Spotify URI it is easy
 * to find the album id (e.g. spotify:album:<here_is_the_album_id>)
 * @param {Object} options A JSON object with options that can be passed
 * @param {function(Object,Object)} callback An optional callback that receives 2 parameters. The first
 * one is the error object (null if no error), and the second is the value if the request succeeded.
 * @return {Object} Null if a callback is provided, a `Promise` object otherwise
 */
function getAlbum(albumId, options, callback) {
  var requestData = {
    url: _baseUri + '/albums/' + albumId
  };
  return _checkParamsAndPerformRequest(requestData, options, callback);
};

/**
 * Fetches the tracks of an album from the Spotify catalog.
 * See [Get an Album's Tracks](https://developer.spotify.com/web-api/get-albums-tracks/) on
 * the Spotify Developer site for more information about the endpoint.
 *
 * @param {string} albumId The id of the album. If you know the Spotify URI it is easy
 * to find the album id (e.g. spotify:album:<here_is_the_album_id>)
 * @param {Object} options A JSON object with options that can be passed
 * @param {function(Object,Object)} callback An optional callback that receives 2 parameters. The first
 * one is the error object (null if no error), and the second is the value if the request succeeded.
 * @return {Object} Null if a callback is provided, a `Promise` object otherwise
 */
function getAlbumTracks(albumId, options, callback) {
  var requestData = {
    url: _baseUri + '/albums/' + albumId + '/tracks'
  };
  return _checkParamsAndPerformRequest(requestData, options, callback);
};

/**
 * Fetches multiple albums from the Spotify catalog.
 * See [Get Several Albums](https://developer.spotify.com/web-api/get-several-albums/) on
 * the Spotify Developer site for more information about the endpoint.
 *
 * @param {Array<string>} albumIds The ids of the albums. If you know their Spotify URI it is easy
 * to find their album id (e.g. spotify:album:<here_is_the_album_id>)
 * @param {Object} options A JSON object with options that can be passed
 * @param {function(Object,Object)} callback An optional callback that receives 2 parameters. The first
 * one is the error object (null if no error), and the second is the value if the request succeeded.
 * @return {Object} Null if a callback is provided, a `Promise` object otherwise
 */
function getAlbums(albumIds, options, callback) {
  var requestData = {
    url: _baseUri + '/albums/',
    params: { ids: albumIds.join(',') }
  };
  return _checkParamsAndPerformRequest(requestData, options, callback);
};

/**
 * Fetches a track from the Spotify catalog.
 * See [Get a Track](https://developer.spotify.com/web-api/get-track/) on
 * the Spotify Developer site for more information about the endpoint.
 *
 * @param {string} trackId The id of the track. If you know the Spotify URI it is easy
 * to find the track id (e.g. spotify:track:<here_is_the_track_id>)
 * @param {Object} options A JSON object with options that can be passed
 * @param {function(Object,Object)} callback An optional callback that receives 2 parameters. The first
 * one is the error object (null if no error), and the second is the value if the request succeeded.
 * @return {Object} Null if a callback is provided, a `Promise` object otherwise
 */
function getTrack(trackId, options, callback) {
  var requestData = {};
  requestData.url = _baseUri + '/tracks/' + trackId;
  return _checkParamsAndPerformRequest(requestData, options, callback);
};

/**
 * Fetches multiple tracks from the Spotify catalog.
 * See [Get Several Tracks](https://developer.spotify.com/web-api/get-several-tracks/) on
 * the Spotify Developer site for more information about the endpoint.
 *
 * @param {Array<string>} trackIds The ids of the tracks. If you know their Spotify URI it is easy
 * to find their track id (e.g. spotify:track:<here_is_the_track_id>)
 * @param {Object} options A JSON object with options that can be passed
 * @param {function(Object,Object)} callback An optional callback that receives 2 parameters. The first
 * one is the error object (null if no error), and the second is the value if the request succeeded.
 * @return {Object} Null if a callback is provided, a `Promise` object otherwise
 */
function getTracks(trackIds, options, callback) {
  var requestData = {
    url: _baseUri + '/tracks/',
    params: { ids: trackIds.join(',') }
  };
  return _checkParamsAndPerformRequest(requestData, options, callback);
};

/**
 * Fetches an artist from the Spotify catalog.
 * See [Get an Artist](https://developer.spotify.com/web-api/get-artist/) on
 * the Spotify Developer site for more information about the endpoint.
 *
 * @param {string} artistId The id of the artist. If you know the Spotify URI it is easy
 * to find the artist id (e.g. spotify:artist:<here_is_the_artist_id>)
 * @param {Object} options A JSON object with options that can be passed
 * @param {function(Object,Object)} callback An optional callback that receives 2 parameters. The first
 * one is the error object (null if no error), and the second is the value if the request succeeded.
 * @return {Object} Null if a callback is provided, a `Promise` object otherwise
 */
function getArtist(artistId, options, callback) {
  var requestData = {
    url: _baseUri + '/artists/' + artistId
  };
  return _checkParamsAndPerformRequest(requestData, options, callback);
};

/**
 * Fetches multiple artists from the Spotify catalog.
 * See [Get Several Artists](https://developer.spotify.com/web-api/get-several-artists/) on
 * the Spotify Developer site for more information about the endpoint.
 *
 * @param {Array<string>} artistIds The ids of the artists. If you know their Spotify URI it is easy
 * to find their artist id (e.g. spotify:artist:<here_is_the_artist_id>)
 * @param {Object} options A JSON object with options that can be passed
 * @param {function(Object,Object)} callback An optional callback that receives 2 parameters. The first
 * one is the error object (null if no error), and the second is the value if the request succeeded.
 * @return {Object} Null if a callback is provided, a `Promise` object otherwise
 */
function getArtists(artistIds, options, callback) {
  var requestData = {
    url: _baseUri + '/artists/',
    params: { ids: artistIds.join(',') }
  };
  return _checkParamsAndPerformRequest(requestData, options, callback);
};

/**
 * Fetches the albums of an artist from the Spotify catalog.
 * See [Get an Artist's Albums](https://developer.spotify.com/web-api/get-artists-albums/) on
 * the Spotify Developer site for more information about the endpoint.
 *
 * @param {string} artistId The id of the artist. If you know the Spotify URI it is easy
 * to find the artist id (e.g. spotify:artist:<here_is_the_artist_id>)
 * @param {Object} options A JSON object with options that can be passed
 * @param {function(Object,Object)} callback An optional callback that receives 2 parameters. The first
 * one is the error object (null if no error), and the second is the value if the request succeeded.
 * @return {Object} Null if a callback is provided, a `Promise` object otherwise
 */
function getArtistAlbums(artistId, options, callback) {
  var requestData = {
    url: _baseUri + '/artists/' + artistId + '/albums'
  };
  return _checkParamsAndPerformRequest(requestData, options, callback);
};

/**
 * Fetches a list of top tracks of an artist from the Spotify catalog, for a specific country.
 * See [Get an Artist's Top Tracks](https://developer.spotify.com/web-api/get-artists-top-tracks/) on
 * the Spotify Developer site for more information about the endpoint.
 *
 * @param {string} artistId The id of the artist. If you know the Spotify URI it is easy
 * to find the artist id (e.g. spotify:artist:<here_is_the_artist_id>)
 * @param {string} countryId The id of the country (e.g. ES for Spain or US for United States)
 * @param {Object} options A JSON object with options that can be passed
 * @param {function(Object,Object)} callback An optional callback that receives 2 parameters. The first
 * one is the error object (null if no error), and the second is the value if the request succeeded.
 * @return {Object} Null if a callback is provided, a `Promise` object otherwise
 */
function getArtistTopTracks(artistId, countryId, options, callback) {
  var requestData = {
    url: _baseUri + '/artists/' + artistId + '/top-tracks',
    params: { country: countryId }
  };
  return _checkParamsAndPerformRequest(requestData, options, callback);
};

/**
 * Fetches a list of artists related with a given one from the Spotify catalog.
 * See [Get an Artist's Related Artists](https://developer.spotify.com/web-api/get-related-artists/) on
 * the Spotify Developer site for more information about the endpoint.
 *
 * @param {string} artistId The id of the artist. If you know the Spotify URI it is easy
 * to find the artist id (e.g. spotify:artist:<here_is_the_artist_id>)
 * @param {Object} options A JSON object with options that can be passed
 * @param {function(Object,Object)} callback An optional callback that receives 2 parameters. The first
 * one is the error object (null if no error), and the second is the value if the request succeeded.
 * @return {Object} Null if a callback is provided, a `Promise` object otherwise
 */
function getArtistRelatedArtists(artistId, options, callback) {
  var requestData = {
    url: _baseUri + '/artists/' + artistId + '/related-artists'
  };
  return _checkParamsAndPerformRequest(requestData, options, callback);
};

/**
 * Fetches a list of Spotify featured playlists (shown, for example, on a Spotify player's "Browse" tab).
 * See [Get a List of Featured Playlists](https://developer.spotify.com/web-api/get-list-featured-playlists/) on
 * the Spotify Developer site for more information about the endpoint.
 *
 * @param {Object} options A JSON object with options that can be passed
 * @param {function(Object,Object)} callback An optional callback that receives 2 parameters. The first
 * one is the error object (null if no error), and the second is the value if the request succeeded.
 * @return {Object} Null if a callback is provided, a `Promise` object otherwise
 */
function getFeaturedPlaylists(options, callback) {
  var requestData = {
    url: _baseUri + '/browse/featured-playlists'
  };
  return _checkParamsAndPerformRequest(requestData, options, callback);
};

/**
 * Fetches a list of new album releases featured in Spotify (shown, for example, on a Spotify player's "Browse" tab).
 * See [Get a List of New Releases](https://developer.spotify.com/web-api/get-list-new-releases/) on
 * the Spotify Developer site for more information about the endpoint.
 *
 * @param {Object} options A JSON object with options that can be passed
 * @param {function(Object,Object)} callback An optional callback that receives 2 parameters. The first
 * one is the error object (null if no error), and the second is the value if the request succeeded.
 * @return {Object} Null if a callback is provided, a `Promise` object otherwise
 */
function getNewReleases(options, callback) {
  var requestData = {
    url: _baseUri + '/browse/new-releases'
  };
  return _checkParamsAndPerformRequest(requestData, options, callback);
};

/**
 * Get a list of categories used to tag items in Spotify (on, for example, the Spotify player's "Browse" tab).
 * See [Get a List of Categories](https://developer.spotify.com/web-api/get-list-categories/) on
 * the Spotify Developer site for more information about the endpoint.
 *
 * @param {Object} options A JSON object with options that can be passed
 * @param {function(Object,Object)} callback An optional callback that receives 2 parameters. The first
 * one is the error object (null if no error), and the second is the value if the request succeeded.
 * @return {Object} Null if a callback is provided, a `Promise` object otherwise
 */
function getCategories(options, callback) {
  var requestData = {
    url: _baseUri + '/browse/categories'
  };
  return _checkParamsAndPerformRequest(requestData, options, callback);
};

/**
 * Get a single category used to tag items in Spotify (on, for example, the Spotify player's "Browse" tab).
 * See [Get a Category](https://developer.spotify.com/web-api/get-category/) on
 * the Spotify Developer site for more information about the endpoint.
 *
 * @param {string} categoryId The id of the category. These can be found with the getCategories function
 * @param {Object} options A JSON object with options that can be passed
 * @param {function(Object,Object)} callback An optional callback that receives 2 parameters. The first
 * one is the error object (null if no error), and the second is the value if the request succeeded.
 * @return {Object} Null if a callback is provided, a `Promise` object otherwise
 */
function getCategory(categoryId, options, callback) {
  var requestData = {
    url: _baseUri + '/browse/categories/' + categoryId
  };
  return _checkParamsAndPerformRequest(requestData, options, callback);
};

/**
 * Get a list of Spotify playlists tagged with a particular category.
 * See [Get a Category's Playlists](https://developer.spotify.com/web-api/get-categorys-playlists/) on
 * the Spotify Developer site for more information about the endpoint.
 *
 * @param {string} categoryId The id of the category. These can be found with the getCategories function
 * @param {Object} options A JSON object with options that can be passed
 * @param {function(Object,Object)} callback An optional callback that receives 2 parameters. The first
 * one is the error object (null if no error), and the second is the value if the request succeeded.
 * @return {Object} Null if a callback is provided, a `Promise` object otherwise
 */
function getCategoryPlaylists(categoryId, options, callback) {
  var requestData = {
    url: _baseUri + '/browse/categories/' + categoryId + '/playlists'
  };
  return _checkParamsAndPerformRequest(requestData, options, callback);
};

/**
 * Get Spotify catalog information about artists, albums, tracks or playlists that match a keyword string.
 * See [Search for an Item](https://developer.spotify.com/web-api/search-item/) on
 * the Spotify Developer site for more information about the endpoint.
 *
 * @param {string} query The search query
 * @param {Array<string>} types An array of item types to search across.
 * Valid types are: 'album', 'artist', 'playlist', and 'track'.
 * @param {Object} options A JSON object with options that can be passed
 * @param {function(Object,Object)} callback An optional callback that receives 2 parameters. The first
 * one is the error object (null if no error), and the second is the value if the request succeeded.
 * @return {Object} Null if a callback is provided, a `Promise` object otherwise
 */
function search(query, types, options, callback) {
  if (typeof options === "function") { callback = options; options = {} }
  var requestData = {
    url: _baseUri + '/search',
    params: {
      q: query,
      type: types.join(',')
    }
  };
  return _checkParamsAndPerformRequest(requestData, options, function(error, data) {
    if (data && data.playlists && data.playlists.items) data.playlists.items.forEach(normalizePlaylist)
    callback(error, data)
  });
};

/**
 * Fetches albums from the Spotify catalog according to a query.
 * See [Search for an Item](https://developer.spotify.com/web-api/search-item/) on
 * the Spotify Developer site for more information about the endpoint.
 *
 * @param {string} query The search query
 * @param {Object} options A JSON object with options that can be passed
 * @param {function(Object,Object)} callback An optional callback that receives 2 parameters. The first
 * one is the error object (null if no error), and the second is the value if the request succeeded.
 * @return {Object} Null if a callback is provided, a `Promise` object otherwise
 */
function searchAlbums(query, options, callback) {
  return this.search(query, ['album'], options, callback);
};

/**
 * Fetches artists from the Spotify catalog according to a query.
 * See [Search for an Item](https://developer.spotify.com/web-api/search-item/) on
 * the Spotify Developer site for more information about the endpoint.
 *
 * @param {string} query The search query
 * @param {Object} options A JSON object with options that can be passed
 * @param {function(Object,Object)} callback An optional callback that receives 2 parameters. The first
 * one is the error object (null if no error), and the second is the value if the request succeeded.
 * @return {Object} Null if a callback is provided, a `Promise` object otherwise
 */
function searchArtists(query, options, callback) {
  return this.search(query, ['artist'], options, callback);
};

/**
 * Fetches tracks from the Spotify catalog according to a query.
 * See [Search for an Item](https://developer.spotify.com/web-api/search-item/) on
 * the Spotify Developer site for more information about the endpoint.
 *
 * @param {string} query The search query
 * @param {Object} options A JSON object with options that can be passed
 * @param {function(Object,Object)} callback An optional callback that receives 2 parameters. The first
 * one is the error object (null if no error), and the second is the value if the request succeeded.
 * @return {Object} Null if a callback is provided, a `Promise` object otherwise
 */
function searchTracks(query, options, callback) {
  return this.search(query, ['track'], options, callback);
};

/**
 * Fetches playlists from the Spotify catalog according to a query.
 * See [Search for an Item](https://developer.spotify.com/web-api/search-item/) on
 * the Spotify Developer site for more information about the endpoint.
 *
 * @param {string} query The search query
 * @param {Object} options A JSON object with options that can be passed
 * @param {function(Object,Object)} callback An optional callback that receives 2 parameters. The first
 * one is the error object (null if no error), and the second is the value if the request succeeded.
 * @return {Object} Null if a callback is provided, a `Promise` object otherwise
 */
function searchPlaylists(query, options, callback) {
  return this.search(query, ['playlist'], options, callback);
};

/**
 * Get audio features for a single track identified by its unique Spotify ID.
 * See [Get Audio Features for a Track](https://developer.spotify.com/web-api/get-audio-features/) on
 * the Spotify Developer site for more information about the endpoint.
 *
 * @param {string} trackId The id of the track. If you know the Spotify URI it is easy
 * to find the track id (e.g. spotify:track:<here_is_the_track_id>)
 * @param {function(Object,Object)} callback An optional callback that receives 2 parameters. The first
 * one is the error object (null if no error), and the second is the value if the request succeeded.
 * @return {Object} Null if a callback is provided, a `Promise` object otherwise
 */
function getAudioFeaturesForTrack(trackId, callback) {
  var requestData = {};
  requestData.url = _baseUri + '/audio-features/' + trackId;
  return _checkParamsAndPerformRequest(requestData, {}, callback);
};

/**
 * Get audio features for multiple tracks based on their Spotify IDs.
 * See [Get Audio Features for Several Tracks](https://developer.spotify.com/web-api/get-several-audio-features/) on
 * the Spotify Developer site for more information about the endpoint.
 *
 * @param {Array<string>} trackIds The ids of the tracks. If you know their Spotify URI it is easy
 * to find their track id (e.g. spotify:track:<here_is_the_track_id>)
 * @param {function(Object,Object)} callback An optional callback that receives 2 parameters. The first
 * one is the error object (null if no error), and the second is the value if the request succeeded.
 * @return {Object} Null if a callback is provided, a `Promise` object otherwise
 */
function getAudioFeaturesForTracks(trackIds, callback) {
  var requestData = {
    url: _baseUri + '/audio-features',
    params: { ids: trackIds }
  };
  return _checkParamsAndPerformRequest(requestData, {}, callback);
};

/**
 * Get audio analysis for a single track identified by its unique Spotify ID.
 * See [Get Audio Analysis for a Track](https://developer.spotify.com/web-api/get-audio-analysis/) on
 * the Spotify Developer site for more information about the endpoint.
 *
 * @param {string} trackId The id of the track. If you know the Spotify URI it is easy
 * to find the track id (e.g. spotify:track:<here_is_the_track_id>)
 * @param {function(Object,Object)} callback An optional callback that receives 2 parameters. The first
 * one is the error object (null if no error), and the second is the value if the request succeeded.
 * @return {Object} Null if a callback is provided, a `Promise` object otherwise
 */
function getAudioAnalysisForTrack(trackId, callback) {
  var requestData = {};
  requestData.url = _baseUri + '/audio-analysis/' + trackId;
  return _checkParamsAndPerformRequest(requestData, {}, callback);
};

/**
 * Create a playlist-style listening experience based on seed artists, tracks and genres.
 * See [Get Recommendations Based on Seeds](https://developer.spotify.com/web-api/get-recommendations/) on
 * the Spotify Developer site for more information about the endpoint.
 *
 * @param {Object} options A JSON object with options that can be passed
 * @param {function(Object,Object)} callback An optional callback that receives 2 parameters. The first
 * one is the error object (null if no error), and the second is the value if the request succeeded.
 * @return {Object} Null if a callback is provided, a `Promise` object otherwise
 */
function getRecommendations(options, callback) {
  var requestData = {
    url: _baseUri + '/recommendations'
  };
  return _checkParamsAndPerformRequest(requestData, options, callback);
};

/**
 * Retrieve a list of available genres seed parameter values for recommendations.
 * See [Available Genre Seeds](https://developer.spotify.com/web-api/get-recommendations/#available-genre-seeds) on
 * the Spotify Developer site for more information about the endpoint.
 *
 * @param {function(Object,Object)} callback An optional callback that receives 2 parameters. The first
 * one is the error object (null if no error), and the second is the value if the request succeeded.
 * @return {Object} Null if a callback is provided, a `Promise` object otherwise
 */
function getAvailableGenreSeeds(callback) {
  var requestData = {
    url: _baseUri + '/recommendations/available-genre-seeds'
  };
  return _checkParamsAndPerformRequest(requestData, {}, callback);
};

/**
 * Get information about a user’s available devices.
 * See [Get a User’s Available Devices](https://developer.spotify.com/web-api/get-a-users-available-devices/) on
 * the Spotify Developer site for more information about the endpoint.
 *
 * @param {function(Object,Object)} callback An optional callback that receives 2 parameters. The first
 * one is the error object (null if no error), and the second is the value if the request succeeded.
 * @return {Object} Null if a callback is provided, a `Promise` object otherwise
 */
function getPlaybackQueue(callback) {
    return _performRequest({url: _baseUri + '/me/player/queue'}, callback)
}

function getMyDevices(callback) {
  var requestData = {
    url: _baseUri + '/me/player/devices'
  };
  return _checkParamsAndPerformRequest(requestData, {}, callback);
};

/**
 * Get information about the user’s current playback state, including track, track progress, and active device.
 * See [Get Information About The User’s Current Playback](https://developer.spotify.com/web-api/get-information-about-the-users-current-playback/) on
 * the Spotify Developer site for more information about the endpoint.
 *
 * @param {Object} options A JSON object with options that can be passed.
 * @param {function(Object,Object)} callback An optional callback that receives 2 parameters. The first
 * one is the error object (null if no error), and the second is the value if the request succeeded.
 * @return {Object} Null if a callback is provided, a `Promise` object otherwise
 */
function getMyCurrentPlaybackState(options, callback) {
  var requestData = {
    url: _baseUri + '/me/player'
  };
  return _checkParamsAndPerformRequest(requestData, options, callback);
};

/**
 * Get the object currently being played on the user’s Spotify account.
 * See [Get the User’s Currently Playing Track](https://developer.spotify.com/web-api/get-the-users-currently-playing-track/) on
 * the Spotify Developer site for more information about the endpoint.
 *
 * @param {Object} options A JSON object with options that can be passed.
 * @param {function(Object,Object)} callback An optional callback that receives 2 parameters. The first
 * one is the error object (null if no error), and the second is the value if the request succeeded.
 * @return {Object} Null if a callback is provided, a `Promise` object otherwise
 */
function getMyCurrentPlayingTrack(options, callback) {
  var requestData = {
    url: _baseUri + '/me/player/currently-playing'
  };
  return _checkParamsAndPerformRequest(requestData, options, callback);
};

/**
 * Transfer playback to a new device and determine if it should start playing.
 * See [Transfer a User’s Playback](https://developer.spotify.com/web-api/transfer-a-users-playback/) on
 * the Spotify Developer site for more information about the endpoint.
 *
 * @param {Array<string>} deviceIds A JSON array containing the ID of the device on which playback should be started/transferred.
 * @param {Object} options A JSON object with options that can be passed.
 * @param {function(Object,Object)} callback An optional callback that receives 2 parameters. The first
 * one is the error object (null if no error), and the second is the value if the request succeeded.
 * @return {Object} Null if a callback is provided, a `Promise` object otherwise
 */
function transferMyPlayback(deviceIds, options, callback) {
  var postData = options || {};
  postData.device_ids = deviceIds;
  var requestData = {
    type: 'PUT',
    playbackCommand: true,
    url: _baseUri + '/me/player',
    postData: postData
  };
  return _checkParamsAndPerformRequest(requestData, options, callback);
};

/**
 * Start a new context or resume current playback on the user’s active device.
 * See [Start/Resume a User’s Playback](https://developer.spotify.com/web-api/start-a-users-playback/) on
 * the Spotify Developer site for more information about the endpoint.
 *
 * @param {Object} options A JSON object with options that can be passed.
 * @param {function(Object,Object)} callback An optional callback that receives 2 parameters. The first
 * one is the error object (null if no error), and the second is the value if the request succeeded.
 * @return {Object} Null if a callback is provided, a `Promise` object otherwise
 */
function play(options, callback) {
  var params = 'device_id' in options ? {device_id: options.device_id} : null;
  var postData = {};
  ['context_uri', 'uris', 'offset', 'position_ms'].forEach(function(field) {
    if (field in options) {
      postData[field] = options[field];
    }
  });
  var requestData = {
    type: 'PUT',
    playbackCommand: true,
    url: _baseUri + '/me/player/play',
    contentType: 'application/json',
    params: params,
    postData: postData
  };

  // need to clear options so it doesn't add all of them to the query params
  var newOptions = typeof options === 'function' ? options : {};
  return _checkParamsAndPerformRequest(requestData, newOptions, callback);
};

/**
 * Pause playback on the user’s account.
 * See [Pause a User’s Playback](https://developer.spotify.com/web-api/pause-a-users-playback/) on
 * the Spotify Developer site for more information about the endpoint.
 *
 * @param {Object} options A JSON object with options that can be passed.
 * @param {function(Object,Object)} callback An optional callback that receives 2 parameters. The first
 * one is the error object (null if no error), and the second is the value if the request succeeded.
 * @return {Object} Null if a callback is provided, a `Promise` object otherwise
 */
function pause(options, callback) {
  var params = 'device_id' in options ? {device_id: options.device_id} : null;
  var requestData = {
    type: 'PUT',
    playbackCommand: true,
    url: _baseUri + '/me/player/pause',
    params: params
  };
  return _checkParamsAndPerformRequest(requestData, options, callback);
};

/**
 * Skips to next track in the user’s queue.
 * See [Skip User’s Playback To Next Track](https://developer.spotify.com/web-api/skip-users-playback-to-next-track/) on
 * the Spotify Developer site for more information about the endpoint.
 *
 * @param {Object} options A JSON object with options that can be passed.
 * @param {function(Object,Object)} callback An optional callback that receives 2 parameters. The first
 * one is the error object (null if no error), and the second is the value if the request succeeded.
 * @return {Object} Null if a callback is provided, a `Promise` object otherwise
 */
function skipToNext(options, callback) {
  var params = 'device_id' in options ? {device_id: options.device_id} : null;
  var requestData = {
    type: 'POST',
    playbackCommand: true,
    url: _baseUri + '/me/player/next',
    params: params
  };
  return _checkParamsAndPerformRequest(requestData, options, callback);
};

/**
 * Skips to previous track in the user’s queue.
 * Note that this will ALWAYS skip to the previous track, regardless of the current track’s progress.
 * Returning to the start of the current track should be performed using `.seek()`
 * See [Skip User’s Playback To Previous Track](https://developer.spotify.com/web-api/skip-users-playback-to-next-track/) on
 * the Spotify Developer site for more information about the endpoint.
 *
 * @param {Object} options A JSON object with options that can be passed.
 * @param {function(Object,Object)} callback An optional callback that receives 2 parameters. The first
 * one is the error object (null if no error), and the second is the value if the request succeeded.
 * @return {Object} Null if a callback is provided, a `Promise` object otherwise
 */
function skipToPrevious(options, callback) {
  var params = 'device_id' in options ? {device_id: options.device_id} : null;
  var requestData = {
    type: 'POST',
    playbackCommand: true,
    url: _baseUri + '/me/player/previous',
    params: params
  };
  return _checkParamsAndPerformRequest(requestData, options, callback);
};

/**
 * Seeks to the given position in the user’s currently playing track.
 * See [Seek To Position In Currently Playing Track](https://developer.spotify.com/web-api/seek-to-position-in-currently-playing-track/) on
 * the Spotify Developer site for more information about the endpoint.
 *
 * @param {number} position_ms The position in milliseconds to seek to. Must be a positive number.
 * @param {Object} options A JSON object with options that can be passed.
 * @param {function(Object,Object)} callback An optional callback that receives 2 parameters. The first
 * one is the error object (null if no error), and the second is the value if the request succeeded.
 * @return {Object} Null if a callback is provided, a `Promise` object otherwise
 */
function seek(position_ms, options, callback) {
  var params = {
    position_ms: position_ms
  };
  if ('device_id' in options) {
    params.device_id = options.device_id;
  }
  var requestData = {
    type: 'PUT',
    playbackCommand: true,
    url: _baseUri + '/me/player/seek',
    params: params
  };
  return _checkParamsAndPerformRequest(requestData, options, callback);
};

/**
 * Set the repeat mode for the user’s playback. Options are repeat-track, repeat-context, and off.
 * See [Set Repeat Mode On User’s Playback](https://developer.spotify.com/web-api/set-repeat-mode-on-users-playback/) on
 * the Spotify Developer site for more information about the endpoint.
 *
 * @param {String} state A string set to 'track', 'context' or 'off'.
 * @param {Object} options A JSON object with options that can be passed.
 * @param {function(Object,Object)} callback An optional callback that receives 2 parameters. The first
 * one is the error object (null if no error), and the second is the value if the request succeeded.
 * @return {Object} Null if a callback is provided, a `Promise` object otherwise
 */
function setRepeat(state, options, callback) {
  var params = {
    state: state
  };
  if ('device_id' in options) {
    params.device_id = options.device_id;
  }
  var requestData = {
    type: 'PUT',
    playbackCommand: true,
    url: _baseUri + '/me/player/repeat',
    params: params
  };
  return _checkParamsAndPerformRequest(requestData, options, callback);
};

/**
 * Set the volume for the user’s current playback device.
 * See [Set Volume For User’s Playback](https://developer.spotify.com/web-api/set-volume-for-users-playback/) on
 * the Spotify Developer site for more information about the endpoint.
 *
 * @param {number} volume_percent The volume to set. Must be a value from 0 to 100 inclusive.
 * @param {Object} options A JSON object with options that can be passed.
 * @param {function(Object,Object)} callback An optional callback that receives 2 parameters. The first
 * one is the error object (null if no error), and the second is the value if the request succeeded.
 * @return {Object} Null if a callback is provided, a `Promise` object otherwise
 */
function setVolume(volume_percent, options, callback) {
  var params = {
    volume_percent: volume_percent
  };
  if ('device_id' in options) {
    params.device_id = options.device_id;
  }
  var requestData = {
    type: 'PUT',
    playbackCommand: true,
    url: _baseUri + '/me/player/volume',
    params: params
  };
  return _checkParamsAndPerformRequest(requestData, options, callback);
};

/**
 * Toggle shuffle on or off for user’s playback.
 * See [Toggle Shuffle For User’s Playback](https://developer.spotify.com/web-api/toggle-shuffle-for-users-playback/) on
 * the Spotify Developer site for more information about the endpoint.
 *
 * @param {bool} state Whether or not to shuffle user's playback.
 * @param {Object} options A JSON object with options that can be passed.
 * @param {function(Object,Object)} callback An optional callback that receives 2 parameters. The first
 * one is the error object (null if no error), and the second is the value if the request succeeded.
 * @return {Object} Null if a callback is provided, a `Promise` object otherwise
 */
function setShuffle(state, options, callback) {
  var params = {
    state: state
  };
  if ('device_id' in options) {
    params.device_id = options.device_id;
  }
  var requestData = {
    type: 'PUT',
    playbackCommand: true,
    url: _baseUri + '/me/player/shuffle',
    params: params
  };
  return _checkParamsAndPerformRequest(requestData, options, callback);
};

/**
 * Gets the access token in use.
 *
 * @return {string} accessToken The access token
 */
function getAccessToken() {
  return _accessToken;
};

// Access-token replacement and cache invalidation are handled by setAccessToken above.

var ItemType = {
    Album: 0,
    Artist: 1,
    Playlist: 2,
    Track: 3
}


// Audiobooks and podcasts (Spotify Web API, Personal and Business tiers).
function spokenGet(path, options, callback) {
    return _performRequest({url: _baseUri + path, params: options || {}}, callback)
}

function searchSpoken(query, kind, options, callback) {
    var params = _extend({q: query, type: kind}, options || {})
    spokenGet('/search', params, function(error, data) {
        callback(error, data ? data[kind === 'audiobook' ? 'audiobooks' : kind === 'show' ? 'shows' : 'episodes'] : null)
    })
}

function getSavedSpoken(kind, options, callback) {
    var path = kind === 'audiobook' ? '/me/audiobooks' : kind === 'show' ? '/me/shows' : '/me/episodes'
    spokenGet(path, options, callback)
}

function getSpokenChildren(kind, id, options, callback) {
    var path = kind === 'audiobook' ? '/audiobooks/' + encodeURIComponent(id) + '/chapters'
                                     : '/shows/' + encodeURIComponent(id) + '/episodes'
    spokenGet(path, options, callback)
}

function getSpokenDetails(kind, id, callback) {
    var path = kind === 'audiobook' ? 'audiobooks' : kind === 'show' ? 'shows' : kind === 'chapter' ? 'chapters' : 'episodes'
    spokenGet('/' + path + '/' + encodeURIComponent(id), {}, callback)
}

function spokenLibraryContains(uri, callback) {
    spokenGet('/me/library/contains', {uris: uri}, callback)
}

function setSpokenSaved(uri, saved, callback) {
    return _performRequest({type: saved ? 'PUT' : 'DELETE',
        url: _baseUri + '/me/library', params: {uris: uri}}, callback)
}



// Current generic library contains endpoint; batch large lists in order.
function containsLibraryIds(kind, ids, callback) {
    var values = []
    function next(offset) {
        if (offset >= ids.length) { callback(null, values); return }
        var uris = ids.slice(offset, offset + 40).map(function(id) { return 'spotify:' + kind + ':' + id })
        spokenLibraryContains(uris.join(','), function(error, data) {
            if (error || !Array.isArray(data) || data.length !== uris.length) {
                callback(error || {message: 'Invalid library response'}); return
            }
            values = values.concat(data)
            next(offset + uris.length)
        })
    }
    next(0)
}
