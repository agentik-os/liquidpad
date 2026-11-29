import AppKit
import WebKit

/// Notification-badge support for rail icons.
///
/// Each loaded web view runs a tiny polling script (`Badges.observerJS`) that
/// reads its `document.title` (e.g. "(3) WhatsApp", "Inbox (12) — Gmail") plus a
/// few per-host heuristics, then posts an unread count over the `"lpbadge"`
/// message handler. The controller routes that to the matching `RailItemView`'s
/// `badgeCount`, which draws a small red disc with the number (top-right of the
/// tile). All of this is gated by the `liquidpad.badges` pref (default on).
enum Badges {

    /// UserDefaults pref: show notification badges on rail icons. Default on.
    static let prefKey = "liquidpad.badges"

    static var enabled: Bool {
        UserDefaults.standard.object(forKey: prefKey) as? Bool ?? true
    }

    /// The WK message-handler name. Mirrors the `"lpmusic"` channel.
    static let channel = "lpbadge"

    /// Injected at documentEnd into the main frame. Polls the title (and a couple
    /// of host heuristics) every ~2s and posts `{count: Int}`. Guarded so it only
    /// ever installs one interval per page. Kept deliberately light.
    static let observerJS = """
    (function(){if(window.__lpBadge)return;window.__lpBadge=1;
    function fromTitle(t){if(!t)return 0;
      // "(3) ...", "...(3)...", "•3 ...", "[3] ..." → first integer in parens/brackets.
      var m=t.match(/[\\(\\[]\\s*(\\d+)\\s*[\\)\\]]/);
      if(m){var n=parseInt(m[1],10);return isNaN(n)?0:n;}
      // Leading "3 " style (e.g. some chat apps prefix the count).
      var m2=t.match(/^\\s*(\\d+)\\b/);
      if(m2){var n2=parseInt(m2[1],10);return isNaN(n2)?0:n2;}
      return 0;}
    function heuristic(){try{
      // Generic favicon/badge selectors used by common web apps.
      var sels=['[aria-label*=unread]','.unread-count','[data-testid*=unread]'];
      for(var i=0;i<sels.length;i++){var e=document.querySelector(sels[i]);
        if(e){var n=parseInt((e.textContent||'').replace(/[^0-9]/g,''),10);if(!isNaN(n)&&n>0)return n;}}
    }catch(e){}return 0;}
    var __last=-1;
    function send(){try{var c=fromTitle(document.title);if(!c)c=heuristic();c=c||0;
      // Post ONLY when the count changes — the poll otherwise fired constant
      // cross-process IPC from every warm app for nothing.
      if(c!==__last){__last=c;window.webkit.messageHandlers.lpbadge.postMessage({count:c});}}catch(e){}}
    // (A duplicated install guard here used to return BEFORE the interval/observer were
    // ever set up, silently killing all badges — the line-1 guard already covers it.)
    var iv=setInterval(send,8000);send();
    var obs=null;
    // React quickly to title changes (most chat apps mutate <title>).
    try{var t=document.querySelector('title');
      if(t){obs=new MutationObserver(send);obs.observe(t,{childList:true,subtree:true,characterData:true});}}catch(e){}
    // Stop polling when the page is torn down (e.g. the app is paused/unloaded).
    window.addEventListener('pagehide',function(){try{clearInterval(iv);if(obs)obs.disconnect();window.__lpBadge=0;}catch(e){}});
    })();
    """

    /// Clamp/sanitize a message-handler body into a count. Caps very large counts
    /// so the badge stays a sane width (the view renders "99+" above 99).
    static func parseCount(_ body: Any?) -> Int {
        guard let dict = body as? [String: Any] else { return 0 }
        let raw = (dict["count"] as? Int) ?? Int((dict["count"] as? Double) ?? 0)
        return min(99, max(0, raw))   // keep internal state in sync with the "99+" display
    }
}
