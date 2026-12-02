# flipbook

[https://flipbook.macosxjs.com](https://flipbook.macosxjs.com)

## Screenshots

![Example Output](https://raw.githubusercontent.com/igiteam/flipbook/refs/heads/main/pdf-to-flipbook-example.gif)


## What is this?

This is an application that converts any PDF/CBZ document into an interactive HTML flipbook with realistic page-turning effects. Just drag and drop a PDF, click convert, and you get a beautiful browser-based flipbook that works on desktop and mobile devices.

## Clone and setup in minutes
```
https://github.com/igiteam/flipbook/blob/main/git_clone_repo.sh
```

## Features

- Drag & drop PDF conversion
- Creates high-quality PNG images from each page
- Generates interactive HTML flipbook using Turn.js
- Bookmark ribbon for quick page navigation
- Mouse wheel scrolling support
- Touch-friendly for mobile devices
- Remembers last page you were reading
- Dual-page view in landscape, single-page in portrait


## Output

The converter creates:

- PNG images of each page (saved as `[name]_page_1.png`, etc.)
- Interactive HTML flipbook (`[name]_flipbook.html`)

## How the Flipbook Works

- **Mouse/Touch**: Click and drag page corners to flip
- **Scroll wheel**: Scroll anywhere to navigate pages
- **Bookmark ribbon**: Drag the ribbon on the left side to jump pages
- **Orientation**: Automatically switches between single and dual-page view
- **Memory**: Saves your last read page in browser storage
- **Keyboard**: Left/right arrow keys to navigate

## Notes

- Large PDFs may take a few moments to convert
- Output images are optimized JPEGs (80% quality) for good balance of quality and file size
- The flipbook works offline once generated - all assets are self-contained

## License

Free to use and modify

## How They Line Up Next to Each Other

| Stage | Your Tool | Input | Output |
| :--- | :--- | :--- | :--- |
| **Repo setup** | `git_clone_repo.sh` | Source repo + new repo name | Empty GitHub repo + mirror push |
| **Single-item picker** | Archive Downloader HTML | `archive.org/details/...` URL | Filtered file list + `curl` `.sh` |
| **Bulk search & links** | Python Archive Search | Search query + limit | `.txt` URL lists + `wget` `.sh` |
| **URL-to-FlipBook** | Batch FlipBook Pipeline | `.txt` / URL list of PDF/CBZ links | Converted flipbooks + `converted_flipbooks.txt` |
| **Folder-to-FlipBook** | `flipbook_client.py` | Local folder of PDFs | Flipbooks + `uploaded/` + `upload_logs.txt` |
| **Local-to-Archive.org** | Archive.org Uploader | Local PDF/CBZ files + IA S3 keys | Archive.org item + `upload_progress.json` |

Estimated Conversion Speed & Cost per Run

# GitHub Actions Runner Speed & Cost Guide (Concurrent Page Rendering)

This reference explains how your flipbook conversion pipeline scales across different GitHub Actions runners when using parallel page processing (`ProcessPoolExecutor`), how many pages render simultaneously on each machine, and what each run costs.

---

## 1. How Concurrent Pages Work in Your Script

Your converter uses:

```python
max_workers = max(1, min(os.cpu_count() or 2, page_count))

```

* **1 CPU core = 1 page rendering at the same time:**
* **Old sequential code:** Processed **1 page at a time** back-to-back, leaving extra CPU cores idle.
* **New parallel code:** Opens a worker pool with **1 worker process per CPU core**. On an 8-core machine, **8 pages render simultaneously**; as soon as any worker finishes a page, it immediately picks up the next remaining page until the entire book is finished.


* **Automatic cap on small books:** Because of `min(..., page_count)`, an 11-page PDF on a 64-core machine only spawns **11 workers** rather than 64 idle processes.

---

## 2. Concurrent Pages, Runtime & Cost by Machine Size

*(Based on your **21m 14s** baseline on a standard 2-core runner: ~18m 14s of CPU page rendering + ~3m of fixed network/ZIP/Git work that cannot be parallelized across pages)*

| Machine | Concurrent Pages at Once | How a 120-Page Book Runs | Page Rendering Time | + Fixed I/O (Download/ZIP/Git) | Total Run Time | Cost per Run |
| --- | --- | --- | --- | --- | --- | --- |
| **Linux 2-core x64** *(Free Standard)* | **2 pages at once** | 60 waves of 2 pages | ~10–12m | ~3m | **~13–15m** | **$0.00** *(free public)* / $0.09 private |
| **Linux 4-core ARM64** | **4 pages at once** | 30 waves of 4 pages | ~5–6m | ~3m | **~8–9m** | **$0.07** |
| **Linux 4-core x64** | **4 pages at once** | 30 waves of 4 pages | ~5–6m | ~3m | **~8–9m** | **$0.11** |
| **Linux 8-core ARM64** *(Best Sweet Spot)* | **8 pages at once** | 15 waves of 8 pages | ~2.5–3m | ~3m | **~5m 30s – 6m** | **$0.08** |
| **Linux 8-core x64** | **8 pages at once** | 15 waves of 8 pages | ~2.5–3m | ~3m | **~5m 30s – 6m** | **$0.13** |
| **Linux 16-core x64** | **16 pages at once** | 8 waves of 16 pages | ~1m 15s – 1m 30s | ~3m | **~4m – 4m 30s** | **$0.21** |
| **Linux 32-core x64** | **32 pages at once** | 4 waves of 32 pages | ~40–50s | ~3m | **~3m 30s – 4m** | **$0.33** |
| **Linux 64-core x64** | **64 pages at once** | 2 waves of 64 pages | ~20–30s | ~3m | **~3m – 3m 30s** | **$0.65** |
| **Linux 96-core x64** | **96 pages at once** | 1–2 waves *(caps at page count)* | ~15–20s | ~3m | **~3m** | **$0.76** |

---

## 3. Why 64 Concurrent Pages Doesn't Make the Whole Job 64x Faster

1. **The ~3-minute network & Git floor:** Even if 64 cores render all 120 pages in ~25 seconds, the runner still has to download the PDF/CBZ from Archive.org, zip all PNGs, push files to Git, and upload the release ZIP—which takes ~3 minutes on a single connection.
2. **RAM & disk contention:** Running 64 `pdftoppm` or ImageMagick `convert` processes simultaneously reads the source PDF and writes 64 large PNGs at once, competing for memory and disk I/O.
3. **Idle cores on short issues:** On shorter 10–20 page issues, most cores on a 32/64/96-core runner sit idle while you still pay the full per-minute rate.

---

## 4. Per-Minute Runner Rates & Fixed-Duration Cost Table

GitHub meters Actions jobs per minute, rounded **up** to the next whole minute (for example, `21m 14s` = **22 billed minutes**). Standard runners (`ubuntu-latest`, `windows-latest`, `macos-latest`) are **$0** on public repositories; larger runners (4+ cores) are always billed per minute and require a **GitHub Team** or **Enterprise** billing account.

| Machine | Rate / Min | 5m Run | 10m Run | 21m 14s Run (22m) | 45m Run | 60m Run |
| --- | --- | --- | --- | --- | --- | --- |
| **Linux 2-core x64** *(Standard)* | **$0.006** | $0.03 *(free public)* | $0.06 *(free public)* | $0.13 *(free public)* | $0.27 *(free public)* | $0.36 *(free public)* |
| **Linux 4-core ARM64** | **$0.008** | $0.04 | $0.08 | $0.18 | $0.36 | $0.48 |
| **Linux 4-core x64** | **$0.012** | $0.06 | $0.12 | $0.26 | $0.54 | $0.72 |
| **Linux 8-core ARM64** | **$0.014** | $0.07 | $0.14 | $0.31 | $0.63 | $0.84 |
| **Linux 8-core x64** | **$0.022** | $0.11 | $0.22 | $0.48 | $0.99 | $1.32 |
| **Linux 16-core x64** | **$0.042** | $0.21 | $0.42 | $0.92 | $1.89 | $2.52 |
| **Linux 32-core x64** | **$0.082** | $0.41 | $0.82 | $1.80 | $3.69 | $4.92 |
| **Linux 64-core x64** | **$0.162** | $0.81 | $1.62 | $3.56 | $7.29 | $9.72 |
| **Linux 96-core x64** | **$0.252** | $1.26 | $2.52 | $5.54 | $11.34 | $15.12 |
| **Windows 2-core x64** *(Standard)* | **$0.010** | $0.05 *(free public)* | $0.10 *(free public)* | $0.22 *(free public)* | $0.45 *(free public)* | $0.60 *(free public)* |
| **macOS 3/4-core** *(Standard)* | **$0.062** | $0.31 *(free public)* | $0.62 *(free public)* | $1.36 *(free public)* | $2.79 *(free public)* | $3.72 *(free public)* |

---

## 5. Recommended Setup

* **Best $0 option:** Keep `runs-on: ubuntu-latest` (2-core Linux) on your public repo with `ProcessPoolExecutor` enabled—cuts ~21m runs down to **~13–15m** at **$0 cost**.
* **Best paid upgrade:** **Linux 8-core ARM64** (`$0.014/min`)—renders **8 pages concurrently** and finishes a 120-page book in **~5.5–6 minutes** for **~$0.08 per run**.



# FlipBook Archive & Converter

A portable flipbook bookshelf (`index.html`), converter & Archive.org importer (`upload.html`), and live progress tracker (`inprogress.html`) powered by `magazines.json`, `progress/`, and GitHub Actions.

---

## Hosting: GitHub Pages (`github.io`) vs. Netlify

### Static Hosting on GitHub Pages (`github.io`)
You can host the static site directly on **GitHub Pages** (`https://<owner>.github.io/<repo>/`) to:
- Browse flipbooks on the shelf (`index.html`)
- Check conversion progress files (`inprogress.html`)
- Browse Archive.org items and generate `.sh` download scripts (`upload.html`)

> **Note:** Because GitHub Pages only serves static files and has no safe server environment for secret tokens, **triggering conversions directly from the upload/convert button will not work on `github.io` alone—and that is fine.** You can still run workflows manually from the **Actions** tab or GitHub CLI (`gh workflow run`).

### Enabling Web Upload & Conversion via Netlify
To make the browser **Convert to FlipBook** / **Batch Convert Selected** buttons trigger GitHub Actions:
1. Create a GitHub token with workflow dispatch and repository write permissions (`actions:write` and `contents:write`, or `repo` + `workflow`).
2. Add the token and repository settings as **Environment variables** in **Netlify**:
   - `GITHUB_TOKEN` — your GitHub token
   - `GH_OWNER` — your GitHub username or organization
   - `GH_REPO` — your repository name
   - `GH_WORKFLOW_FILE` — your workflow file in `.github/workflows/` (for example, `convert-flipbook.yml`)
   - `GH_REF` — branch name (usually `main`)
3. Point the dispatch request in `upload.html` to your **Netlify** function endpoint.

---

## Cloning & Running Your Own Instance

1. **Clone the repository** and initialize an empty catalog in `magazines.json` if starting fresh:
   ```json
   {
     "success": true,
     "history": []
   }

### Enabling Web Upload & Conversion via Netlify
To trigger `workflow_dispatch` from the web UI:
1. Create a fine-grained GitHub personal access token at [GitHub Personal Access Tokens](https://github.com/settings/personal-access-tokens/new) scoped to your target repository with:
   - **Actions:** Read and write
   - **Contents:** Read and write
2. Add the token and repository settings as **Environment variables** in **Netlify**:
   - `GITHUB_TOKEN` — your GitHub personal access token
   - `GH_OWNER` — your GitHub username or organization
   - `GH_REPO` — your repository name
   - `GH_WORKFLOW_FILE` — your workflow file in `.github/workflows/` (for example, `convert-flipbook.yml`)
   - `GH_REF` — branch name (usually `main`)
3. Point the dispatch endpoint in `upload.html` to your **Netlify** function URL.


## Archive.org
```
1.Set Archive.org S3 Keys in .env:Credentials & Config.Add IA_ACCESS_KEY, IA_SECRET_KEY, ITEM_IDENTIFIER, and your item metadata fields (ITEM_TITLE, ITEM_DESCRIPTION, ITEM_COLLECTION, ITEM_MEDIATYPE, ITEM_SUBJECT, ITEM_YEAR, ITEM_LICENSE) to .env (kept out of Git via .gitignore).Verification: Run python3 -c "import os; from dotenv import load_dotenv; load_dotenv(); assert os.getenv('IA_ACCESS_KEY') and os.getenv('IA_SECRET_KEY')" and confirm it exits with status 0.
```

## Developer notes (this repo modified for github use)

```
https://github.com/igiteam/flipbook/
index.html
upload.html
convert_flipbook.py
netlify/functions/dispatch-flipbook.js
.github/workflows/convert-pdf.yml
flipbookfavs/*.png

https://github.com/igiteam/flipbook/releases
*_flipbook.zip

https://flipbook.macosxjs.com
https://flipbook.macosxjs.com/upload
```

this works offline html
```
<script type="text/javascript" src="https://cdn.jsdelivr.net/gh/igiteam/flipbook@main/jquery-1.12.4.min.js"></script>
<script type="text/javascript" src="https://cdn.jsdelivr.net/gh/igiteam/flipbook@main/magazine_turn.js"></script>
```

this works online html
```
<script type="text/javascript" src="https://raw.githubusercontent.com/igiteam/flipbook/refs/heads/main/jquery-1.12.4.min.js"></script>
<script type="text/javascript" src="https://raw.githubusercontent.com/igiteam/flipbook/refs/heads/main/magazine_turn.js"></script>
```

the new version should handle both if not check this pls

```
Here is the 1-by-1 list of files to change for magazin-progress.json live tracking across the full pipeline:
1. convert_flipbook.py
  - Compute cache_key (MD5 of source_url) right up front and write an initial queued / downloading entry to magazin-progress.json.
  - Update magazin-progress.json periodically during PDF rendering (pdftoppm) and CBZ extraction (current_page, total_pages, percent, stage, message, updated_at), plus after thumbnail/OG generation, ZIP creation, and release upload.
  - Mark status: "completed" (percent: 100) after updating magazines.json, or status: "failed" with the error message in main()'s except block if anything fails.
2. .github/workflows/convert-pdf.yml
  - Commit and push magazin-progress.json right at the start of the job so the UI sees progress immediately instead of waiting 20 minutes.
  - Run a lightweight background sync loop while convert_flipbook.py runs that checks if magazin-progress.json changed and rebases/pushes only magazin-progress.json on an interval.
  - In the final commit step, stage magazines.json, flipbookfavs/, and magazin-progress.json together.
3. dispatch-flipbook.js (your Netlify dispatch function)
  - Compute and return the id (cache_key MD5 of the URL) along with title, format, and source_url in the 202 JSON response so the frontend knows the exact key to poll in magazin-progress.json.
4. upload.html
  - Add a live progress card/banner that activates on form submit and displays elapsed time, stage, message, and percentage (0%–100%).
  - Poll magazin-progress.json (with cache busting) every few seconds and cross-check magazines.json, stopping on status === "completed" (refreshing the catalog/ready state) or status === "failed" (showing the error).
5. magazin-progress.json (new file in repo root)
  - Initialize as {} in the repo (or let the workflow create/update it on main) so fetches from the site/repo succeed cleanly from the first run.
```
