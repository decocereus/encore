#import <AppKit/AppKit.h>
#import <CoreAudio/CoreAudio.h>
#import <Foundation/Foundation.h>
#import <ImageIO/ImageIO.h>
#import <MediaPlayer/MediaPlayer.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>
#import <WebKit/WebKit.h>
#import <fcntl.h>
#import <pthread.h>
#import <stdint.h>
#import <string.h>
#import <unistd.h>

extern void *blood_mac_nswindow(uint64_t host);

static NSString *const kEncoreUserAgent =
    @"Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/26.0 Safari/605.1.15";
static NSString *const kEncoreHomeURL = @"https://music.youtube.com";
static NSString *const kEncoreSignInURL =
    @"https://accounts.google.com/ServiceLogin?service=youtube&uilel=3&continue="
    @"https%3A%2F%2Fwww.youtube.com%2Fsignin%3Faction_handle_signin%3Dtrue%26app%3Ddesktop%26next%3Dhttps%253A%252F%252Fmusic.youtube.com%252F";

static NSString *const kMediaHandlersScript =
@"(() => {\n"
@"  const ms = navigator.mediaSession;\n"
@"  if (!ms || window.__ytmbarMedia) return;\n"
@"  const handlers = {};\n"
@"  const original = ms.setActionHandler.bind(ms);\n"
@"  ms.setActionHandler = (action, handler) => { handlers[action] = handler; return original(action, handler); };\n"
@"  window.__ytmbarMedia = handlers;\n"
@"})();\n";

static NSString *const kHidePasskeysScript =
@"(() => {\n"
@"  try { Object.defineProperty(window, 'PublicKeyCredential', { value: undefined, configurable: true }); } catch (e) {}\n"
@"  const creds = navigator.credentials;\n"
@"  if (!creds) return;\n"
@"  const refuse = () => Promise.reject(new DOMException('Passkeys are not available here.', 'NotAllowedError'));\n"
@"  const get = creds.get && creds.get.bind(creds), create = creds.create && creds.create.bind(creds);\n"
@"  creds.get = (options) => options && options.publicKey ? refuse() : get(options);\n"
@"  creds.create = (options) => options && options.publicKey ? refuse() : create(options);\n"
@"})();\n";

