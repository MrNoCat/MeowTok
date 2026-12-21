// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
// MeowTok — © 2025-2026 @m3owmeres (m3owmeres). GNU GPL v3 with additional terms, see LICENSE.
//
// «MeowTok для Safari» (2.1.8, owner: «все ссылки на TikTok открываются в MeowTok, даже с другим bundle ID»).
// A re-signed MeowTok no longer gets TikTok's universal links (they belong to TikTok's own signature), so a tiktok.com
// link stays in Safari. This script hands the page's address to MeowTok through its own scheme:
//   meowtok://open?url=<the https address>
// The mod turns it back into a universal link inside the app (Features/Links/CLDSafariLinks.x), so TikTok itself opens
// the video, profile, sound, hashtag or short vm./vt. link — whatever bundle ID MeowTok has, and even with the official
// TikTok installed beside it (the «meowtok» scheme belongs to MeowTok alone).
// Each address is handed over once per tab; back in Safari, a small «Open in MeowTok» button lets it go again.
(function () {
    "use strict";
    if (window.top !== window) return;   // frames (embeds, ads) never redirect

    var SEEN_KEY = "meowtok.handed";
    var CONTENT = [
        /^\/@[^/]+\/?$/,                         // a profile
        /^\/@[^/]+\/(video|photo|live)(\/\d+)?/, // a post or a live
        /^\/(video|photo|v)\/\d+/,               // a post without its author
        /^\/t\/[^/]+/,                           // a short share link
        /^\/(tag|music|discover|place|collection|playlist)\/[^/]+/
    ];
    var SKIP = /^\/(login|signup|logout|legal|privacy|terms|business|creators?|about|support|safety|embed|developers?|ads|link|transparency|coin|wallet|setting)/i;

    function wanted(u) {
        var host = u.hostname.toLowerCase();
        if (host === "vm.tiktok.com" || host === "vt.tiktok.com") return u.pathname.length > 1;
        if (host !== "tiktok.com" && host.slice(-11) !== ".tiktok.com") return false;
        if (/^(ads|business|developers|seller|shop|support|newsroom|careers|effecthouse)\./.test(host)) return false;
        var p = u.pathname || "/";
        if (SKIP.test(p)) return false;
        if (p === "/" || p === "") return true;   // tiktok.com itself → the app's feed
        for (var i = 0; i < CONTENT.length; i++) if (CONTENT[i].test(p)) return true;
        return false;
    }

    function handed() {
        try { return JSON.parse(sessionStorage.getItem(SEEN_KEY) || "{}"); } catch (e) { return {}; }
    }
    function remember(href) {
        try {
            var m = handed();
            m[href] = Date.now();
            sessionStorage.setItem(SEEN_KEY, JSON.stringify(m));
        } catch (e) {}
    }

    function open(href) {
        remember(href);
        window.location.href = "meowtok://open?url=" + encodeURIComponent(href);
    }

    function label() {
        try { return browser.i18n.getMessage("open") || "Open in MeowTok"; } catch (e) { return "Open in MeowTok"; }
    }

    // The button for coming back to the page: bottom centre, above the page, one tap hands the address over again.
    function showButton(href) {
        if (!document.body && !document.documentElement) {
            document.addEventListener("DOMContentLoaded", function () { showButton(href); }, { once: true });
            return;
        }
        if (document.getElementById("meowtok-open")) return;
        var b = document.createElement("button");
        b.id = "meowtok-open";
        b.type = "button";
        b.textContent = label();
        b.setAttribute("style", [
            "position:fixed", "left:50%", "bottom:calc(env(safe-area-inset-bottom, 0px) + 18px)", "transform:translateX(-50%)",
            "z-index:2147483647", "padding:12px 22px", "border:0", "border-radius:999px",
            "background:#6f5bff", "color:#fff", "font:600 16px -apple-system,system-ui,sans-serif",
            "box-shadow:0 6px 20px rgba(0,0,0,.28)", "-webkit-tap-highlight-color:transparent"
        ].join(";"));
        b.addEventListener("click", function (e) { e.preventDefault(); open(window.location.href.split("#")[0] || href); });
        (document.body || document.documentElement).appendChild(b);
    }

    var last = "";
    function check() {
        var href = window.location.href.split("#")[0];
        if (href === last) return;
        last = href;
        var u;
        try { u = new URL(href); } catch (e) { return; }
        if (!wanted(u)) return;
        var t = handed()[href];
        if (t) {   // already handed over in this tab: only the button
            if (document.readyState === "loading") document.addEventListener("DOMContentLoaded", function () { showButton(href); }, { once: true });
            else showButton(href);
            return;
        }
        open(href);
        // Back in Safari later (the app opened, or MeowTok is not installed): the button stays for another try.
        function onVis() {
            if (document.visibilityState === "visible") {
                document.removeEventListener("visibilitychange", onVis);
                showButton(href);
            }
        }
        document.addEventListener("visibilitychange", onVis);
        setTimeout(function () {
            document.removeEventListener("visibilitychange", onVis);
            if (document.visibilityState === "visible") showButton(href);
        }, 2500);
    }

    check();
    // tiktok.com is a single-page site: a new address without a page load is looked at too (cheap: one string compare).
    setInterval(check, 800);
})();
