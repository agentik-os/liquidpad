import WebKit

/// Native, extension-free ad / tracker / annoyance blocking.
///
/// macOS WKWebView can't run Chrome/Safari extensions, but it ships the same
/// content-blocking engine Safari uses: `WKContentRuleList`. We compile a curated
/// rule list once at launch and attach it to every web view, then layer a dynamic
/// cosmetic engine (injected JS with a MutationObserver) on top so ad slots and
/// cookie-consent walls that appear *after* load are removed too.
///
/// Three layers, strongest first:
///   1. Network blocking — drop requests to known ad/tracker hosts (content rules).
///   2. Static cosmetic — hide common ad containers at the network layer (fast).
///   3. Dynamic cosmetic — a small JS engine that keeps hiding ad slots + cookie
///      walls as the page mutates, and frees the scroll a consent wall locked.
/// Plus a YouTube in-video ad-skipper (network rules can't touch same-origin ads).
///
/// Curated, not a full EasyList: a few hundred high-value rules keep compile fast
/// and false-positives near zero while covering the overwhelming majority of ads.
enum Adblock {
    static let prefKey = "liquidpad.adblock"
    // Bump the identifier whenever the rules change so WebKit recompiles the cache.
    private static let identifier = "liquidpad.adblock.rules.v2"

    /// Default ON — a headline feature, and the rules are conservative.
    static var enabled: Bool { UserDefaults.standard.object(forKey: prefKey) as? Bool ?? true }
    static func setEnabled(_ on: Bool) { UserDefaults.standard.set(on, forKey: prefKey) }

    /// The compiled list, ready to attach. Populated by `compile()`.
    private(set) static var compiled: WKContentRuleList?

    // MARK: - Layer 1: blocked hosts (third-party network loads)

    /// Hosts whose requests are blocked outright. Matched as a substring of the URL,
    /// third-party only, so a site loading its own first-party assets is never hit.
    /// Grouped by purpose for maintainability. Curated from EasyList / EasyPrivacy's
    /// highest-volume entries; deliberately excludes CDNs that also serve content
    /// (e.g. googlevideo.com, fbcdn.net) so real media never breaks.
    private static let blockedHosts: [String] = [
        // ── Google ad/measurement stack ──
        "doubleclick.net", "googlesyndication.com", "googleadservices.com",
        "google-analytics.com", "googletagmanager.com", "googletagservices.com",
        "adservice.google.com", "pagead2.googlesyndication.com", "pagead.l.google.com",
        "partner.googleadservices.com", "afs.googleusercontent.com", "gstatic.com/ads",
        "cm.g.doubleclick.net", "stats.g.doubleclick.net", "ad.doubleclick.net",

        // ── Programmatic / RTB exchanges & SSPs ──
        "adnxs.com", "rubiconproject.com", "pubmatic.com", "openx.net", "openx.com",
        "criteo.com", "criteo.net", "casalemedia.com", "33across.com", "bidswitch.net",
        "smartadserver.com", "yieldmo.com", "indexww.com", "sharethrough.com",
        "adform.net", "everesttech.net", "contextweb.com", "gumgut.com", "gumgum.com",
        "districtm.io", "media.net", "spotxchange.com", "spotx.tv", "teads.tv",
        "adsrvr.org", "lijit.com", "sovrn.com", "districtm.ca", "3lift.com",
        "triplelift.com", "rfihub.com", "turn.com", "mathtag.com", "bluekai.com",
        "tapad.com", "adroll.com", "rlcdn.com", "agkn.com", "crwdcntrl.net",
        "exelator.com", "eyeota.net", "krxd.net", "nexac.com", "pippio.com",
        "advertising.com", "adtechus.com", "adtech.de", "yieldlab.net", "improvedigital.com",
        "smaato.net", "mopub.com", "inmobi.com", "applovin.com", "adcolony.com",
        "vungle.com", "unityads.unity3d.com", "chartboost.com", "supersonicads.com",
        "ironsrc.com", "ironsource.mobi", "startappservice.com", "startapp.com",

        // ── Amazon / Microsoft / Yahoo / Twitter / TikTok ads ──
        "amazon-adsystem.com", "assoc-amazon.com", "bing.com/bat", "ads.yahoo.com",
        "advertising.yahoo.com", "analytics.yahoo.com", "ads-twitter.com",
        "ads.linkedin.com", "analytics.tiktok.com", "ads.tiktok.com", "business-api.tiktok.com",

        // ── Native ad / content-recommendation widgets ──
        "taboola.com", "outbrain.com", "mgid.com", "revcontent.com", "zergnet.com",
        "content.ad", "adblade.com", "plista.com", "dianomi.com", "engageya.com",
        "nativeads.com", "zemanta.com", "sharethis.com", "po.st",

        // ── Analytics / session-replay / product trackers ──
        "scorecardresearch.com", "quantserve.com", "quantcount.com", "moatads.com",
        "adsafeprotected.com", "doubleverify.com", "2mdn.net", "serving-sys.com",
        "amplitude.com", "mixpanel.com", "segment.io", "segment.com", "heap.io",
        "heapanalytics.com", "hotjar.com", "fullstory.com", "mouseflow.com",
        "clarity.ms", "logrocket.com", "logrocket.io", "smartlook.com", "inspectlet.com",
        "luckyorange.com", "crazyegg.com", "vwo.com", "optimizely.com", "mountain.com",
        "newrelic.com", "nr-data.net", "branch.io", "app-measurement.com",
        "kissmetrics.com", "kissmetrics.io", "chartbeat.com", "chartbeat.net",
        "parsely.com", "parse.ly", "keen.io", "statcounter.com", "histats.com",
        "yandex.ru/metrika", "mc.yandex.ru", "matomo.cloud", "piwik.pro",

        // ── Social / cross-site trackers (beacons, not content) ──
        "facebook.com/tr", "connect.facebook.net", "pixel.facebook.com",
        "analytics.twitter.com", "static.ads-twitter.com", "px.ads.linkedin.com",
        "snap.licdn.com", "bat.bing.com", "pinterest.com/ct", "ct.pinterest.com",

        // ── Push-notification spam / popunders / malvertising ──
        "onesignal.com", "pushwoosh.com", "pushengage.com", "pushcrew.com",
        "izooto.com", "webpushs.com", "popads.net", "popcash.net", "propellerads.com",
        "propeller-tracking.com", "adcash.com", "exoclick.com", "exosrv.com",
        "juicyads.com", "trafficjunky.net", "poptm.com", "hilltopads.net",
        "adsterra.com", "adsterranetwork.com", "clickadu.com", "mgid.io",

        // ── Misc tag managers / data brokers / fingerprinting ──
        "demdex.net", "omtrdc.net", "2o7.net", "everestjs.net", "tealiumiq.com",
        "ensighten.com", "krux.net", "rtbhouse.com", "sojern.com", "liadm.com",
        "rmtag.com", "go-mpulse.net", "boldchat.com", "drift.com", "intercom.io",
        "fingerprintjs.com", "fpjs.io", "deviceinfo.io", "iovation.com",
    ]

