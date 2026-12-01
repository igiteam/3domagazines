cat > ~/Downloads/git_clone_repo.sh <<'EOF'
#!/usr/bin/env bash
set -euo pipefail

# ============================================================================
# ABOUT THE TOKEN
# ----------------------------------------------------------------------------
# Generate a GitHub Personal Access Token:
#   - Classic PAT: https://github.com/settings/tokens -> select "repo" scope.
#   - Fine-grained PAT: https://github.com/settings/personal-access-tokens/new
#     -> grant repository access + Contents (Read/Write) & Administration
#        (if creating a repo under a personal account).
#
# If NEW_OWNER is an ORGANIZATION (not your personal account), /user/repos may
# not create the repo directly—create the repo in the org first or adjust the
# API endpoint to /orgs/<org>/repos.
# ============================================================================

# ====== CONFIG ======
OLD_OWNER="igiteam"
OLD_REPO="pdftoflipbook"
DEFAULT_NEW_OWNER="igiteam"
BLOAT_THRESHOLD_BYTES=$((5 * 1024 * 1024)) # 5 MB threshold for auto-flagging bloat
# ====================

format_bytes() {
  local bytes="${1:-0}"
  if command -v awk >/dev/null 2>&1; then
    awk -v b="$bytes" 'BEGIN {
      if (b < 1024) printf "%d B", b;
      else if (b < 1048576) printf "%.1f KB", b/1024;
      else if (b < 1073741824) printf "%.1f MB", b/1048576;
      else printf "%.2f GB", b/1073741824;
    }'
  else
    echo "${bytes} B"
  fi
}

dir_size_bytes() {
  local target="$1"
  if [[ ! -e "${target}" ]]; then
    echo 0
    return
  fi
  du -sk "${target}" 2>/dev/null | awk '{print $1 * 1024}'
}

# Prompt for new repo owner/team (default: igiteam)
printf "New repo owner/team (default: %s): " "${DEFAULT_NEW_OWNER}"
read -r NEW_OWNER
NEW_OWNER="${NEW_OWNER:-${DEFAULT_NEW_OWNER}}"
echo "    -> ${NEW_OWNER}"

# Prompt for new repo name (must not be empty)
while true; do
  printf "New repo name: "
  read -r NEW_REPO
  NEW_REPO="${NEW_REPO// /}"
  if [[ -n "${NEW_REPO}" ]]; then
    break
  fi
  echo "Repo name cannot be empty. Please enter a name." >&2
done
echo "    -> ${NEW_REPO}"

# Prompt for visibility (public is default -- just press Enter)
printf "Repo visibility? [public/private] (default: public): "
read -r VISIBILITY
VISIBILITY="${VISIBILITY:-public}"

case "${VISIBILITY}" in
  public)  PRIVATE_FLAG="false" ;;
  private) PRIVATE_FLAG="true"  ;;
  *)
    echo "Invalid choice '${VISIBILITY}'. Use 'public' or 'private'." >&2
    exit 1
    ;;
esac
echo "    -> ${VISIBILITY}"

# Prompt for token (hidden input)
printf "Paste your GitHub Personal Access Token: "
read -r -s GH_TOKEN
echo

if [[ -z "${GH_TOKEN}" ]]; then
  echo "No token provided. Aborting." >&2
  exit 1
fi

AUTH_OLD="https://x-access-token:${GH_TOKEN}@github.com/${OLD_OWNER}/${OLD_REPO}.git"
AUTH_NEW="https://x-access-token:${GH_TOKEN}@github.com/${NEW_OWNER}/${NEW_REPO}.git"

WORKDIR="$(mktemp -d)"
BARE_DIR="${WORKDIR}/${OLD_REPO}.git"
WORK_DIR="${WORKDIR}/working_tree"

cleanup() {
  if [[ -d "${BARE_DIR}" ]]; then
    git -C "${BARE_DIR}" remote set-url --push origin "https://github.com/${NEW_OWNER}/${NEW_REPO}.git" >/dev/null 2>&1 || true
  fi
  if [[ -d "${WORK_DIR}" ]]; then
    git -C "${WORK_DIR}" remote set-url --push origin "https://github.com/${NEW_OWNER}/${NEW_REPO}.git" >/dev/null 2>&1 || true
  fi
  rm -rf "${WORKDIR}"
}
trap cleanup EXIT