static NSString *const kBridgeScript =
@"(() => {\n"
@"  if (window.__ytmbar) return;\n"
@"  const video = () => document.querySelector('#movie_player video') || document.querySelector('video');\n"
@"  const player = () => document.querySelector('#movie_player');\n"
@"  const bar = (sel) => document.querySelector('ytmusic-player-bar ' + sel);\n"
@"  const text = (el) => ((el && el.textContent) || '').trim();\n"
@"  const queueItems = () => [...document.querySelectorAll('ytmusic-player-queue ytmusic-player-queue-item')];\n"
@"  function queueThumb(el) {\n"
@"    const data = el.data || (el.__data && el.__data.data);\n"
@"    const thumbs = data && data.thumbnail && data.thumbnail.thumbnails;\n"
@"    if (thumbs && thumbs.length) return thumbs[thumbs.length - 1].url;\n"
@"    const img = el.querySelector('img');\n"
@"    return img && img.src && !img.src.startsWith('data:') ? img.src : '';\n"
@"  }\n"
@"  function queue() {\n"
@"    return queueItems().map((el, index) => ({\n"
@"      index,\n"
@"      title: text(el.querySelector('.song-title')),\n"
@"      artist: text(el.querySelector('.byline')),\n"
@"      thumb: queueThumb(el),\n"
@"      selected: el.hasAttribute('selected'),\n"
@"    }));\n"
@"  }\n"
@"  function bestArt(artwork) {\n"
@"    if (!artwork || !artwork.length) return '';\n"
@"    let best = artwork[artwork.length - 1];\n"
@"    let bestW = 0;\n"
@"    for (const a of artwork) {\n"
@"      const m = a && a.sizes && String(a.sizes).match(/(\\d+)x(\\d+)/);\n"
@"      const w = m ? parseInt(m[1], 10) : 0;\n"
@"      if (w >= bestW && a && a.src) { bestW = w; best = a; }\n"
@"    }\n"
@"    return (best && best.src) || '';\n"
@"  }\n"
@"  function read() {\n"
@"    const v = video();\n"
@"    const p = player();\n"
@"    const md = navigator.mediaSession && navigator.mediaSession.metadata;\n"
@"    const cfg = window.ytcfg;\n"
@"    const data = p && p.getVideoData ? p.getVideoData() : null;\n"
@"    const fin = (x, def) => (typeof x === 'number' && isFinite(x)) ? x : def;\n"
@"    return {\n"
@"      type: 'state',\n"
@"      videoId: (data && data.video_id) || '',\n"
@"      title: (md && md.title) || '',\n"
@"      artist: (md && md.artist) || '',\n"
@"      album: (md && md.album) || '',\n"
@"      art: bestArt(md && md.artwork),\n"
@"      playing: !!v && !v.paused && !v.ended,\n"
@"      position: fin(p && p.getCurrentTime ? p.getCurrentTime() : (v ? v.currentTime : 0), 0),\n"
@"      duration: fin(p && p.getDuration ? p.getDuration() : (v ? v.duration : 0), 0),\n"
@"      volume: fin(p && p.getVolume ? p.getVolume() : (v ? Math.round(v.volume * 100) : 100), 100),\n"
@"      signedIn: !!(cfg && cfg.get && cfg.get('LOGGED_IN')),\n"
@"      queue: queue(),\n"
@"    };\n"
@"  }\n"
@"  let lastKey = '';\n"
@"  function report(force) {\n"
@"    const s = read();\n"
@"    const key = JSON.stringify([s.videoId, s.title, s.artist, s.art, s.playing, Math.round(s.duration), s.volume, s.signedIn,\n"
@"      s.queue.map(q => q.title + (q.selected ? '*' : ''))]);\n"
@"    if (!force && key === lastKey) return;\n"
@"    lastKey = key;\n"
@"    window.webkit.messageHandlers.ytm.postMessage(s);\n"
@"  }\n"
@"  let duckFactor = 1;\n"
@"  function applyDuck() {\n"
@"    const v = video();\n"
@"    const p = player();\n"
@"    if (!v) return;\n"
@"    const base = p && p.getVolume ? p.getVolume() / 100 : 1;\n"
@"    const target = Math.max(0, Math.min(1, base * duckFactor));\n"
@"    if (Math.abs(v.volume - target) > 0.005) v.volume = target;\n"
@"  }\n"
@"  let holdPaused = false;\n"
@"  document.addEventListener('play', (e) => {\n"
@"    if (holdPaused && e.target instanceof HTMLMediaElement) e.target.pause();\n"
@"  }, true);\n"
@"  for (const ev of ['play', 'playing', 'pause', 'seeked', 'ended', 'waiting', 'loadedmetadata', 'volumechange']) {\n"
@"    document.addEventListener(ev, () => report(true), true);\n"
@"  }\n"
@"  document.addEventListener('volumechange', () => { if (duckFactor < 1) applyDuck(); }, true);\n"
@"  document.addEventListener('loadedmetadata', () => { if (duckFactor < 1) applyDuck(); }, true);\n"
@"  setInterval(() => report(false), 1000);\n"
@"  const style = document.createElement('style');\n"
@"  style.textContent = '::-webkit-scrollbar { display: none !important; }';\n"
@"  document.documentElement.appendChild(style);\n"
@"  async function innertube(path, body) {\n"
@"    const cfg = window.ytcfg;\n"
@"    const headers = {\n"
@"      'Content-Type': 'application/json',\n"
@"      'X-Goog-AuthUser': String(cfg.get('SESSION_INDEX') || 0),\n"
@"      'X-Origin': location.origin,\n"
@"    };\n"
@"    const sapisid = document.cookie.match(/(?:^|;\\s*)(?:SAPISID|__Secure-3PAPISID)=([^;]+)/);\n"
@"    if (sapisid) {\n"
@"      const ts = Math.floor(Date.now() / 1000);\n"
@"      const digest = await crypto.subtle.digest('SHA-1', new TextEncoder().encode(`${ts} ${sapisid[1]} ${location.origin}`));\n"
@"      const hex = [...new Uint8Array(digest)].map(b => b.toString(16).padStart(2, '0')).join('');\n"
@"      headers.Authorization = `SAPISIDHASH ${ts}_${hex}`;\n"
@"    }\n"
@"    const res = await fetch(`/youtubei/v1/${path}?prettyPrint=false&key=${cfg.get('INNERTUBE_API_KEY')}`, {\n"
@"      method: 'POST',\n"
@"      credentials: 'include',\n"
@"      headers,\n"
@"      body: JSON.stringify({ context: cfg.get('INNERTUBE_CONTEXT'), ...body }),\n"
@"    });\n"
@"    if (!res.ok) throw new Error(`InnerTube ${path} returned HTTP ${res.status}`);\n"
@"    return res.json();\n"
@"  }\n"
@"  function listItems(node, out = []) {\n"
@"    if (!node || typeof node !== 'object') return out;\n"
@"    if (node.musicResponsiveListItemRenderer) { out.push(node.musicResponsiveListItemRenderer); return out; }\n"
@"    for (const key in node) listItems(node[key], out);\n"
@"    return out;\n"
@"  }\n"
@"  const columnText = (col) =>\n"
@"    ((col && col.musicResponsiveListItemFlexColumnRenderer && col.musicResponsiveListItemFlexColumnRenderer.text.runs) || [])\n"
@"      .map(r => r.text).join('');\n"
@"  function toTrack(r) {\n"
@"    const overlay = r.overlay && r.overlay.musicItemThumbnailOverlayRenderer;\n"
@"    const watch = overlay && overlay.content.musicPlayButtonRenderer.playNavigationEndpoint;\n"
@"    const videoId = (r.playlistItemData && r.playlistItemData.videoId) || (watch && watch.watchEndpoint && watch.watchEndpoint.videoId);\n"
@"    if (!videoId) return null;\n"
@"    const thumbs = (r.thumbnail && r.thumbnail.musicThumbnailRenderer.thumbnail.thumbnails) || [];\n"
@"    const like = findKey(r.menu, 'likeButtonRenderer');\n"
@"    return {\n"
@"      videoId,\n"
@"      title: columnText(r.flexColumns && r.flexColumns[0]),\n"
@"      subtitle: columnText(r.flexColumns && r.flexColumns[1]),\n"
@"      thumb: thumbs.length ? thumbs[thumbs.length - 1].url : '',\n"
@"      likeStatus: (like && like.likeStatus) || '',\n"
@"    };\n"
@"  }\n"
@"  const runsText = (t) => ((t && t.runs) || []).map(r => r.text).join('');\n"
@"  const lastThumb = (thumbs) => (thumbs && thumbs.length ? thumbs[thumbs.length - 1].url : '');\n"
@"  function twoRowItems(node, out = []) {\n"
@"    if (!node || typeof node !== 'object') return out;\n"
@"    if (node.musicTwoRowItemRenderer) { out.push(node.musicTwoRowItemRenderer); return out; }\n"
@"    for (const key in node) twoRowItems(node[key], out);\n"
@"    return out;\n"
@"  }\n"
@"  function toCollection(r) {\n"
@"    const browse = r.navigationEndpoint && r.navigationEndpoint.browseEndpoint;\n"
@"    if (!browse || !browse.browseId) return null;\n"
@"    const thumbs = r.thumbnailRenderer && r.thumbnailRenderer.musicThumbnailRenderer\n"
@"      && r.thumbnailRenderer.musicThumbnailRenderer.thumbnail.thumbnails;\n"
@"    return { id: browse.browseId, title: runsText(r.title), subtitle: runsText(r.subtitle), thumb: lastThumb(thumbs) };\n"
@"  }\n"
@"  function findKey(node, key) {\n"
@"    if (!node || typeof node !== 'object') return null;\n"
@"    if (node[key]) return node[key];\n"
@"    for (const k in node) { const found = findKey(node[k], key); if (found) return found; }\n"
@"    return null;\n"
@"  }\n"
@"  function continuationToken(node) {\n"
@"    const item = findKey(node, 'continuationItemRenderer');\n"
@"    const command = item && findKey(item, 'continuationCommand');\n"
@"    if (command && command.token) return command.token;\n"
@"    const legacy = findKey(node, 'nextContinuationData');\n"
@"    return legacy && legacy.continuation;\n"
@"  }\n"
@"  async function allTracks(json) {\n"
@"    const seen = new Set();\n"
@"    const tracks = [];\n"
@"    const add = (node) => listItems(node).map(toTrack).filter(Boolean).forEach(t => {\n"
@"      if (!seen.has(t.videoId)) { seen.add(t.videoId); tracks.push(t); }\n"
@"    });\n"
@"    const shelf = findKey(json, 'musicPlaylistShelfRenderer') || json;\n"
@"    add(shelf);\n"
@"    let token = continuationToken(shelf);\n"
@"    for (let page = 0; token && page < 30; page++) {\n"
@"      const more = await innertube('browse', { continuation: token });\n"
@"      add(more);\n"
@"      token = continuationToken(more);\n"
@"    }\n"
@"    return tracks;\n"
@"  }\n"
@"  function collect(node, key, out = []) {\n"
@"    if (!node || typeof node !== 'object') return out;\n"
@"    if (node[key]) { out.push(node[key]); return out; }\n"
@"    for (const k in node) collect(node[k], key, out);\n"
@"    return out;\n"
@"  }\n"
@"  function skip(action, selector, method) {\n"
@"    const handler = window.__ytmbarMedia && window.__ytmbarMedia[action];\n"
@"    if (handler) { handler({ action }); return; }\n"
@"    const b = bar(selector);\n"
@"    if (b) { (b.querySelector('button') || b).click(); return; }\n"
@"    const p = player();\n"
@"    if (p && p[method]) p[method]();\n"
@"  }\n"
@"  const SONGS_FILTER = 'EgWKAQIIAWoMEA4QChADEAQQCRAF';\n"
@"  window.__ytmbar = {\n"
@"    report: () => report(true),\n"
@"    toggle() {\n"
@"      const b = bar('#play-pause-button');\n"
@"      if (b) return b.click();\n"
@"      const v = video();\n"
@"      if (v) v.paused ? v.play() : v.pause();\n"
@"    },\n"
@"    play() { const v = video(); if (v && v.paused) window.__ytmbar.toggle(); },\n"
@"    pause() { const v = video(); if (v && !v.paused) window.__ytmbar.toggle(); },\n"
@"    next() { skip('nexttrack', '.next-button', 'nextVideo'); },\n"
@"    prev() { skip('previoustrack', '.previous-button', 'previousVideo'); },\n"
@"    seek(t) {\n"
@"      const p = player();\n"
@"      if (p && p.seekTo) p.seekTo(t, true);\n"
@"      else if (video()) video().currentTime = t;\n"
@"    },\n"
@"    setVolume(n) {\n"
@"      const p = player();\n"
@"      if (p && p.setVolume) { p.setVolume(n); if (n > 0 && p.unMute) p.unMute(); }\n"
@"      else if (video()) video().volume = n / 100;\n"
@"      report(true);\n"
@"    },\n"
@"    playQueueItem(i) {\n"
@"      const el = queueItems()[i];\n"
@"      if (!el) return;\n"
@"      (el.querySelector('ytmusic-play-button-renderer') || el.querySelector('.song-info') || el).click();\n"
@"    },\n"
@"    playVideo(videoId) {\n"
@"      const app = document.querySelector('ytmusic-app');\n"
@"      const endpoint = { watchEndpoint: { videoId } };\n"
@"      if (app) app.dispatchEvent(new CustomEvent('yt-navigate', { bubbles: true, composed: true, detail: { endpoint } }));\n"
@"      else location.href = '/watch?v=' + encodeURIComponent(videoId);\n"
@"    },\n"
@"    duck(factor) { duckFactor = factor; applyDuck(); },\n"
@"    hold(on) { holdPaused = on; },\n"
@"    async account() {\n"
@"      const json = await innertube('account/account_menu', {});\n"
@"      const header = findKey(json, 'activeAccountHeaderRenderer') || {};\n"
@"      const runs = header.accountName && header.accountName.runs;\n"
@"      return runs && runs[0] ? runs[0].text : '';\n"
@"    },\n"
@"    async library() {\n"
@"      const json = await innertube('browse', { browseId: 'FEmusic_liked_playlists' });\n"
@"      return twoRowItems(json).map(toCollection).filter(c => c && c.id.startsWith('VL') && c.id !== 'VLSE');\n"
@"    },\n"
@"    async playlist(browseId) {\n"
@"      const json = await innertube('browse', { browseId });\n"
@"      const header = findKey(json, 'musicResponsiveHeaderRenderer') || findKey(json, 'musicDetailHeaderRenderer') || {};\n"
@"      const thumbs = findKey(header, 'thumbnails');\n"
@"      const edit = findKey(json, 'musicPlaylistEditHeaderRenderer');\n"
@"      return {\n"
@"        id: browseId,\n"
@"        title: runsText(header.title),\n"
@"        subtitle: [runsText(header.subtitle), runsText(header.secondSubtitle)].filter(Boolean).join(' · '),\n"
@"        thumb: lastThumb(thumbs),\n"
@"        editable: !!edit,\n"
@"        privacy: (edit && edit.privacy) || '',\n"
@"        tracks: await allTracks(json),\n"
@"      };\n"
@"    },\n"
@"    playPlaylist(browseId, videoId) {\n"
@"      const app = document.querySelector('ytmusic-app');\n"
@"      const playlistId = browseId.replace(/^VL/, '');\n"
@"      const endpoint = { watchEndpoint: videoId ? { videoId, playlistId } : { playlistId } };\n"
@"      if (app) app.dispatchEvent(new CustomEvent('yt-navigate', { bubbles: true, composed: true, detail: { endpoint } }));\n"
@"    },\n"
@"    async addablePlaylists() {\n"
@"      const json = await innertube('playlist/get_add_to_playlist', { videoIds: [''] });\n"
@"      return collect(json, 'playlistAddToOptionRenderer').filter(o => o.playlistId && o.playlistId !== 'LM').map(o => ({\n"
@"        id: o.playlistId,\n"
@"        title: runsText(o.title) || (o.title && o.title.simpleText) || '',\n"
@"        thumb: lastThumb(findKey(o, 'thumbnails')),\n"
@"      }));\n"
@"    },\n"
@"    async playlistVideoIds(playlistId) {\n"
@"      const json = await innertube('browse', { browseId: 'VL' + playlistId });\n"
@"      return (await allTracks(json)).map(t => t.videoId);\n"
@"    },\n"
@"    async setInPlaylist(playlistId, videoId, include) {\n"
@"      const action = include\n"
@"        ? { action: 'ACTION_ADD_VIDEO', addedVideoId: videoId, dedupeOption: 'DEDUPE_OPTION_SKIP' }\n"
@"        : { action: 'ACTION_REMOVE_VIDEO_BY_VIDEO_ID', removedVideoId: videoId };\n"
@"      const json = await innertube('browse/edit_playlist', { playlistId, actions: [action] });\n"
@"      if (json.status && json.status !== 'STATUS_SUCCEEDED') throw new Error(`YouTube Music couldn't update the playlist (${json.status}).`);\n"
@"      return true;\n"
@"    },\n"
@"    async likeStatus(videoId) {\n"
@"      const json = await innertube('next', { videoId, isAudioOnly: true });\n"
@"      const entity = findKey(json, 'likeStatusEntity');\n"
@"      const legacy = findKey(json, 'likeButtonRenderer');\n"
@"      return (entity && entity.likeStatus) || (legacy && legacy.likeStatus) || 'INDIFFERENT';\n"
@"    },\n"
@"    async rate(videoId, status) {\n"
@"      const path = { LIKE: 'like/like', DISLIKE: 'like/dislike', INDIFFERENT: 'like/removelike' }[status];\n"
@"      await innertube(path, { target: { videoId } });\n"
@"      return true;\n"
@"    },\n"
@"    async createPlaylist(title, privacy, videoIds) {\n"
@"      const json = await innertube('playlist/create', { title, description: '', privacyStatus: privacy, videoIds });\n"
@"      if (!json.playlistId) throw new Error(\"YouTube Music couldn't create the playlist.\");\n"
@"      return json.playlistId;\n"
@"    },\n"
@"    async editPlaylist(playlistId, title, privacy) {\n"
@"      const actions = [\n"
@"        { action: 'ACTION_SET_PLAYLIST_NAME', playlistName: title },\n"
@"        { action: 'ACTION_SET_PLAYLIST_PRIVACY', playlistPrivacy: privacy },\n"
@"      ];\n"
@"      const json = await innertube('browse/edit_playlist', { playlistId, actions });\n"
@"      if (json.status && json.status !== 'STATUS_SUCCEEDED') throw new Error(`YouTube Music couldn't update the playlist (${json.status}).`);\n"
@"      return true;\n"
@"    },\n"
@"    async deletePlaylist(playlistId) {\n"
@"      await innertube('playlist/delete', { playlistId });\n"
@"      return true;\n"
@"    },\n"
@"    async search(query) {\n"
@"      const json = await innertube('search', { query, params: SONGS_FILTER });\n"
@"      return listItems(json).map(toTrack).filter(Boolean).slice(0, 30);\n"
@"    },\n"
@"  };\n"
@"})();\n";