    // MARK: - Layer 1b: ad-specific URL path patterns (host-agnostic)

    /// Very ad-specific path fragments — block the request whatever the host, but
    /// only third-party so first-party app routes are untouched. Kept tight to
    /// avoid clipping legitimate URLs that merely contain "ad".
    private static let urlPathPatterns: [String] = [
        "/pagead/", "/adsystem/", "/adservice/", "/adserver/", "/ad-server/",
        "/advertisement/", "/advertising/", "/banner-ads/", "/popunder/",
        "/prebid", "/openrtb", "/usersync", "/cookiesync", "/pixel.gif",
        "/getad?", "/showad?", "/adframe", "/admeld",
    ]

    // MARK: - Layer 2: static cosmetic selectors (hidden at the network layer)

    /// Generic ad containers hidden on every page. Conservative attribute/class
    /// matches so real content is never clipped. The dynamic engine (layer 3)
    /// handles slots injected later.
    private static let cosmeticSelectors: [String] = [
        "[id^='google_ads_']", "[id^='div-gpt-ad']", "[id^='ad-']", "[id*='-ad-']",
        "[id$='-ad']", "[id^='banner-ad']", "[class^='ad-slot']", "[class*='ad-slot']",
        "[class*='advert']", "[class*='-ads-']", "[class$='-ad']", "[class^='ads-']",
        ".adsbygoogle", "ins.adsbygoogle", "[aria-label='Advertisement']",
        "[data-ad-slot]", "[data-ad-client]", "[data-ad-unit]", ".ad-banner",
        "#ad-banner", ".ad-container", ".ad-wrapper", ".sponsored-content",
        "[class*='taboola']", "[id*='taboola']", "[class*='outbrain']", "[id*='outbrain']",
        "[class*='OUTBRAIN']", ".trc_related_container", "[id*='mgid']", "[class*='mgid']",
        "[id*='revcontent']", "[class*='revcontent']", ".promoted-content",
    ]