echo "==> Verifying token..."
HTTP_CODE=$(curl -s -o /tmp/gh_whoami.json -w "%{http_code}" \
  -H "Authorization: Bearer ${GH_TOKEN}" \
  -H "Accept: application/vnd.github+json" \
  -H "X-GitHub-Api-Version: 2022-11-28" \
  https://api.github.com/user)

if [[ "${HTTP_CODE}" != "200" ]]; then
  echo "Token check failed (HTTP ${HTTP_CODE}):" >&2
  cat /tmp/gh_whoami.json >&2
  echo >&2
  exit 1
fi
echo "    Token OK (user: $(grep -o '"login": *"[^"]*"' /tmp/gh_whoami.json | head -1 | cut -d'"' -f4))"
rm -f /tmp/gh_whoami.json

echo "==> Creating new empty ${VISIBILITY} repo ${NEW_OWNER}/${NEW_REPO} on GitHub..."
HTTP_CODE=$(curl -s -o /tmp/gh_create_resp.json -w "%{http_code}" \
  -X POST \
  -H "Authorization: Bearer ${GH_TOKEN}" \
  -H "Accept: application/vnd.github+json" \
  -H "X-GitHub-Api-Version: 2022-11-28" \
  https://api.github.com/user/repos \
  -d "{\"name\":\"${NEW_REPO}\",\"private\":${PRIVATE_FLAG},\"auto_init\":false}")

if [[ "${HTTP_CODE}" == "201" ]]; then
  echo "    Created (empty)."
elif [[ "${HTTP_CODE}" == "422" ]]; then
  echo "    Repo already exists (or name conflict). Continuing with push."
  echo "    NOTE: visibility will NOT be changed on an existing repo."
else
  echo "    Unexpected API response (HTTP ${HTTP_CODE}):" >&2
  cat /tmp/gh_create_resp.json >&2
  echo >&2
  exit 1
fi
rm -f /tmp/gh_create_resp.json

echo "==> Bare-cloning source repo..."
git clone --bare "${AUTH_OLD}" "${BARE_DIR}"

BEFORE_BYTES=$(dir_size_bytes "${BARE_DIR}")
echo "    Cloned repo size: $(format_bytes "${BEFORE_BYTES}")"

echo "==> Checking history & files for raw_flipbooks, favicons, and large blobs..."
HAS_RAW_FLIPBOOKS=0
HAS_FAVICONS=0
LARGE_BLOBS_FOUND=0

if git -C "${BARE_DIR}" rev-list --objects --all | grep -qE '(^|[[:space:]])raw_flipbooks(/|$)'; then
  HAS_RAW_FLIPBOOKS=1
fi

if git -C "${BARE_DIR}" rev-list --objects --all | grep -qiE '(^|[[:space:]])(flipbookfavs/|.*favicon.*\.(png|ico|jpg|jpeg|webp|gif)$)'; then
  HAS_FAVICONS=1
fi

LARGE_BLOB_LIST=$(git -C "${BARE_DIR}" rev-list --objects --all \
  | git -C "${BARE_DIR}" cat-file --batch-check='%(objecttype) %(objectname) %(objectsize) %(rest)' \
  | awk -v thresh="$BLOAT_THRESHOLD_BYTES" '$1 == "blob" && $3 >= thresh { printf "    - %s (%d bytes)\n", $4, $3 }')

if [[ -n "${LARGE_BLOB_LIST}" ]]; then
  LARGE_BLOBS_FOUND=1
fi

echo "    - raw_flipbooks in history: $([[ "${HAS_RAW_FLIPBOOKS}" -eq 1 ]] && echo "YES" || echo "no")"
echo "    - favicons / flipbookfavs in history: $([[ "${HAS_FAVICONS}" -eq 1 ]] && echo "YES" || echo "no")"
if [[ "${LARGE_BLOBS_FOUND}" -eq 1 ]]; then
  echo "    - Large blobs (>= $(format_bytes "${BLOAT_THRESHOLD_BYTES}")):"
  echo "${LARGE_BLOB_LIST}"
else
  echo "    - Large blobs (>= $(format_bytes "${BLOAT_THRESHOLD_BYTES}")): none"
fi

SHOULD_DEBLOAT="no"
if [[ "${HAS_RAW_FLIPBOOKS}" -eq 1 || "${HAS_FAVICONS}" -eq 1 || "${LARGE_BLOBS_FOUND}" -eq 1 || "${BEFORE_BYTES}" -ge "${BLOAT_THRESHOLD_BYTES}" ]]; then
  printf "Debloat repository history (strip raw_flipbooks/favicons/large blobs & prune .git)? [Y/n] (default: Y): "
  read -r DEBLOAT_REPLY
  DEBLOAT_REPLY="${DEBLOAT_REPLY:-Y}"
  case "${DEBLOAT_REPLY}" in
    [Yy]|[Yy][Ee][Ss]) SHOULD_DEBLOAT="yes" ;;
    [Nn]|[Nn][Oo])    SHOULD_DEBLOAT="no"  ;;
    *)                SHOULD_DEBLOAT="yes" ;;
  esac