// MARK: - Helpers & Event Queue

static int g_wake_fds[2] = { -1, -1 };
static pthread_mutex_t g_ev_mu = PTHREAD_MUTEX_INITIALIZER;
static NSMutableArray<NSData *> *g_events = nil;

static pthread_mutex_t g_img_mu = PTHREAD_MUTEX_INITIALIZER;
static NSMutableDictionary<NSNumber *, NSData *> *g_images = nil;

static NSString *str_from_slice(const uint8_t *ptr, uint64_t len) {
    if (!ptr || len == 0) return @"";
    NSString *s = [[NSString alloc] initWithBytes:ptr length:(NSUInteger)len encoding:NSUTF8StringEncoding];
    return s ? s : @"";
}

static uint64_t copy_bytes_out(NSData *data, uint8_t *out, uint64_t cap) {
    if (!data || !out || cap == 0) return 0;
    uint64_t n = (uint64_t)data.length;
    if (n > cap) n = cap;
    memcpy(out, data.bytes, (size_t)n);
    return n;
}

static uint64_t copy_str_out(NSString *str, uint8_t *out, uint64_t cap) {
    if (!str) return 0;
    NSData *d = [str dataUsingEncoding:NSUTF8StringEncoding];
    return copy_bytes_out(d, out, cap);
}

static void push_json_dict(NSDictionary *dict) {
    if (!dict) return;
    NSData *data = nil;
    @try {
        NSError *err = nil;
        data = [NSJSONSerialization dataWithJSONObject:dict options:0 error:&err];
        if (err) data = nil;
    } @catch (NSException *ex) {
        (void)ex;
        return;
    }
    if (!data) return;
    pthread_mutex_lock(&g_ev_mu);
    if (!g_events) g_events = [NSMutableArray array];
    if (g_events.count < 1024) {
        [g_events addObject:data];
    }
    pthread_mutex_unlock(&g_ev_mu);
    if (g_wake_fds[1] >= 0) {
        uint8_t b = 1;
        ssize_t ignored = write(g_wake_fds[1], &b, 1);
        (void)ignored;
    }
}

static BOOL is_allowed_host(NSURL *url) {
    NSString *host = url.host.lowercaseString;
    if (!host || host.length == 0) return YES;
    static NSArray<NSString *> *allowed = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        allowed = @[
            @"youtube.com", @"google.com", @"gstatic.com",
            @"googleusercontent.com", @"ytimg.com", @"youtube-nocookie.com"
        ];
    });
    for (NSString *a in allowed) {
        if ([host isEqualToString:a] || [host hasSuffix:[@"." stringByAppendingString:a]]) {
            return YES;
        }
    }
    return NO;
}

// MARK: - Objective-C Coordinator

@interface EncoreCoordinator : NSObject <WKNavigationDelegate, WKUIDelegate, WKScriptMessageHandler>
@property (strong) NSStatusItem *statusItem;
@property (strong) NSWindow *webWindow;
@property (strong) WKWebView *webView;
@property (strong) WKWebView *signInWebView;
@property (assign) BOOL signInFinished;

@property (assign) BOOL statusPlaying;
@property (copy) NSString *statusTitle;
@property (copy) NSString *statusArtist;

@property (strong) id outsideClickMonitor;
@property (strong) id rightClickMonitor;
@property (strong) id resignKeyObserver;
@property (weak) NSWindow *trackedPanel;
@property (assign) CGFloat panelTopY;
@property (assign) BOOL panelHasTopY;
@property (assign) CFTimeInterval lastAutoHideAt;

@property (copy) NSString *nowPlayingArtURL;
@property (strong) MPMediaItemArtwork *nowPlayingArtwork;
@property (strong) NSURLSessionDataTask *artworkTask;
@property (copy) NSDictionary *lastNowPlayingPayload;

@property (strong) id sparkleController;
@property (strong) NSMutableArray<id> *sysObservers;
@end

static EncoreCoordinator *g_coord = nil;

@implementation EncoreCoordinator

- (instancetype)init {
    self = [super init];
    if (self) {
        _statusTitle = @"";
        _statusArtist = @"";
        _sysObservers = [NSMutableArray array];
    }
    return self;
}

- (void)setupStatusItem {
    self.statusItem = [[NSStatusBar systemStatusBar] statusItemWithLength:NSVariableStatusItemLength];
    NSStatusBarButton *btn = self.statusItem.button;
    if (btn) {
        btn.image = [self statusIconForPlaying:NO];
        btn.toolTip = @"Encore";
        btn.target = self;
        btn.action = @selector(statusItemClicked:);
        [btn sendActionOn:(NSEventMaskLeftMouseUp | NSEventMaskRightMouseUp)];
    }
}

- (NSImage *)statusIconForPlaying:(BOOL)playing {
    NSString *name = playing ? @"music.note" : @"music.note.list";
    NSImage *img = [NSImage imageWithSystemSymbolName:name accessibilityDescription:@"Encore"];
    [img setTemplate:YES];
    return img;
}

- (void)statusItemClicked:(id)sender {
    (void)sender;
    NSEvent *ev = [NSApp currentEvent];
    NSEventModifierFlags flags = ev ? ev.modifierFlags : 0;
    if (ev && (ev.type == NSEventTypeRightMouseUp || (flags & NSEventModifierFlagControl))) {
        push_json_dict(@{ @"kind": @"auto_hide" });
        NSMenu *menu = [self buildStatusMenu];
        self.statusItem.menu = menu;
        [self.statusItem.button performClick:nil];
        self.statusItem.menu = nil;
    } else if (flags & NSEventModifierFlagOption) {
        push_json_dict(@{ @"kind": @"status_option" });
    } else {
        // If clicking the status bar button just caused the panel to resign key and auto-hide
        // on mouseDown, don't immediately re-open it on mouseUp.
        if (CACurrentMediaTime() - self.lastAutoHideAt < 0.25) {
            self.lastAutoHideAt = 0.0;
            return;
        }
        push_json_dict(@{ @"kind": @"status_toggle" });
    }
}

- (NSMenu *)buildStatusMenu {
    NSMenu *menu = [[NSMenu alloc] initWithTitle:@"Encore"];
    if (self.statusTitle.length > 0) {
        NSString *label = self.statusArtist.length > 0
            ? [NSString stringWithFormat:@"%@ · %@", self.statusTitle, self.statusArtist]
            : self.statusTitle;
        NSMenuItem *titleItem = [[NSMenuItem alloc] initWithTitle:label action:nil keyEquivalent:@""];
        titleItem.enabled = NO;
        [menu addItem:titleItem];
        [menu addItem:[NSMenuItem separatorItem]];
    }
    [menu addItem:[self menuItem:(self.statusPlaying ? @"Pause" : @"Play") action:@"play_pause" key:@""]];
    [menu addItem:[self menuItem:@"Next" action:@"next" key:@""]];
    [menu addItem:[self menuItem:@"Previous" action:@"prev" key:@""]];
    [menu addItem:[NSMenuItem separatorItem]];
    [menu addItem:[self menuItem:@"Settings…" action:@"settings" key:@","]];
    [menu addItem:[self menuItem:@"Check for Updates…" action:@"updates" key:@""]];
    [menu addItem:[self menuItem:@"Show Web Player" action:@"web_player" key:@""]];
    [menu addItem:[NSMenuItem separatorItem]];
    [menu addItem:[self menuItem:@"Quit Encore" action:@"quit" key:@"q"]];
    return menu;
}

- (NSMenuItem *)menuItem:(NSString *)title action:(NSString *)actionId key:(NSString *)key {
    NSMenuItem *item = [[NSMenuItem alloc] initWithTitle:title action:@selector(statusMenuPicked:) keyEquivalent:key];
    item.target = self;
    item.representedObject = actionId;
    return item;
}

- (void)statusMenuPicked:(NSMenuItem *)item {
    NSString *act = item.representedObject;
    if (act) {
        push_json_dict(@{ @"kind": @"menu", @"action": act });
    }
}

