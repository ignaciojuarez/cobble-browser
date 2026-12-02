# Research

Platform and engine research. Open qualification work is in GitHub Issues;
feature documents own current behavior.

## Chromium service and storage boundaries

An isolated ordinary ABI 13 launch ran for 80 seconds with fresh and reused
unmanaged profiles and no broad network-suppression flags. Both observed zero
ListAccounts, AIM, GCM check-in or registration requests after targeted startup
changes. Component-update POSTs remained, and network-time traffic occurred in
the fresh profile. This supports only the measured unmanaged startup path;
managed policy, explicit sign-in, network changes and the current ABI 16 package
need separate captures. Safe Browsing being compiled/default-on is not proof
of active protection. Keep security updates while reviewing background traffic.

Website-data scopes differ by engine. WebKit supports record-based deletion or
global time-based removal, not their intersection. Chromium's domain filter
does not promise removal of every renderer/GPU cache and may affect cookies at
domain scope; its site inventory does not enumerate ordinary HTTP cache
entries. The UI must describe actual category/scope limits and report partial
failure. Sources in Chromium 153:
`content/browser/browsing_data/browsing_data_remover_impl.cc`,
`content/browser/storage_partition_impl.cc`,
`chrome/browser/browsing_data/chrome_browsing_data_remover_delegate.cc`.

The reviewed Chromium build has `USE_PROPRIETARY_CODECS=0` and Widevine disabled.
Native child Seatbelt inspection covered renderers, GPU, network and storage,
but not every utility service. `CHROMIUM.md` records the current pin and runtime
evidence; a later runtime must be checked again.

## Cross-engine authentication

WebKit and Chromium use separate website stores. A host-scoped, default-off
cookie transfer can help ordinary cookie sessions across an explicit engine
switch; it cannot establish universal login. Cookies may be incomplete,
rotated, partitioned or tied to device keys and server risk checks. Empty source
preserves destination state; conflicting destination cookies require explicit
replacement. The local 9/9 fixture uses synthetic accounts, and real-site
acceptance requires manual review. See [`login-sharing.md`](docs/features/login-sharing.md).

An identity-provider login can instead create a **new** destination-engine
session through the site's own authorization flow. That is a separate future
feature: state, nonce, PKCE, issuer, redirect, page lifetime and callback
consumption must stay bound to one request. GET redirects are only a potential
starting scope; POST callbacks, opener messages, silent iframes and FedCM need
other handling. Apple
[`ASWebAuthenticationSession`](https://developer.apple.com/documentation/authenticationservices/aswebauthenticationsession)
does not export browser cookies. Google also documents
[embedded-user-agent restrictions](https://developers.google.com/identity/protocols/oauth2/policies).

## Agent browser automation (November 2026)

- Playwright MCP and Chrome DevTools MCP drive a browser over CDP and address
  elements through accessibility-tree refs; Chrome now asks before attaching to
  a running browser. Claude in Chrome and similar extensions confine agents to
  their own tab group. Cobble's outline refs and Agents space follow those
  patterns over Apple Events instead of a debugging port.
- WebMCP (pages declaring tools for agents, moving from `navigator.modelContext`
  toward `document.modelContext`) is a draft with no WebKit implementation.
  Watch it; when WebKit ships it, list a page's declared tools in the outline
  and call them through the same Read/Use switches.
- A reported `safaridriver --mcp` mode is unverified; recheck Safari release
  notes before relying on it.

## YouTube ads (2026-11)

- In-video ads are listed in first-party player JSON (`adPlacements`,
  `adSlots`, `playerAds`) and served from the same hosts as the video, so
  network rules cannot block them. Blockers remove those fields in the page
  before the player reads them ([uAssets quick fixes](https://github.com/uBlockOrigin/uAssets/blob/master/filters/quick-fixes.txt)).
- YouTube answers removed ads with a server-side stall of roughly the ads'
  length. uBlock Origin reloads the video with a request context that has no
  ads; measured in Cobble, that cut the start from 12–17 s to 2–5 s.
- `WKContentRuleList` cannot edit responses or run scripts, and a
  `WKUserScript` has no URL matching. uBO Lite's scriptlet bundle is about
  700 KB per frame, too heavy for every page. A WKWebExtension's
  `declarativeNetRequest` rules reportedly do not block in third-party
  WebKit hosts on macOS 26 ([cmux #7340](https://github.com/manaflow-ai/cmux/issues/7340)).
- Broader blocking could later compile EasyList and uBO lists with AdGuard's
  GPL-3.0 [SafariConverterLib](https://github.com/AdguardTeam/SafariConverterLib)
  into split rule lists (150,000 rules each) plus per-site scriptlets.

## Product choices still requiring evidence

- WebKit's native content-rule lists and Chromium's Declarative Net Request
  are different blockers. Bundled rules, site exceptions, private scope and
  extension grants must be qualified per engine; do not promise universal
  Chrome-extension compatibility on WebKit. [Chromium DNR API](https://developer.chrome.com/docs/extensions/reference/api/declarativeNetRequest).
- Chromium's selected-file path intentionally denies sibling access and file
  subresources. Broad file access would require a new security design; see
  `CHROMIUM.md`.
- The current Chromium runtime starts with zero Chromium tabs. Compare
  WebKit-only, mixed and Chromium-default use on equivalent workloads before
  deciding whether delayed startup is needed. Existing three-snapshot raw RSS
  diagnostics double-count shared memory and do not qualify a per-tab cost.
- Default-browser registration is a Launch Services choice. Apple Passwords,
  passkeys and the Chromium system helper are distinct approval paths; see
  [`apple-browser.md`](docs/features/apple-browser.md).
