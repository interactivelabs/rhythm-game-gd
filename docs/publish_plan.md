# Publishing the web build

Plan for putting the game on `lmgb.dev/games/rhythm` without serving the heavy
files from the site itself.

## Decisions so far

- **The page lives on `lmgb.dev/games/rhythm`.** That's the Astro site, deployed
  statically on Vercel. It shows only a click-to-play component.
- **All of Godot's files live in Cloudflare R2**, under `rhythm/` in the
  `dl-toys-v1-static` bucket, served from the custom domain
  `static.dl-toys.com` (in the `dl-toys.com` zone).
- **The game is embedded with an iframe** pointing at
  `https://static.dl-toys.com/rhythm/index.html`.
  - **No CORS needed:** inside the iframe, every file Godot loads (`index.js`,
    `.wasm`, `.pck`, audio worklets) comes from the same R2 domain.
  - **The loader and engine stay together on R2.** `index.js` must match its
    `.wasm` version exactly, so they always deploy together.
  - **Nothing heavy downloads until the visitor clicks Play.** That click also
    satisfies the browser's rule that audio only starts after the user interacts.
- **Not doing these:**
  - **A Vercel rewrite/proxy to R2.** Every download would count against Vercel
    bandwidth, losing R2's free downloads.
  - **Embedding the Godot loader directly in Astro.** It would need CORS and a
    re-sync of the loader settings on every export.

## What's being served

Measured from the current export (`tools/export_web.sh`):

| File | Size | Compressed (gzip) | Notes |
|---|---|---|---|
| `index.wasm` | 37 MB | ~9 MB | Godot engine. Cloudflare compresses it on the fly. |
| `index.pck` | 15 MB | ~14 MB | Almost all of it is the two MP3s (6.5 + 7.9 MB). |
| `index.js`, `index.html`, worklets, `index.png` | <1 MB | | |

So a player downloads about 23 MB today, or about 15 MB if the songs are
re-encoded (see Optional below).

The web preset exports scripts as compressed binary tokens
(`script_export_mode=2`): smaller and not plain-text source in the `.pck`.

The web preset has `variant/thread_support=false`, so no COOP/COEP
(cross-origin isolation) headers are needed anywhere.

## Cloudflare setup (manual, on the dl-toys.com account)

- [x] **Bucket `dl-toys-v1-static` on the custom domain `static.dl-toys.com`.** WAF rules, caching and compression only apply on a
      custom domain, not on `r2.dev`.
- [ ] **Turn off the bucket's `r2.dev` public URL.** Otherwise the files stay
      reachable there, bypassing every rule below.
- [ ] **Restrict embedding to lmgb.dev.** Add a Transform Rule (modify response
      header) for requests whose path starts with `/rhythm/`, setting:
      ```
      Content-Security-Policy: frame-ancestors https://lmgb.dev
      ```
      Browsers enforce it: other sites' iframes get an error instead of the game.
      Direct visits to the URL still work.
- [ ] **Optional: a hotlink deterrent** (WAF custom rule). Block when the path
      starts with `/rhythm/` and the referrer contains neither `lmgb.dev` nor
      `dl-toys.com`. The referrer can be faked or stripped by privacy
      extensions, so this is a light deterrent and may block a few real
      players. It would also block a local Astro dev server (`localhost`) unless
      that's allowed too.
- [x] **`cf` CLI set up** in WSL.

**About CORS:** an R2 CORS policy is not access control. Browsers only check it
when a script fetches files from another domain, and nothing does that in the
iframe setup. It never stops a direct download.

**About compression:** nothing to enable. Cloudflare compresses
`application/wasm` by default on custom domains. On the free plan it may use
Zstandard or Brotli rather than gzip; all are fine. Requirements:

- **Upload with the right `Content-Type`.** Compression is decided by content type.
- **Don't upload files that are already gzipped.** Cloudflare can compress them
  a second time.
- **Don't expect much from the `.pck`.** MP3 data barely compresses.

## Still to build in this repo

### `tools/deploy_web.sh` (done)

Uploads `build/publish/` to the `dl-toys-v1-static` bucket under `rhythm/` with the
Cloudflare `cf` CLI (`cf r2 objects put`), setting each file's content type:

| File | Content type |
|---|---|
| `.html` | `text/html` |
| `.js` | `text/javascript` |
| `.wasm` | `application/wasm` |
| `.pck` | `application/octet-stream` |
| `.png` | `image/png` |

- `index.html` is uploaded **last**, so it never points at files not yet there.
- Then it purges `static.dl-toys.com/rhythm/` from the cache (`cf cache purge`
  by prefix in the `dl-toys.com` zone, available on Free) and prints
  `index.wasm`'s `content-type` / `content-encoding`. Override with
  `CF_DOMAIN` / `CF_ZONE`; `CF_DOMAIN=` (empty) skips the purge.