- (void)popupMenuPicked:(NSMenuItem *)item {
    NSString *ident = item.representedObject;
    if (ident) {
        push_json_dict(@{ @"kind": @"popup_pick", @"id": ident });
    }
}

- (void)setupWebWindow {
    NSWindow *win = [[NSWindow alloc]
        initWithContentRect:NSMakeRect(0, 0, 1100, 760)
                  styleMask:(NSWindowStyleMaskTitled | NSWindowStyleMaskClosable |
                             NSWindowStyleMaskMiniaturizable | NSWindowStyleMaskResizable)
                    backing:NSBackingStoreBuffered
                      defer:NO];
    win.title = @"YouTube Music";
    win.releasedWhenClosed = NO;
    [win center];
    self.webWindow = win;
}

- (void)setupRemoteCommands {
    MPRemoteCommandCenter *cc = [MPRemoteCommandCenter sharedCommandCenter];
    void (^bind)(MPRemoteCommand *, NSString *) = ^(MPRemoteCommand *cmd, NSString *name) {
        cmd.enabled = YES;
        [cmd addTargetWithHandler:^MPRemoteCommandHandlerStatus(MPRemoteCommandEvent *ev) {
            (void)ev;
            push_json_dict(@{ @"kind": @"remote", @"cmd": name });
            return MPRemoteCommandHandlerStatusSuccess;
        }];
    };
    bind(cc.togglePlayPauseCommand, @"toggle");
    bind(cc.playCommand, @"play");
    bind(cc.pauseCommand, @"pause");
    bind(cc.nextTrackCommand, @"next");
    bind(cc.previousTrackCommand, @"prev");

    cc.changePlaybackPositionCommand.enabled = YES;
    [cc.changePlaybackPositionCommand addTargetWithHandler:^MPRemoteCommandHandlerStatus(MPRemoteCommandEvent *ev) {
        if ([ev isKindOfClass:[MPChangePlaybackPositionCommandEvent class]]) {
            MPChangePlaybackPositionCommandEvent *pe = (MPChangePlaybackPositionCommandEvent *)ev;
            push_json_dict(@{ @"kind": @"remote", @"cmd": @"seek", @"pos": @(pe.positionTime) });
            return MPRemoteCommandHandlerStatusSuccess;
        }
        return MPRemoteCommandHandlerStatusCommandFailed;
    }];
}

- (void)setupSystemObservers {
    NSNotificationCenter *dist = [NSDistributedNotificationCenter defaultCenter];
    NSNotificationCenter *ws = [[NSWorkspace sharedWorkspace] notificationCenter];
    void (^watch)(NSNotificationCenter *, NSNotificationName, NSString *) =
        ^(NSNotificationCenter *center, NSNotificationName name, NSString *tag) {
            id obs = [center addObserverForName:name object:nil queue:[NSOperationQueue mainQueue]
                                     usingBlock:^(NSNotification *n) {
                (void)n;
                push_json_dict(@{ @"kind": @"system", @"event": tag });
            }];
            if (obs) [self.sysObservers addObject:obs];
        };
    watch(dist, @"com.apple.screenIsLocked", @"screen_locked");
    watch(dist, @"com.apple.screenIsUnlocked", @"screen_unlocked");
    watch(ws, NSWorkspaceWillSleepNotification, @"will_sleep");
    watch(ws, NSWorkspaceDidWakeNotification, @"did_wake");
    watch(ws, NSWorkspaceScreensDidSleepNotification, @"screens_sleep");
    watch(ws, NSWorkspaceScreensDidWakeNotification, @"screens_wake");
    watch(ws, NSWorkspaceSessionDidResignActiveNotification, @"session_resign");
    watch(ws, NSWorkspaceSessionDidBecomeActiveNotification, @"session_become");
}

- (void)updaterWillRelaunchApplication:(id)updater {
    (void)updater;
    push_json_dict(@{ @"kind": @"menu", @"action": @"quit" });
}

- (void)tryLoadSparkle {
    NSString *fwPath = [[[NSBundle mainBundle] privateFrameworksPath] stringByAppendingPathComponent:@"Sparkle.framework"];
    if (fwPath && [[NSFileManager defaultManager] fileExistsAtPath:fwPath]) {
        NSBundle *b = [NSBundle bundleWithPath:fwPath];
        [b load];
    }
    Class cls = NSClassFromString(@"SPUStandardUpdaterController");
    if (cls) {
        SEL sel = NSSelectorFromString(@"initWithStartingUpdater:updaterDelegate:userDriverDelegate:");
        if ([cls instancesRespondToSelector:sel]) {
            id obj = [cls alloc];
            typedef id (*InitFn)(id, SEL, BOOL, id, id);
            InitFn fn = (InitFn)[obj methodForSelector:sel];
            self.sparkleController = fn(obj, sel, YES, self, nil);
        }
    }
}

- (void)loadProfileUUID:(NSString *)uuidStr {
    if (self.webView) {
        [self.webView pauseAllMediaPlaybackWithCompletionHandler:nil];
        [self.webView.configuration.userContentController removeScriptMessageHandlerForName:@"ytm"];
        [self.webView stopLoading];
        [self.webView removeFromSuperview];
        self.webView = nil;
    }

    WKWebViewConfiguration *cfg = [[WKWebViewConfiguration alloc] init];
    NSUUID *uuid = [[NSUUID alloc] initWithUUIDString:uuidStr];
    if (uuid) {
        if (@available(macOS 14.0, *)) {
            cfg.websiteDataStore = [WKWebsiteDataStore dataStoreForIdentifier:uuid];
        }
    }
    cfg.mediaTypesRequiringUserActionForPlayback = WKAudiovisualMediaTypeNone;
    WKUserContentController *ucc = cfg.userContentController;
    [ucc addUserScript:[[WKUserScript alloc] initWithSource:kMediaHandlersScript
                                              injectionTime:WKUserScriptInjectionTimeAtDocumentStart
                                           forMainFrameOnly:YES]];
    [ucc addUserScript:[[WKUserScript alloc] initWithSource:kBridgeScript
                                              injectionTime:WKUserScriptInjectionTimeAtDocumentEnd
                                           forMainFrameOnly:YES]];
    [ucc addScriptMessageHandler:self name:@"ytm"];

    WKWebView *wv = [[WKWebView alloc] initWithFrame:NSMakeRect(0, 0, 1000, 720) configuration:cfg];
    wv.customUserAgent = kEncoreUserAgent;
    wv.UIDelegate = self;
    wv.navigationDelegate = self;
    wv.allowsBackForwardNavigationGestures = YES;
    wv.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;

    NSView *container = [[NSView alloc] initWithFrame:self.webWindow.contentView.bounds];
    wv.frame = container.bounds;
    [container addSubview:wv];
    self.webWindow.contentView = container;

    self.webView = wv;
    NSURL *url = [NSURL URLWithString:kEncoreHomeURL];
    [wv loadRequest:[NSURLRequest requestWithURL:url]];
}

- (void)showSignInInWindow:(NSWindow *)win x:(CGFloat)x y:(CGFloat)y w:(CGFloat)w h:(CGFloat)h {
    [self hideSignIn];
    if (!win || !win.contentView) return;

    WKWebViewConfiguration *cfg = [[WKWebViewConfiguration alloc] init];
    if (self.webView && self.webView.configuration.websiteDataStore) {
        cfg.websiteDataStore = self.webView.configuration.websiteDataStore;
    }
    [cfg.userContentController addUserScript:[[WKUserScript alloc]
        initWithSource:kHidePasskeysScript
         injectionTime:WKUserScriptInjectionTimeAtDocumentStart
      forMainFrameOnly:NO]];

    NSView *root = win.contentView;
    CGFloat rootH = root.bounds.size.height;
    // Convert top-left coordinates to AppKit bottom-left coordinates.
    NSRect frame = NSMakeRect(x, rootH - y - h, w, h);
    WKWebView *wv = [[WKWebView alloc] initWithFrame:frame configuration:cfg];
    wv.customUserAgent = kEncoreUserAgent;
    wv.navigationDelegate = self;
    wv.UIDelegate = self;
    [wv setValue:@NO forKey:@"drawsBackground"];
    wv.wantsLayer = YES;
    wv.layer.cornerRadius = 18.0;
    wv.layer.cornerCurve = kCACornerCurveContinuous;
    wv.layer.masksToBounds = YES;
    self.signInFinished = NO;
    self.signInWebView = wv;

    [root addSubview:wv];
    push_json_dict(@{ @"kind": @"signin_loading", @"loading": @YES });
    [wv loadRequest:[NSURLRequest requestWithURL:[NSURL URLWithString:kEncoreSignInURL]]];
}

- (void)hideSignIn {
    if (self.signInWebView) {
        self.signInWebView.navigationDelegate = nil;
        self.signInWebView.UIDelegate = nil;
        [self.signInWebView stopLoading];
        [self.signInWebView removeFromSuperview];
        self.signInWebView = nil;
    }
}

// MARK: WKScriptMessageHandler

- (void)userContentController:(WKUserContentController *)userContentController
      didReceiveScriptMessage:(WKScriptMessage *)message {
    (void)userContentController;
    if ([message.body isKindOfClass:[NSDictionary class]]) {
        NSDictionary *dict = (NSDictionary *)message.body;
        if ([dict[@"type"] isEqualToString:@"state"]) {
            push_json_dict(@{ @"kind": @"player_state", @"state": dict });
        }
    }
}

// MARK: WKNavigationDelegate / WKUIDelegate

