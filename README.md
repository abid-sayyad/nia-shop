# Nia pendant shop: shop.breaksnbuilds.space

The 3D hero page for the Nia pendant. Until the Raspberry Pi is ready it runs on
GitHub Pages (see "Host it on GitHub Pages for now" below). Once the Pi takes over,
every push to `main` builds the site on GitHub, deploys it to the Pi, checks it,
and puts the previous version back if anything is wrong.

## What's here

| Path | What it is |
| --- | --- |
| `site/index.html` | The page: layout, styles and the three.js scene, all in one file |
| `site/assets/nia.glb` | The pendant model, converted from your CAD (PENDENT_NEW_FILE1) |
| `site/vendor/three/` | three.js r147 (`three.min.js`, `GLTFLoader.js`, `RoomEnvironment.js`), MIT licence, served from your own site |
| `cad/` | The Python scripts that turned the STEP file into `nia.glb` and rounded the case edges |
| `scripts/build.sh` | The build step: copies `site/` to `dist/` and fails on a missing file, a bad model or a script syntax error |
| `.github/workflows/pages.yml` | For now: build and publish to GitHub Pages on every push to `main` |
| `.github/workflows/deploy.yml` | Later: build on GitHub, then deploy on the Pi's runner (manual-only until the Pi is ready) |
| `pi/` | Server setup: Caddyfile, deploy/rollback/watchdog scripts, systemd timer, `install.sh` |
| `templates/blog-deploy.yml` | The same workflow for your blog repo |

The full setup guide (Pi, Cloudflare Tunnel, DNS, runner, blog move) is the doc
"Host shop.breaksnbuilds.space and your blog on a Raspberry Pi".

## Try it on your computer

```bash
cd site
python3 -m http.server 8000
# open http://localhost:8000
```

Open it through a local server like this, not by double-clicking `index.html`:
browsers block loading the model from a `file://` page.

## Editing

- Text, colours and layout: `site/index.html`.
- A new model: replace `site/assets/nia.glb` (keep the name, or change `fetch('assets/nia.glb')` in the page).
- Fonts load from Google Fonts. Everything else is served from this repo.
- The Order button is not connected to a checkout yet.

## Host it on GitHub Pages for now

The build check in `scripts/build.sh` runs before every publish, so a broken push
never replaces the live site: the run fails and the last good version stays up.

1. Create a new repository on GitHub named `nia-shop-site` and make it **Public**
   (Pages on a private repository needs a paid GitHub plan).
2. Push this folder to it:
   ```bash
   cd nia-shop-site
   git init -b main
   git add .
   git commit -m "Nia shop site"
   git remote add origin https://github.com/abid-sayyad/nia-shop-site.git
   git push -u origin main
   ```
3. In the repository: **Settings → Pages → Build and deployment → Source: GitHub Actions**.
4. **Actions → Publish to GitHub Pages → Run workflow** (the first push ran before
   Pages was switched on, so run it once by hand). When it's green the site is at
   `https://abid-sayyad.github.io/nia-shop-site/`.
5. At Hostinger: **hPanel → Domains → breaksnbuilds.space → DNS / Nameservers → DNS records**,
   add a record: Type `CNAME`, Name `shop`, Points to `abid-sayyad.github.io`, TTL default.
   If a record named `shop` is already there, edit that one instead. Leave the
   redirect on `breaksnbuilds.space` itself as it is.
6. Back in **Settings → Pages → Custom domain**, enter `shop.breaksnbuilds.space`
   and Save. When the DNS check turns green, tick **Enforce HTTPS** (GitHub can take
   a while to issue the certificate; the box is greyed out until then).
7. Optional but worth it: verify the domain on your GitHub account
   (**profile Settings → Pages → Add a domain**, then add the TXT record it shows at
   Hostinger), so nobody else can point a Pages site at your subdomain.

No `CNAME` file is needed in the repo: with the GitHub Actions source, the custom
domain lives in the Pages settings.

After that, every push to `main` updates the site in a minute or two.

## Moving to the Raspberry Pi later

1. Make the repository **private** (Settings → General → Danger zone).
2. Disable `pages.yml` (**Actions → Publish to GitHub Pages → ⋯ → Disable workflow**)
   and remove the custom domain under Settings → Pages.
3. In `deploy.yml`, put the `push:` trigger back (the comment there shows the two lines).
4. Follow the Pi guide. When you set up DNS for the Pi, delete the `shop` CNAME
   that points to `abid-sayyad.github.io` (if you move nameservers to Cloudflare,
   delete it in Cloudflare if the import copied it).

## Deploys and rollback (on the Pi)

- Push to `main` → the **build** job runs on GitHub. If it fails, nothing reaches the Pi.
- The **deploy** job runs on the Pi: it unpacks the build into a new release folder,
  switches the site to it in one step, then checks `/`, the model and three.js, and
  that `/version.txt` shows the new commit. If the check fails, the previous release
  goes back live and the run shows a red X.
- Every 5 minutes a watchdog on the Pi checks both sites; if one breaks later, it
  restarts Caddy, then rolls that site back to the newest release that passes.
- Manual rollback on the Pi:
  `sudo -u deploy /opt/sitedeploy/rollback.sh shop --list` then
  `sudo -u deploy /opt/sitedeploy/rollback.sh shop` (or add a release name).

## Keep the repo private once the Pi runner is attached

Don't register the Pi's runner while the repo is public for GitHub Pages.
A self-hosted runner runs whatever a workflow tells it to. GitHub advises against
self-hosted runners on public repositories, because a pull request from a stranger
could run code on your Pi.
# nia-shop