fi

if [[ "${SHOULD_DEBLOAT}" == "yes" ]]; then
  echo "==> Debloating repository..."
  git clone "${BARE_DIR}" "${WORK_DIR}"

  # Remove raw_flipbooks and favicon folders/files from index & working tree
  git -C "${WORK_DIR}" rm -r --cached --ignore-unmatch raw_flipbooks flipbookfavs 2>/dev/null || true
  rm -rf "${WORK_DIR}/raw_flipbooks" "${WORK_DIR}/flipbookfavs" 2>/dev/null || true
  find "${WORK_DIR}" -maxdepth 3 -iname '*favicon*' -type f -exec git -C "${WORK_DIR}" rm --cached --ignore-unmatch {} + 2>/dev/null || true
  find "${WORK_DIR}" -maxdepth 3 -iname '*favicon*' -type f -delete 2>/dev/null || true

  if git -C "${WORK_DIR}" status --porcelain | grep -q .; then
    git -C "${WORK_DIR}" add -A
    git -C "${WORK_DIR}" commit -m "Remove raw_flipbooks and favicon assets during debloat" >/dev/null 2>&1 || true
  fi

  # Rewrite git history to purge raw_flipbooks, flipbookfavs, favicon files, and oversized blobs
  FILTER_BRANCH_SQUASH_WARNING=1
  export FILTER_BRANCH_SQUASH_WARNING

  if command -v git-filter-repo >/dev/null 2>&1; then
    git -C "${WORK_DIR}" filter-repo --force \
      --path raw_flipbooks --invert-paths \
      --path flipbookfavs --invert-paths \
      --path-glob '*favicon*' --invert-paths \
      --strip-blobs-bigger-than 5M
  else
    git -C "${WORK_DIR}" filter-branch --force --index-filter \
      'git rm -r --cached --ignore-unmatch raw_flipbooks flipbookfavs >/dev/null 2>&1 || true;
       git ls-files -z | tr "\0" "\n" | grep -i "favicon" | xargs -r git rm --cached --ignore-unmatch >/dev/null 2>&1 || true' \
      --prune-empty --tag-name-filter cat -- --all
  fi

  # Remove backup refs and aggressively repack/prune .git objects
  git -C "${WORK_DIR}" for-each-ref --format='%(refname)' refs/original/ | while read -r ref; do
    git -C "${WORK_DIR}" update-ref -d "$ref"
  done
  git -C "${WORK_DIR}" reflog expire --expire=now --all
  git -C "${WORK_DIR}" gc --prune=now --aggressive

  AFTER_BYTES=$(dir_size_bytes "${WORK_DIR}/.git")
  echo "    Debloated .git size: $(format_bytes "${AFTER_BYTES}") (was $(format_bytes "${BEFORE_BYTES}"))"

  echo "==> Pushing debloated repository to ${NEW_OWNER}/${NEW_REPO}..."
  git -C "${WORK_DIR}" remote add target "${AUTH_NEW}" 2>/dev/null || git -C "${WORK_DIR}" remote set-url target "${AUTH_NEW}"
  git -C "${WORK_DIR}" push --force target --all
  git -C "${WORK_DIR}" push --force target --tags
else
  echo "==> Mirror-pushing to ${NEW_OWNER}/${NEW_REPO}..."
  git -C "${BARE_DIR}" push --mirror "${AUTH_NEW}"
fi

echo
echo "Done. New repo: https://github.com/${NEW_OWNER}/${NEW_REPO}"
EOF
chmod +x ~/Downloads/git_clone_repo.sh && ~/Downloads/git_clone_repo.sh