- (void)webView:(WKWebView *)webView
    decidePolicyForNavigationAction:(WKNavigationAction *)navigationAction
    decisionHandler:(void (^)(WKNavigationActionPolicy))decisionHandler {
    if (webView == self.signInWebView) {
        if (navigationAction.targetFrame.isMainFrame &&
            [navigationAction.request.URL.host isEqualToString:@"music.youtube.com"]) {
            decisionHandler(WKNavigationActionPolicyCancel);
            if (!self.signInFinished) {
                self.signInFinished = YES;
                push_json_dict(@{ @"kind": @"signin_done" });
            }
            return;
        }
        decisionHandler(WKNavigationActionPolicyAllow);
        return;
    }
    if (navigationAction.navigationType == WKNavigationTypeLinkActivated &&
        navigationAction.request.URL && !is_allowed_host(navigationAction.request.URL)) {
        [[NSWorkspace sharedWorkspace] openURL:navigationAction.request.URL];
        decisionHandler(WKNavigationActionPolicyCancel);
        return;
    }
    decisionHandler(WKNavigationActionPolicyAllow);
}

- (void)webView:(WKWebView *)webView didStartProvisionalNavigation:(WKNavigation *)navigation {
    (void)navigation;
    if (webView == self.signInWebView) {
        push_json_dict(@{ @"kind": @"signin_loading", @"loading": @YES });
    }
}

- (void)webView:(WKWebView *)webView didFinishNavigation:(WKNavigation *)navigation {
    (void)navigation;
    if (webView == self.signInWebView) {
        push_json_dict(@{ @"kind": @"signin_loading", @"loading": @NO });
        [webView.window makeFirstResponder:webView];
    } else if (webView == self.webView) {
        push_json_dict(@{ @"kind": @"page_loaded" });
    }
}

- (void)webView:(WKWebView *)webView didFailNavigation:(WKNavigation *)navigation withError:(NSError *)error {
    (void)navigation; (void)error;
    if (webView == self.signInWebView) {
        push_json_dict(@{ @"kind": @"signin_loading", @"loading": @NO });
    }
}

- (WKWebView *)webView:(WKWebView *)webView
    createWebViewWithConfiguration:(WKWebViewConfiguration *)configuration
               forNavigationAction:(WKNavigationAction *)navigationAction
                    windowFeatures:(WKWindowFeatures *)windowFeatures {
    (void)configuration; (void)windowFeatures;
    NSURL *url = navigationAction.request.URL;
    if (url) {
        if (webView == self.signInWebView) {
            if ([url.host hasSuffix:@"accounts.google.com"]) {
                [webView loadRequest:navigationAction.request];
            } else {
                [[NSWorkspace sharedWorkspace] openURL:url];
            }
        } else {
            if (is_allowed_host(url)) {
                [webView loadRequest:navigationAction.request];
            } else {
                [[NSWorkspace sharedWorkspace] openURL:url];
            }
        }
    }
    return nil;
}

// MARK: Async JS Bridge with Readiness Wait + Retry

- (void)askJSReqID:(uint64_t)reqId
            script:(NSString *)script
              args:(NSDictionary *)args
             retry:(BOOL)retry
          attempts:(int)attemptsLeft {
    WKWebView *wv = self.webView;
    if (!wv) {
        push_json_dict(@{ @"kind": @"rpc", @"id": @(reqId), @"ok": @NO,
                          @"error": @"YouTube Music didn't finish loading. Check your connection and try again." });
        return;
    }
    NSString *check = @"return !!(window.__ytmbar && window.ytcfg && window.ytcfg.get('INNERTUBE_API_KEY'))";
    [wv callAsyncJavaScript:check arguments:@{} inFrame:nil inContentWorld:WKContentWorld.pageWorld
          completionHandler:^(id res, NSError *err) {
        BOOL ready = (!err && [res isKindOfClass:[NSNumber class]] && [res boolValue]);
        if (!ready) {
            if (attemptsLeft > 0) {
                dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(250 * NSEC_PER_MSEC)),
                               dispatch_get_main_queue(), ^{
                    [self askJSReqID:reqId script:script args:args retry:retry attempts:(attemptsLeft - 1)];
                });
            } else {
                push_json_dict(@{ @"kind": @"rpc", @"id": @(reqId), @"ok": @NO,
                                  @"error": @"YouTube Music didn't finish loading. Check your connection and try again." });
            }
            return;
        }
        [wv callAsyncJavaScript:script arguments:(args ? args : @{}) inFrame:nil
                 inContentWorld:WKContentWorld.pageWorld
              completionHandler:^(id result, NSError *callErr) {
            if (callErr) {
                if (retry) {
                    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1500 * NSEC_PER_MSEC)),
                                   dispatch_get_main_queue(), ^{
                        [self askJSReqID:reqId script:script args:args retry:NO attempts:40];
                    });
                } else {
                    NSString *msg = callErr.userInfo[@"WKJavaScriptExceptionMessage"]
                        ?: callErr.localizedDescription ?: @"Request failed.";
                    push_json_dict(@{ @"kind": @"rpc", @"id": @(reqId), @"ok": @NO, @"error": msg });
                }
                return;
            }
            id safe = result ? result : [NSNull null];
            push_json_dict(@{ @"kind": @"rpc", @"id": @(reqId), @"ok": @YES, @"data": safe });
        }];
    }];
}

// MARK: Panel Monitoring & Positioning

- (void)removePanelMonitors {
    if (self.outsideClickMonitor) {
        [NSEvent removeMonitor:self.outsideClickMonitor];
        self.outsideClickMonitor = nil;
    }
    if (self.rightClickMonitor) {
        [NSEvent removeMonitor:self.rightClickMonitor];
        self.rightClickMonitor = nil;
    }
    if (self.resignKeyObserver) {
        [[NSNotificationCenter defaultCenter] removeObserver:self.resignKeyObserver];
        self.resignKeyObserver = nil;
    }
}

- (void)showAndPositionPanel:(NSWindow *)win width:(CGFloat)w height:(CGFloat)h {
    if (!win) return;
    self.trackedPanel = win;
    win.level = NSStatusWindowLevel;
    win.hasShadow = NO;
    win.movable = NO;
    win.hidesOnDeactivate = NO;
    win.collectionBehavior = NSWindowCollectionBehaviorCanJoinAllSpaces |
                             NSWindowCollectionBehaviorFullScreenAuxiliary |
                             NSWindowCollectionBehaviorTransient |
                             NSWindowCollectionBehaviorIgnoresCycle;

    NSScreen *screen = self.statusItem.button.window.screen ?: [NSScreen mainScreen] ?: NSScreen.screens.firstObject;
    NSRect vis = screen ? screen.visibleFrame : NSMakeRect(0, 0, 1440, 900);
    CGFloat x = NSMaxX(vis) - w - 12.0;
    NSStatusBarButton *btn = self.statusItem.button;
    if (btn && btn.window && screen) {
        NSRect bRect = [btn.window convertRectToScreen:[btn convertRect:btn.bounds toView:nil]];
        if (NSPointInRect(NSMakePoint(NSMidX(bRect), NSMidY(bRect)), screen.frame)) {
            x = NSMidX(bRect) - w / 2.0;
        }
    }
    if (x < NSMinX(vis) + 8.0) x = NSMinX(vis) + 8.0;
    if (x > NSMaxX(vis) - w - 8.0) x = NSMaxX(vis) - w - 8.0;
    CGFloat top = NSMaxY(vis) - 6.0;
    self.panelTopY = top;
    self.panelHasTopY = YES;

    [win setFrame:NSMakeRect(x, top - h, w, h) display:YES];
    [win orderFrontRegardless];
    [win makeKeyWindow];

    [self removePanelMonitors];
    __weak EncoreCoordinator *weakSelf = self;
    self.outsideClickMonitor = [NSEvent addGlobalMonitorForEventsMatchingMask:(NSEventMaskLeftMouseDown | NSEventMaskRightMouseDown)
                                                                      handler:^(NSEvent *ev) {
        (void)ev;
        EncoreCoordinator *strong = weakSelf;
        if (strong) {
            NSStatusBarButton *b = strong.statusItem.button;
            if (b && b.window) {
                NSRect br = [b.window convertRectToScreen:[b convertRect:b.bounds toView:nil]];
                if (NSPointInRect([NSEvent mouseLocation], br)) {
                    return;
                }
            }
            strong.lastAutoHideAt = CACurrentMediaTime();
        }
        push_json_dict(@{ @"kind": @"auto_hide" });
    }];
    self.rightClickMonitor = [NSEvent addLocalMonitorForEventsMatchingMask:NSEventMaskRightMouseDown
                                                                   handler:^NSEvent *(NSEvent *ev) {
        EncoreCoordinator *strong = weakSelf;
        if (strong && ev.window == strong.trackedPanel && strong.trackedPanel.contentView) {
            NSPoint pt = [strong.trackedPanel.contentView convertPoint:ev.locationInWindow fromView:nil];
            CGFloat ch = strong.trackedPanel.contentView.bounds.size.height;
            push_json_dict(@{ @"kind": @"panel_right_click", @"x": @(pt.x), @"y": @(ch - pt.y) });
            return nil;
        }
        return ev;
    }];
    self.resignKeyObserver = [[NSNotificationCenter defaultCenter]
        addObserverForName:NSWindowDidResignKeyNotification
                    object:win
                     queue:[NSOperationQueue mainQueue]
                usingBlock:^(NSNotification *n) {
        (void)n;
        EncoreCoordinator *strong = weakSelf;
        if (strong) strong.lastAutoHideAt = CACurrentMediaTime();
        push_json_dict(@{ @"kind": @"auto_hide" });
    }];
}

- (void)resizeTrackedPanel:(NSWindow *)win width:(CGFloat)w height:(CGFloat)h {
    if (!win) return;
    NSRect cur = win.frame;
    CGFloat top = self.panelHasTopY ? self.panelTopY : NSMaxY(cur);
    [win setFrame:NSMakeRect(cur.origin.x, top - h, w, h) display:YES];
}

// MARK: Now Playing