- `--dry-run` shows the requests without sending them.
- **Cache-Control isn't set on the objects** (`cf r2 objects put` has no option
  for it). Set it with Cache Rules on the custom domain: bypass or a very short
  TTL for `/rhythm/index.html`; a longer edge TTL for the rest, but a browser
  TTL of only a few hours, since purging doesn't clear browsers' copies.
- File names are fixed (`index.*`), so each deploy overwrites the last.

Workflow: `tools/export_web.sh --publish && tools/deploy_web.sh`.

**First deploy verified (2026-12-02)** on `static.dl-toys.com/rhythm/`:

| File | `content-type` | `content-encoding` |
|---|---|---|
| `index.html` | `text/html` | `zstd` |
| `index.js` | `text/javascript` | `zstd` |
| `index.wasm` | `application/wasm` | `zstd` |
| `index.pck` | `application/octet-stream` | none (MP3/Ogg data, expected) |

Keys are stored as `rhythm/<file>` (the `%2F` in the dry-run was only display).
`cf-cache-status` is `DYNAMIC` on every file, so nothing is cached at the edge
yet: that's the Cache Rules item below.

### Astro component (in the lmgb.dev repo, not this one)

`src/components/GameEmbed.astro`, used on the `/games/rhythm` page:

```astro
---
const { src = "https://static.dl-toys.com/rhythm/index.html" } = Astro.props;
---
<div class="game" data-src={src}>
  <button type="button">▶ Play</button>
</div>

<script>
  document.querySelectorAll<HTMLDivElement>(".game").forEach((box) => {
    box.querySelector("button")!.addEventListener("click", () => {
      const frame = document.createElement("iframe");
      frame.src = box.dataset.src!;
      frame.allow = "autoplay; fullscreen; gamepad";
      frame.title = "Game";
      frame.addEventListener("load", () => frame.focus()); // keyboard input goes to the game
      box.replaceChildren(frame);
    });
  });
</script>

<style>
  .game { aspect-ratio: 16 / 9; width: 100%; display: grid; place-items: center; background: #1a1410; }
  .game iframe { width: 100%; height: 100%; border: 0; }
</style>
```

## Optional

- ~~Re-encode the songs~~ **Done:** `assets/Music/song_1.ogg` and `song_2.ogg`,
  Ogg Vorbis q4 (~128 kbps). Songs went from 14.3 MB to 7.2 MB and `index.pck`
  from 15 MB to 8.4 MB, so about 17 MB per play.
- **Build a slimmer custom web engine** (no 3D, unused modules off) to roughly
  halve `index.wasm`. Use the editor's Engine Compilation Configuration plus
  SCons and Emscripten. Only worth it if size still matters after the above.
- **Check the songs' licensing before going public.** The current songs are
  commercial tracks (Zara Larsson, Chappell Roan), so publishing them
  redistributes copyrighted music. Consider royalty-free or licensed songs; the
  Music node's `playlist` makes swapping easy.

## Open items

- [x] R2 bucket name: `dl-toys-v1-static`
- [x] Custom domain: `static.dl-toys.com`
- [ ] **Cache Rules** on `static.dl-toys.com/rhythm/` (files are `DYNAMIC` now)
- [ ] Verify:
  - [x] content types and `content-encoding` (see the deploy section)
  - `frame-ancestors` blocks embedding from another origin
  - the game plays at `lmgb.dev/games/rhythm`
  - in the web build, check the night shader and the music speed-up (web uses
    the Compatibility renderer)
  - high scores survive a reload inside the lmgb.dev iframe (saved to
    `user://leaderboard.json`, i.e. the iframe's IndexedDB; also try Safari,
    which may expire cross-site iframe storage)

## Local testing (already working)

```bash
tools/export_web.sh           # Godot headless export -> build/
tools/export_web.sh --publish # distribution build -> build/publish/
                              # also served at http://localhost:8000/publish/
tools/serve_web.sh      # http://localhost:8000, Ctrl+C to stop
```

## Sources

- [Cloudflare: content compression](https://developers.cloudflare.com/speed/optimization/content/brotli/content-compression/)
- [Cloudflare: compression rules](https://developers.cloudflare.com/rules/compression-rules/)
- [Cloudflare R2: public buckets](https://developers.cloudflare.com/r2/buckets/public-buckets/)
- [Cloudflare: WAF in front of R2 cache](https://developers.cloudflare.com/cache/interaction-cloudflare-products/waf-snippets/)
- [Vercel limits](https://vercel.com/docs/limits)
- [Vercel compression](https://vercel.com/docs/how-vercel-cdn-works/compression)