    // MARK: - Rule compilation

    /// Escape an arbitrary substring into a url-filter regex that matches it
    /// literally (every regex metacharacter is backslash-escaped). The result is a
    /// plain Swift string with single backslashes; JSONSerialization (below) then
    /// encodes those backslashes correctly. The previous hand-rolled JSON emitted
    /// invalid escapes (`\.`), so EVERY block rule silently failed to compile.
    private static func regexLiteral(_ s: String) -> String {
        let meta = Set(".?+*()[]{}|^$\\/")
        var out = ".*"
        for c in s { if meta.contains(c) { out.append("\\") }; out.append(c) }
        return out
    }

    private static func ruleJSON() -> String {
        var rules: [[String: Any]] = []
        for h in blockedHosts {
            rules.append([
                "trigger": ["url-filter": regexLiteral(h), "load-type": ["third-party"]],
                "action": ["type": "block"],
            ])
        }
        for p in urlPathPatterns {
            rules.append([
                "trigger": ["url-filter": regexLiteral(p), "load-type": ["third-party"]],
                "action": ["type": "block"],
            ])
        }
        // Static cosmetic hide (applies on every page).
        rules.append([
            "trigger": ["url-filter": ".*"],
            "action": ["type": "css-display-none", "selector": cosmeticSelectors.joined(separator: ", ")],
        ])
        guard let data = try? JSONSerialization.data(withJSONObject: rules),
              let json = String(data: data, encoding: .utf8) else { return "[]" }
        return json
    }

    /// Compile the rule list and cache it. Call once at launch; cheap to re-call.
    static func compile(then: (() -> Void)? = nil) {
        let store = WKContentRuleListStore.default()
        let json = ruleJSON()
        store?.compileContentRuleList(forIdentifier: identifier, encodedContentRuleList: json) { list, err in
            if let list {
                compiled = list
            } else {
                // A silent compile failure means NO blocking at all — surface it.
                NSLog("[Adblock] rule compile failed: \(err?.localizedDescription ?? "unknown")")
            }
            then?()
        }
    }

    /// Attach the compiled list to a content controller (no-op if disabled/unready).
    static func attach(to ucc: WKUserContentController) {
        guard enabled, let compiled else { return }
        ucc.add(compiled)
    }

    // MARK: - Layer 3: dynamic cosmetic + cookie-wall engine (injected JS)