- (void)applyNowPlaying:(NSDictionary *)payload {
    self.lastNowPlayingPayload = payload;
    MPNowPlayingInfoCenter *center = [MPNowPlayingInfoCenter defaultCenter];
    NSString *title = payload[@"title"] ?: @"";
    if (title.length == 0) {
        center.nowPlayingInfo = nil;
        center.playbackState = MPNowPlayingPlaybackStateStopped;
        return;
    }
    NSString *artist = payload[@"artist"] ?: @"";
    NSString *album = payload[@"album"] ?: @"";
    NSString *art = payload[@"art"] ?: @"";
    BOOL playing = [payload[@"playing"] boolValue];
    double pos = [payload[@"position"] doubleValue];
    double dur = [payload[@"duration"] doubleValue];

    NSMutableDictionary *info = [NSMutableDictionary dictionaryWithDictionary:@{
        MPMediaItemPropertyTitle: title,
        MPMediaItemPropertyArtist: artist,
        MPMediaItemPropertyAlbumTitle: album,
        MPMediaItemPropertyPlaybackDuration: @(dur),
        MPNowPlayingInfoPropertyElapsedPlaybackTime: @(pos),
        MPNowPlayingInfoPropertyPlaybackRate: @(playing ? 1.0 : 0.0),
        MPNowPlayingInfoPropertyMediaType: @(MPNowPlayingInfoMediaTypeAudio),
    }];
    if (self.nowPlayingArtwork && art.length > 0 && [self.nowPlayingArtURL isEqualToString:art]) {
        info[MPMediaItemPropertyArtwork] = self.nowPlayingArtwork;
    } else if (art.length > 0 && ![self.nowPlayingArtURL isEqualToString:art]) {
        [self loadNowPlayingArt:art];
    }
    center.nowPlayingInfo = info;
    center.playbackState = playing ? MPNowPlayingPlaybackStatePlaying : MPNowPlayingPlaybackStatePaused;
}

- (void)loadNowPlayingArt:(NSString *)urlStr {
    [self.artworkTask cancel];
    NSURL *url = [NSURL URLWithString:urlStr];
    if (!url) return;
    __weak EncoreCoordinator *weakSelf = self;
    self.artworkTask = [[NSURLSession sharedSession] dataTaskWithURL:url
                                                   completionHandler:^(NSData *data, NSURLResponse *resp, NSError *err) {
        (void)resp;
        if (err || !data) return;
        NSImage *img = [[NSImage alloc] initWithData:data];
        if (!img) return;
        MPMediaItemArtwork *art = [[MPMediaItemArtwork alloc] initWithBoundsSize:img.size
                                                                  requestHandler:^NSImage *(CGSize sz) {
            (void)sz;
            return img;
        }];
        dispatch_async(dispatch_get_main_queue(), ^{
            EncoreCoordinator *strong = weakSelf;
            if (!strong) return;
            strong.nowPlayingArtURL = urlStr;
            strong.nowPlayingArtwork = art;
            if ([strong.lastNowPlayingPayload[@"art"] isEqualToString:urlStr]) {
                [strong applyNowPlaying:strong.lastNowPlayingPayload];
            }
        });
    }];
    [self.artworkTask resume];
}

@end

// MARK: - CoreAudio Microphone Inspection

static BOOL audio_object_is_running_input(AudioObjectID obj) {
    AudioObjectPropertyAddress addr = {
        kAudioProcessPropertyIsRunningInput,
        kAudioObjectPropertyScopeGlobal,
        kAudioObjectPropertyElementMain
    };
    UInt32 running = 0;
    UInt32 size = sizeof(UInt32);
    return AudioObjectGetPropertyData(obj, &addr, 0, NULL, &size, &running) == noErr && running != 0;
}

static NSString *audio_object_bundle_id(AudioObjectID obj) {
    AudioObjectPropertyAddress addr = {
        kAudioProcessPropertyBundleID,
        kAudioObjectPropertyScopeGlobal,
        kAudioObjectPropertyElementMain
    };
    CFStringRef val = NULL;
    UInt32 size = sizeof(CFStringRef);
    if (AudioObjectGetPropertyData(obj, &addr, 0, NULL, &size, &val) != noErr || !val) {
        return nil;
    }
    NSString *s = (__bridge_transfer NSString *)val;
    return s.length > 0 ? s : nil;
}

// MARK: - Native Popup Menu Builder

static NSMenu *build_popup_menu(NSArray *items, EncoreCoordinator *coord) {
    NSMenu *menu = [[NSMenu alloc] initWithTitle:@""];
    menu.autoenablesItems = NO;
    for (id raw in items) {
        if (![raw isKindOfClass:[NSDictionary class]]) continue;
        NSDictionary *d = (NSDictionary *)raw;
        NSString *kind = d[@"kind"] ?: @"item";
        if ([kind isEqualToString:@"sep"]) {
            [menu addItem:[NSMenuItem separatorItem]];
            continue;
        }
        NSString *label = d[@"label"] ?: @"";
        if ([kind isEqualToString:@"header"]) {
            NSMenuItem *hdr = [[NSMenuItem alloc] initWithTitle:label action:nil keyEquivalent:@""];
            hdr.enabled = NO;
            [menu addItem:hdr];
            continue;
        }
        if ([kind isEqualToString:@"submenu"]) {
            NSMenuItem *sub = [[NSMenuItem alloc] initWithTitle:label action:nil keyEquivalent:@""];
            NSArray *children = [d[@"items"] isKindOfClass:[NSArray class]] ? d[@"items"] : @[];
            sub.submenu = build_popup_menu(children, coord);
            [menu addItem:sub];
            continue;
        }
        BOOL enabled = d[@"enabled"] ? [d[@"enabled"] boolValue] : YES;
        BOOL checked = [d[@"checked"] boolValue];
        NSString *ident = d[@"id"] ?: @"";
        NSMenuItem *it = [[NSMenuItem alloc] initWithTitle:label
                                                    action:(enabled ? @selector(popupMenuPicked:) : nil)
                                             keyEquivalent:@""];
        it.target = coord;
        it.enabled = enabled;
        it.state = checked ? NSControlStateValueOn : NSControlStateValueOff;
        it.representedObject = ident;
        [menu addItem:it];
    }
    return menu;
}

// MARK: - Exported C ABI for Blood

int32_t encore_mac_init(void) {
    if (g_wake_fds[0] >= 0) return g_wake_fds[0];
    if (pipe(g_wake_fds) != 0) return -1;
    fcntl(g_wake_fds[0], F_SETFL, fcntl(g_wake_fds[0], F_GETFL, 0) | O_NONBLOCK);
    fcntl(g_wake_fds[1], F_SETFL, fcntl(g_wake_fds[1], F_GETFL, 0) | O_NONBLOCK);
    fcntl(g_wake_fds[0], F_SETFD, FD_CLOEXEC);
    fcntl(g_wake_fds[1], F_SETFD, FD_CLOEXEC);

    @autoreleasepool {
        [NSApplication sharedApplication];
        g_coord = [[EncoreCoordinator alloc] init];
        [g_coord setupStatusItem];
        [g_coord setupWebWindow];
        [g_coord setupRemoteCommands];
        [g_coord setupSystemObservers];
        [g_coord tryLoadSparkle];
    }
    return g_wake_fds[0];
}

void encore_mac_shutdown(void) {
    @autoreleasepool {
        // Notify Sparkle and any AppKit observers that the app is terminating cleanly,
        // since Blood's ui.app runner pumps events manually instead of calling [NSApp run].
        if (NSApp) {
            [[NSNotificationCenter defaultCenter]
                postNotificationName:NSApplicationWillTerminateNotification
                              object:NSApp];
        }
        if (g_coord) {
            [g_coord removePanelMonitors];
            [g_coord hideSignIn];
            if (g_coord.statusItem) {
                [[NSStatusBar systemStatusBar] removeStatusItem:g_coord.statusItem];
                g_coord.statusItem = nil;
            }
            for (id obs in g_coord.sysObservers) {
                [[NSDistributedNotificationCenter defaultCenter] removeObserver:obs];
                [[[NSWorkspace sharedWorkspace] notificationCenter] removeObserver:obs];
            }
            [g_coord.sysObservers removeAllObjects];
            g_coord = nil;
        }
    }
    if (g_wake_fds[0] >= 0) { close(g_wake_fds[0]); g_wake_fds[0] = -1; }
    if (g_wake_fds[1] >= 0) { close(g_wake_fds[1]); g_wake_fds[1] = -1; }
}

uint64_t encore_mac_poll_event(uint8_t *out, uint64_t cap) {
    if (g_wake_fds[0] >= 0) {
        uint8_t drain[64];
        while (read(g_wake_fds[0], drain, sizeof(drain)) > 0) {}
    }
    NSData *ev = nil;
    pthread_mutex_lock(&g_ev_mu);
    if (g_events && g_events.count > 0) {
        ev = g_events[0];
        [g_events removeObjectAtIndex:0];
    }
    pthread_mutex_unlock(&g_ev_mu);
    if (!ev) return 0;
    return copy_bytes_out(ev, out, cap);
}

void encore_mac_configure_panel(uint64_t host_handle, uint64_t w_pt, uint64_t h_pt) {
    @autoreleasepool {
        NSWindow *win = (__bridge NSWindow *)blood_mac_nswindow(host_handle);
        [g_coord showAndPositionPanel:win width:(CGFloat)w_pt height:(CGFloat)h_pt];
    }
}

void encore_mac_resize_panel(uint64_t host_handle, uint64_t w_pt, uint64_t h_pt) {
    @autoreleasepool {
        NSWindow *win = (__bridge NSWindow *)blood_mac_nswindow(host_handle);
        [g_coord resizeTrackedPanel:win width:(CGFloat)w_pt height:(CGFloat)h_pt];
    }
}

void encore_mac_hide_panel(uint64_t host_handle) {
    @autoreleasepool {
        [g_coord removePanelMonitors];
        [g_coord hideSignIn];
        NSWindow *win = (__bridge NSWindow *)blood_mac_nswindow(host_handle);
        if (win) [win orderOut:nil];
    }
}

