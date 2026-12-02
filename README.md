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