    /// Runs on every page: hides ad containers the static rules missed, removes the
    /// most common cookie/consent walls (and frees the scroll they lock), and keeps
    /// doing so as the DOM mutates. Conservative — it only touches elements that
    /// clearly match ad/consent patterns, throttled, and disconnects after a page is
    /// quiet to stay cheap. Self-disables if the host opted out is not needed here.
    static let cosmeticJS = #"""
    (function(){
      if (window.__lpCosmetic) return; window.__lpCosmetic = 1;
      var AD_SEL = [
        "[id^='google_ads_']","[id^='div-gpt-ad']","[id^='ad-']","[id*='-ad-']","[id$='-ad']",
        "[class*='ad-slot']","[class*='advert']","[class*='-ads-']","[class^='ads-']",
        ".adsbygoogle","ins.adsbygoogle","[data-ad-slot]","[data-ad-client]","[aria-label='Advertisement']",
        ".ad-container",".ad-wrapper",".ad-banner",".sponsored-content",
        "[class*='taboola']","[id*='taboola']","[class*='outbrain']","[id*='outbrain']",
        ".trc_related_container","[id*='mgid']","[id*='revcontent']"
      ].join(",");
      // Cookie / consent management platforms (CMPs) — hide the wall + its backdrop.
      var CMP_SEL = [
        "#onetrust-consent-sdk","#onetrust-banner-sdk","#ot-sdk-container",
        "#CybotCookiebotDialog","#cookiebot","#cookie-law-info-bar","#cookieConsent",
        "#cookie-banner","#cookie-notice",".cookie-banner",".cookie-consent",".cookie-notice",
        "#usercentrics-root","#sp_message_container_","[id^='sp_message_container']",
        ".qc-cmp2-container","#qc-cmp2-container",".fc-consent-root",".cmpboxBG",".cmpbox",
        ".didomi-popup-backdrop","#didomi-host",".truste_overlay",".truste_box_overlay",
        ".cc-window",".cc-banner","#gdpr-consent-tool-wrapper","[aria-label*='cookie' i][role='dialog']"
      ].join(",");
      function hide(el){ try{ if(el && el.style && el.dataset.__lpHidden!=='1'){ el.style.setProperty('display','none','important'); el.dataset.__lpHidden='1'; } }catch(e){} }
      function sweep(){
        try{ var a=document.querySelectorAll(AD_SEL); for(var i=0;i<a.length;i++) hide(a[i]); }catch(e){}
        try{
          var c=document.querySelectorAll(CMP_SEL);
          if(c.length){ for(var j=0;j<c.length;j++) hide(c[j]);
            // CMPs lock scrolling — give it back.
            var h=document.documentElement, b=document.body;
            [h,b].forEach(function(n){ if(n){ n.style.setProperty('overflow','auto','important'); n.style.setProperty('position','static','important'); }});
            if(b){ b.classList.remove('no-scroll','noscroll','modal-open','overflow-hidden','cookie-open','ReactModal__Body--open'); }
          }
        }catch(e){}
      }
      sweep();
      var pending=false;
      var mo=new MutationObserver(function(){ if(pending)return; pending=true; setTimeout(function(){ pending=false; sweep(); },200); });
      try{ mo.observe(document.documentElement,{childList:true,subtree:true}); }catch(e){}
      // Stop observing once the page settles, but keep a slow safety sweep.
      setTimeout(function(){ try{mo.disconnect();}catch(e){} },20000);
      var n=0, iv=setInterval(function(){ sweep(); if(++n>20) clearInterval(iv); },1500);
    })();
    """#

    // MARK: - YouTube in-video ad-skipper

    /// YouTube serves its in-video ads from the same host as the real video, so a
    /// network content-blocker can't strip them. This script (uBlock-style) auto-
    /// skips ads in JS instead: clicks "Skip Ad", fast-forwards unskippable ads to
    /// their end, closes overlay ads, and hides promoted/feed ad slots. Injected
    /// into EVERY frame (forMainFrameOnly:false) so it also runs inside the embed
    /// iframe used by Picture-in-Picture. Self-gates to YouTube — never YT Music.
    static let youtubeAdSkipJS = """
    (function(){
      if(window.__lpYTad) return;
      // YouTube Music (music.youtube.com) is an audio player, not video. The video
      // ad-skipper's seek-to-end on an "ad-showing" state trips YT Music's player
      // and halts playback — so never run it there. Only youtube.com / youtu.be.
      if(location.hostname.indexOf('music.youtube.com')>=0) return;
      if(location.hostname.indexOf('youtube')<0 && location.hostname.indexOf('youtu.be')<0) return;
      window.__lpYTad=1; var styled=false;
      function tick(){
        try{
          var player=document.querySelector('.html5-video-player');
          var ad=player&&player.classList.contains('ad-showing');
          var skip=document.querySelector('.ytp-ad-skip-button, .ytp-ad-skip-button-modern, .ytp-skip-ad-button, .ytp-ad-skip-button-container button');
          if(skip){ try{skip.click();}catch(e){} }
          if(ad){ var v=document.querySelector('video'); if(v&&isFinite(v.duration)&&v.duration>0){ try{v.currentTime=v.duration;}catch(e){} } }
          var ovc=document.querySelector('.ytp-ad-overlay-close-button, .ytp-ad-overlay-close-container button, .ytp-ad-overlay-close-container');
          if(ovc){ try{ovc.click();}catch(e){} }
          if(!styled){ var s=document.createElement('style'); s.id='__lpYTads';
            s.textContent='ytd-display-ad-renderer,ytd-promoted-video-renderer,ytd-promoted-sparkles-web-renderer,'+
              '#masthead-ad,ytd-ad-slot-renderer,ytd-in-feed-ad-layout-renderer,.ytp-ad-overlay-slot,'+
              'ytd-banner-promo-renderer,ytd-statement-banner-renderer{display:none!important}';
            (document.head||document.documentElement).appendChild(s); styled=true; }
        }catch(e){}
      }
      // Adaptive cadence: fast (350ms) only while the page is visible or a video is
      // actually playing (so background-audio ad-skipping still works); otherwise idle at
      // 2s. Parked/hidden YouTube tabs used to run 4 querySelectors every 350ms forever.
      function loop(){ tick();
        var playing=false; try{var v=document.querySelector('video'); playing=v&&!v.paused&&!v.ended;}catch(e){}
        setTimeout(loop, (!document.hidden||playing)?350:2000);
      }
      tick(); setTimeout(loop, 350);
    })();
    """
}