void encore_mac_activate_settings(uint64_t host_handle) {
    @autoreleasepool {
        NSWindow *win = (__bridge NSWindow *)blood_mac_nswindow(host_handle);
        [NSApp activateIgnoringOtherApps:YES];
        if (win) [win makeKeyAndOrderFront:nil];
    }
}

void encore_mac_set_status(uint64_t playing,
                           const uint8_t *title, uint64_t title_len,
                           const uint8_t *artist, uint64_t artist_len) {
    @autoreleasepool {
        if (!g_coord) return;
        NSString *t = str_from_slice(title, title_len);
        NSString *a = str_from_slice(artist, artist_len);
        g_coord.statusPlaying = playing != 0;
        g_coord.statusTitle = t;
        g_coord.statusArtist = a;
        NSStatusBarButton *btn = g_coord.statusItem.button;
        if (btn) {
            btn.image = [g_coord statusIconForPlaying:(playing != 0)];
            if (t.length > 0) {
                btn.toolTip = a.length > 0 ? [NSString stringWithFormat:@"%@ · %@", t, a] : t;
            } else {
                btn.toolTip = @"Encore";
            }
        }
    }
}

void encore_mac_load_profile(const uint8_t *uuid, uint64_t uuid_len) {
    @autoreleasepool {
        if (!g_coord) return;
        [g_coord loadProfileUUID:str_from_slice(uuid, uuid_len)];
    }
}

void encore_mac_go_home(void) {
    @autoreleasepool {
        if (g_coord.webView) {
            [g_coord.webView loadRequest:[NSURLRequest requestWithURL:[NSURL URLWithString:kEncoreHomeURL]]];
        }
    }
}

void encore_mac_run_js(const uint8_t *call, uint64_t call_len) {
    @autoreleasepool {
        if (!g_coord.webView) return;
        NSString *c = str_from_slice(call, call_len);
        NSString *js = [NSString stringWithFormat:@"window.__ytmbar && window.__ytmbar.%@; null", c];
        [g_coord.webView evaluateJavaScript:js completionHandler:nil];
    }
}

void encore_mac_call_bridge(const uint8_t *call, uint64_t call_len,
                            const uint8_t *args_json, uint64_t args_len) {
    @autoreleasepool {
        if (!g_coord.webView) return;
        NSString *c = str_from_slice(call, call_len);
        NSDictionary *args = @{};
        if (args_json && args_len > 0) {
            NSData *d = [NSData dataWithBytes:args_json length:(NSUInteger)args_len];
            id obj = [NSJSONSerialization JSONObjectWithData:d options:0 error:nil];
            if ([obj isKindOfClass:[NSDictionary class]]) args = obj;
        }
        NSString *js = [NSString stringWithFormat:@"window.__ytmbar && window.__ytmbar.%@", c];
        [g_coord.webView callAsyncJavaScript:js arguments:args inFrame:nil
                              inContentWorld:WKContentWorld.pageWorld completionHandler:nil];
    }
}

void encore_mac_ask_js(uint64_t req_id,
                       const uint8_t *script, uint64_t script_len,
                       const uint8_t *args_json, uint64_t args_len,
                       uint64_t retry) {
    @autoreleasepool {
        if (!g_coord) return;
        NSString *s = str_from_slice(script, script_len);
        NSDictionary *args = @{};
        if (args_json && args_len > 0) {
            NSData *d = [NSData dataWithBytes:args_json length:(NSUInteger)args_len];
            id obj = [NSJSONSerialization JSONObjectWithData:d options:0 error:nil];
            if ([obj isKindOfClass:[NSDictionary class]]) args = obj;
        }
        [g_coord askJSReqID:req_id script:s args:args retry:(retry != 0) attempts:40];
    }
}

void encore_mac_show_web_player(void) {
    @autoreleasepool {
        if (!g_coord.webWindow) return;
        [NSApp activateIgnoringOtherApps:YES];
        [g_coord.webWindow makeKeyAndOrderFront:nil];
    }
}

void encore_mac_remove_profile_store(const uint8_t *uuid, uint64_t uuid_len) {
    @autoreleasepool {
        NSUUID *u = [[NSUUID alloc] initWithUUIDString:str_from_slice(uuid, uuid_len)];
        if (!u) return;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1 * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{
            if (@available(macOS 14.0, *)) {
                [WKWebsiteDataStore removeDataStoreForIdentifier:u completionHandler:^(NSError *err) {
                    (void)err;
                }];
            }
        });
    }
}

void encore_mac_signin_show(uint64_t host_handle, float x, float y, float w, float h) {
    @autoreleasepool {
        NSWindow *win = (__bridge NSWindow *)blood_mac_nswindow(host_handle);
        [g_coord showSignInInWindow:win x:(CGFloat)x y:(CGFloat)y w:(CGFloat)w h:(CGFloat)h];
    }
}

void encore_mac_signin_hide(void) {
    @autoreleasepool {
        [g_coord hideSignIn];
    }
}

uint64_t encore_mac_mic_apps(uint8_t *out, uint64_t cap) {
    @autoreleasepool {
        AudioObjectPropertyAddress addr = {
            kAudioHardwarePropertyProcessObjectList,
            kAudioObjectPropertyScopeGlobal,
            kAudioObjectPropertyElementMain
        };
        UInt32 size = 0;
        if (AudioObjectGetPropertyDataSize(kAudioObjectSystemObject, &addr, 0, NULL, &size) != noErr || size == 0) {
            return 0;
        }
        NSUInteger count = size / sizeof(AudioObjectID);
        AudioObjectID *objs = calloc(count, sizeof(AudioObjectID));
        if (!objs) return 0;
        NSMutableSet<NSString *> *set = [NSMutableSet set];
        if (AudioObjectGetPropertyData(kAudioObjectSystemObject, &addr, 0, NULL, &size, objs) == noErr) {
            for (NSUInteger i = 0; i < count; i++) {
                if (audio_object_is_running_input(objs[i])) {
                    NSString *bid = audio_object_bundle_id(objs[i]);
                    if (bid) [set addObject:bid];
                }
            }
        }
        free(objs);
        if (set.count == 0) return 0;
        NSString *joined = [[set allObjects] componentsJoinedByString:@"\n"];
        return copy_str_out(joined, out, cap);
    }
}

uint64_t encore_mac_app_info(const uint8_t *bundle_id, uint64_t len, uint8_t *out, uint64_t cap) {
    @autoreleasepool {
        NSString *bid = str_from_slice(bundle_id, len);
        NSString *name = @"";
        NSString *path = @"";
        NSArray<NSRunningApplication *> *running = [NSRunningApplication runningApplicationsWithBundleIdentifier:bid];
        if (running.firstObject.localizedName.length > 0) {
            name = running.firstObject.localizedName;
        }
        NSURL *url = [[NSWorkspace sharedWorkspace] URLForApplicationWithBundleIdentifier:bid];
        if (url) {
            path = url.path ?: @"";
            if (name.length == 0) {
                NSBundle *b = [NSBundle bundleWithURL:url];
                name = [b objectForInfoDictionaryKey:@"CFBundleDisplayName"]
                    ?: [b objectForInfoDictionaryKey:@"CFBundleName"]
                    ?: url.lastPathComponent.stringByDeletingPathExtension ?: @"";
            }
        }
        NSDictionary *d = @{ @"name": name, @"path": path };
        NSData *data = [NSJSONSerialization dataWithJSONObject:d options:0 error:nil];
        return copy_bytes_out(data, out, cap);
    }
}

uint64_t encore_mac_pick_app(uint8_t *out, uint64_t cap) {
    @autoreleasepool {
        NSOpenPanel *panel = [NSOpenPanel openPanel];
        panel.allowedContentTypes = @[ UTTypeApplication ];
        panel.directoryURL = [NSURL fileURLWithPath:@"/Applications"];
        panel.prompt = @"Add";
        panel.allowsMultipleSelection = NO;
        panel.canChooseDirectories = NO;
        if ([panel runModal] != NSModalResponseOK || !panel.URL) return 0;
        NSURL *url = panel.URL;
        NSBundle *b = [NSBundle bundleWithURL:url];
        NSString *bid = b.bundleIdentifier;
        if (!bid || bid.length == 0) return 0;
        NSString *name = [b objectForInfoDictionaryKey:@"CFBundleDisplayName"]
            ?: [b objectForInfoDictionaryKey:@"CFBundleName"]
            ?: url.lastPathComponent.stringByDeletingPathExtension ?: bid;
        NSDictionary *d = @{ @"bundleID": bid, @"name": name, @"path": (url.path ?: @"") };
        NSData *data = [NSJSONSerialization dataWithJSONObject:d options:0 error:nil];
        return copy_bytes_out(data, out, cap);
    }
}

void encore_mac_update_now_playing(const uint8_t *json, uint64_t len) {
    @autoreleasepool {
        if (!g_coord || !json || len == 0) return;
        NSData *d = [NSData dataWithBytes:json length:(NSUInteger)len];
        id obj = [NSJSONSerialization JSONObjectWithData:d options:0 error:nil];
        if ([obj isKindOfClass:[NSDictionary class]]) {
            [g_coord applyNowPlaying:(NSDictionary *)obj];
        }
    }
}

static NSString *upgrade_art_url(NSString *urlStr, uint32_t targetPx) {
    if (!urlStr || urlStr.length == 0) return urlStr;
    NSURL *u = [NSURL URLWithString:urlStr];
    NSString *host = u.host.lowercaseString ?: @"";
    if ([host containsString:@"googleusercontent.com"] || [host containsString:@"ggpht.com"]) {
        uint32_t want = targetPx >= 256 ? 600u : 256u;
        NSRegularExpression *re = [NSRegularExpression regularExpressionWithPattern:@"=w\\d+-h\\d+" options:0 error:nil];
        if (re) {
            NSString *rep = [NSString stringWithFormat:@"=w%u-h%u", want, want];
            NSString *out = [re stringByReplacingMatchesInString:urlStr options:0 range:NSMakeRange(0, urlStr.length) withTemplate:rep];
            if (![out isEqualToString:urlStr]) return out;
        }
        NSRegularExpression *reS = [NSRegularExpression regularExpressionWithPattern:@"=s\\d+" options:0 error:nil];
        if (reS) {
            NSString *rep = [NSString stringWithFormat:@"=s%u", want];
            NSString *out = [reS stringByReplacingMatchesInString:urlStr options:0 range:NSMakeRange(0, urlStr.length) withTemplate:rep];
            if (![out isEqualToString:urlStr]) return out;
        }
    } else if ([host containsString:@"ytimg.com"]) {
        if ([urlStr containsString:@"/default.jpg"]) {
            return [urlStr stringByReplacingOccurrencesOfString:@"/default.jpg" withString:@"/hqdefault.jpg"];
        }
        if ([urlStr containsString:@"/mqdefault.jpg"]) {
            return [urlStr stringByReplacingOccurrencesOfString:@"/mqdefault.jpg" withString:@"/hqdefault.jpg"];
        }
    }
    return urlStr;
}

static void decode_and_publish_image(uint64_t req_id, NSData *data, uint32_t sz) {
    @autoreleasepool {
        CGImageSourceRef src = CGImageSourceCreateWithData((__bridge CFDataRef)data, NULL);
        if (!src) return;
        CGImageRef cg = CGImageSourceCreateImageAtIndex(src, 0, NULL);
        CFRelease(src);
        if (!cg) return;

        size_t iw = CGImageGetWidth(cg);
        size_t ih = CGImageGetHeight(cg);
        if (iw == 0 || ih == 0) { CGImageRelease(cg); return; }

        // Center-crop to square so wide video thumbnails fill cleanly.
        size_t side = iw < ih ? iw : ih;
        CGRect cropRect = CGRectMake((CGFloat)(iw - side) * 0.5, (CGFloat)(ih - side) * 0.5,
                                     (CGFloat)side, (CGFloat)side);
        CGImageRef cropped = CGImageCreateWithImageInRect(cg, cropRect);
        CGImageRelease(cg);
        if (!cropped) return;

        size_t outBytes = (size_t)sz * (size_t)sz * 4u;
        NSMutableData *rgba = [NSMutableData dataWithLength:outBytes];
        CGColorSpaceRef cs = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
        CGContextRef ctx = CGBitmapContextCreate(
            rgba.mutableBytes, sz, sz, 8, (size_t)sz * 4u, cs,
            (CGBitmapInfo)(kCGBitmapByteOrder32Big | kCGImageAlphaPremultipliedLast)
        );
        CGColorSpaceRelease(cs);
        if (ctx) {
            CGContextSetInterpolationQuality(ctx, kCGInterpolationHigh);
            CGContextDrawImage(ctx, CGRectMake(0, 0, (CGFloat)sz, (CGFloat)sz), cropped);
            CGContextRelease(ctx);
            pthread_mutex_lock(&g_img_mu);
            if (!g_images) g_images = [NSMutableDictionary dictionary];
            g_images[@(req_id)] = rgba;
            pthread_mutex_unlock(&g_img_mu);
            push_json_dict(@{ @"kind": @"image_ready", @"id": @(req_id),
                              @"w": @(sz), @"h": @(sz), @"len": @(outBytes) });
        }
        CGImageRelease(cropped);
    }
}

void encore_mac_fetch_image(uint64_t req_id, const uint8_t *url_bytes, uint64_t url_len, uint32_t target_px) {
    @autoreleasepool {
        NSString *origStr = str_from_slice(url_bytes, url_len);
        uint32_t sz = target_px < 32 ? 32 : (target_px > 600 ? 600 : target_px);
        NSString *bestStr = upgrade_art_url(origStr, sz);
        NSURL *url = [NSURL URLWithString:bestStr] ?: [NSURL URLWithString:origStr];
        if (!url) return;
        BOOL upgraded = ![bestStr isEqualToString:origStr];
        NSURLSessionDataTask *task = [[NSURLSession sharedSession] dataTaskWithURL:url
                                                                 completionHandler:^(NSData *data, NSURLResponse *resp, NSError *err) {
            NSInteger code = [resp isKindOfClass:[NSHTTPURLResponse class]] ? ((NSHTTPURLResponse *)resp).statusCode : 200;
            if (!err && code >= 200 && code < 300 && data && data.length > 0) {
                decode_and_publish_image(req_id, data, sz);
                return;
            }
            if (upgraded) {
                NSURL *fallback = [NSURL URLWithString:origStr];
                if (!fallback) return;
                [[[NSURLSession sharedSession] dataTaskWithURL:fallback
                                             completionHandler:^(NSData *fbData, NSURLResponse *fbResp, NSError *fbErr) {
                    (void)fbResp;
                    if (!fbErr && fbData && fbData.length > 0) {
                        decode_and_publish_image(req_id, fbData, sz);
                    }
                }] resume];
            }
        }];
        [task resume];
    }
}

uint64_t encore_mac_take_image(uint64_t req_id, uint8_t *out, uint64_t cap) {
    NSData *d = nil;
    pthread_mutex_lock(&g_img_mu);
    if (g_images) {
        d = g_images[@(req_id)];
        [g_images removeObjectForKey:@(req_id)];
    }
    pthread_mutex_unlock(&g_img_mu);
    return copy_bytes_out(d, out, cap);
}

void encore_mac_popup_menu(uint64_t host_handle, float x, float y, const uint8_t *items_json, uint64_t len) {
    @autoreleasepool {
        if (!g_coord || !items_json || len == 0) return;
        NSWindow *win = (__bridge NSWindow *)blood_mac_nswindow(host_handle);
        if (!win || !win.contentView) return;
        NSData *d = [NSData dataWithBytes:items_json length:(NSUInteger)len];
        id obj = [NSJSONSerialization JSONObjectWithData:d options:0 error:nil];
        if (![obj isKindOfClass:[NSArray class]]) return;
        NSMenu *menu = build_popup_menu((NSArray *)obj, g_coord);
        NSView *view = win.contentView;
        CGFloat ch = view.bounds.size.height;
        NSPoint pt = NSMakePoint((CGFloat)x, ch - (CGFloat)y);
        [menu popUpMenuPositioningItem:nil atLocation:pt inView:view];
    }
}

void encore_mac_open_url(const uint8_t *url_bytes, uint64_t len) {
    @autoreleasepool {
        NSURL *u = [NSURL URLWithString:str_from_slice(url_bytes, len)];
        if (u) [[NSWorkspace sharedWorkspace] openURL:u];
    }
}

uint64_t encore_mac_bundle_info(uint8_t *out, uint64_t cap) {
    @autoreleasepool {
        NSBundle *b = [NSBundle mainBundle];
        NSString *ver = [b objectForInfoDictionaryKey:@"CFBundleShortVersionString"] ?: @"0.4.0";
        NSString *bld = [b objectForInfoDictionaryKey:@"CFBundleVersion"] ?: @"5";
        NSString *osv = [[NSProcessInfo processInfo] operatingSystemVersionString] ?: @"macOS";
        NSString *iconPath = b.bundlePath ?: @"";
        NSDictionary *d = @{
            @"version": ver,
            @"build": bld,
            @"os": osv,
            @"bundlePath": iconPath,
            @"hasSparkle": @(g_coord && g_coord.sparkleController != nil),
        };
        NSData *data = [NSJSONSerialization dataWithJSONObject:d options:0 error:nil];
        return copy_bytes_out(data, out, cap);
    }
}

void encore_mac_check_updates(void) {
    @autoreleasepool {
        if (g_coord && g_coord.sparkleController) {
            SEL updaterSel = NSSelectorFromString(@"updater");
            if ([g_coord.sparkleController respondsToSelector:updaterSel]) {
                typedef id (*GetFn)(id, SEL);
                id updater = ((GetFn)[g_coord.sparkleController methodForSelector:updaterSel])(g_coord.sparkleController, updaterSel);
                SEL checkSel = NSSelectorFromString(@"checkForUpdates");
                if (updater && [updater respondsToSelector:checkSel]) {
                    typedef void (*CheckFn)(id, SEL);
                    ((CheckFn)[updater methodForSelector:checkSel])(updater, checkSel);
                    push_json_dict(@{ @"kind": @"update_checked", @"ok": @YES, @"via": @"sparkle", @"latest": @"", @"url": @"" });
                    return;
                }
            }
        }
        // Fallback when running outside a Sparkle-bundled release: check GitHub latest release.
        NSURL *url = [NSURL URLWithString:@"https://api.github.com/repos/decocereus/encore/releases/latest"];
        NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:url];
        [req setValue:@"Encore" forHTTPHeaderField:@"User-Agent"];
        [[[NSURLSession sharedSession] dataTaskWithRequest:req
                                         completionHandler:^(NSData *data, NSURLResponse *resp, NSError *err) {
            (void)resp;
            if (err || !data) {
                push_json_dict(@{ @"kind": @"update_checked", @"ok": @NO, @"via": @"github", @"latest": @"", @"url": @"" });
                return;
            }
            id obj = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
            NSDictionary *dict = [obj isKindOfClass:[NSDictionary class]] ? (NSDictionary *)obj : nil;
            NSString *tag = dict[@"tag_name"] ?: @"";
            NSString *html = dict[@"html_url"] ?: @"";
            push_json_dict(@{ @"kind": @"update_checked", @"ok": @YES, @"via": @"github", @"latest": tag, @"url": html });
        }] resume];
    }
}

uint64_t encore_mac_gen_uuid(uint8_t *out, uint64_t cap) {
    @autoreleasepool {
        return copy_str_out([NSUUID UUID].UUIDString, out, cap);
    }
}
