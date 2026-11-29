#!/bin/bash
# release.sh: publish one LiquidPad version with a single command, on the Mac.
#
# It composes the pieces that already work (bundle.sh, sign-and-notarize.sh) and
# adds the two steps that were never scripted, which is why six built versions
# never reached a user: the signed Sparkle appcast, and the GitHub release on
# the public releases repo.
#
#   ./release.sh          take the version written in bundle.sh
#   ./release.sh 3.65     same, but refuse unless bundle.sh says 3.65 too
#   ./release.sh --help   usage (safe to run anywhere, builds nothing)
#
# Read docs/RELEASING.md first. This cannot run on the Linux VPS: it needs
# Xcode, a Developer ID identity, the notarization profile and the Sparkle
# EdDSA private key, and all four live in the operator's macOS Keychain.
#
# Never run this with `bash -x`: the GitHub token is read into a variable and a
# trace would print it.
set -euo pipefail
cd "$(dirname "$0")"

APP="LiquidPad.app"
DMG="LiquidPad.dmg"
APPCAST="appcast.xml"          # gitignored, generated here, uploaded as a release asset
GH_ACCOUNT="agentik-os"
NOTARY_PROFILE="${NOTARY_PROFILE:-liquidpad-notary}"
VERIFY_TRIES=12
VERIFY_SLEEP=5

NOTES_FILE=""
SKIP_BUILD=0
WANTED_VERSION=""

# ---------------------------------------------------------------- output

step() { printf '\n▸ %s\n' "$*"; }
ok()   { printf '  ok: %s\n' "$*"; }
warn() { printf '  warning: %s\n' "$*" >&2; }
die()  { printf '\n✗ %s\n' "$*" >&2; exit 1; }

usage() {
  cat <<'HELPTEXT'
release.sh: build, notarize and publish one LiquidPad version.

USAGE
  ./release.sh [VERSION] [options]

  VERSION   optional. When given it must equal the version already written in
            bundle.sh. It never edits bundle.sh: bump bundle.sh first, so the
            shipped Info.plist and the appcast can never disagree.

OPTIONS
  --notes FILE   HTML snippet used as the Sparkle release notes and as the
                 GitHub release body. Omitted when absent.
  --skip-build   reuse the LiquidPad.dmg already built, notarized and stapled
                 in this directory. For resuming after a failed upload only.
                 Refuses if the DMG is missing, unstapled, or the wrong version.
  --help, -h     this text.

WHAT IT DOES
  1. preflight (macOS, tools, git clean, gh account, tag still free)
  2. ./bundle.sh          builds the .app and stamps the version
  3. ./sign-and-notarize.sh   signs, builds the DMG, notarizes, staples
  4. signs the appcast enclosure with Sparkle sign_update
  5. creates the GitHub release and uploads LiquidPad.dmg + appcast.xml
  6. re-checks the published feed unauthenticated, and fails if it is wrong

It never overwrites an existing tag or release, and it never pushes anything.
Prerequisites and recovery: docs/RELEASING.md
HELPTEXT
}

# ---------------------------------------------------------------- arguments

while [ $# -gt 0 ]; do
  case "$1" in
    -h|--help)   usage; exit 0 ;;
    --notes)     [ $# -ge 2 ] || die "--notes needs a file path"; NOTES_FILE="$2"; shift 2 ;;
    --skip-build) SKIP_BUILD=1; shift ;;
    -*)          usage >&2; die "unknown option: $1" ;;
    *)
      [ -z "$WANTED_VERSION" ] || { usage >&2; die "give at most one version, got '$WANTED_VERSION' and '$1'"; }
      WANTED_VERSION="$1"; shift ;;
  esac
done

# ---------------------------------------------------------------- helpers

# The one place the version lives is bundle.sh, so read it back out of bundle.sh.
plist_value_in_bundle_sh() {
  sed -n "s|.*<key>$1</key>[[:space:]]*<string>\([^<]*\)</string>.*|\1|p" bundle.sh | head -1
}

# Sparkle ships sign_update with its distribution. Look in the usual places
# rather than assuming one install method.
find_sparkle_tool() {
  local tool="$1" c root
  if [ -n "${SPARKLE_BIN:-}" ]; then
    [ -x "$SPARKLE_BIN/$tool" ] && { printf '%s\n' "$SPARKLE_BIN/$tool"; return 0; }
    return 1
  fi
  if c="$(command -v "$tool" 2>/dev/null)"; then printf '%s\n' "$c"; return 0; fi
  for c in /opt/homebrew/Caskroom/sparkle/*/bin/"$tool" /usr/local/Caskroom/sparkle/*/bin/"$tool"; do
    [ -x "$c" ] && { printf '%s\n' "$c"; return 0; }
  done
  for root in .build/artifacts "$HOME/Library/Caches/org.swift.swiftpm/artifacts" "$HOME/Library/Developer/Xcode/DerivedData"; do
    [ -d "$root" ] || continue
    c="$(find "$root" -maxdepth 8 -type f -name "$tool" -perm -u+x -print -quit 2>/dev/null || true)"
    [ -n "$c" ] && { printf '%s\n' "$c"; return 0; }
  done
  return 1
}

# CDATA cannot contain the sequence that closes it, so split it if the notes do.
cdata_escape() { sed 's/]]>/]]]]><![CDATA[>/g' "$1"; }

# ---------------------------------------------------------------- version

[ -f bundle.sh ] || die "bundle.sh not found. Run this from the LiquidPad repo root."

VERSION="$(plist_value_in_bundle_sh CFBundleShortVersionString)"
BUNDLE_VERSION="$(plist_value_in_bundle_sh CFBundleVersion)"
[ -n "$VERSION" ] || die "could not read CFBundleShortVersionString out of bundle.sh"
[ "$VERSION" = "$BUNDLE_VERSION" ] || die \
  "bundle.sh disagrees with itself: CFBundleShortVersionString=$VERSION, CFBundleVersion=$BUNDLE_VERSION. Fix bundle.sh first."

if [ -n "$WANTED_VERSION" ] && [ "$WANTED_VERSION" != "$VERSION" ]; then
  die "you asked for $WANTED_VERSION but bundle.sh says $VERSION. Bump bundle.sh first (CFBundleVersion and CFBundleShortVersionString), then re-run."
fi

TAG="v$VERSION"
MIN_SYSTEM="$(plist_value_in_bundle_sh LSMinimumSystemVersion)"
[ -n "$MIN_SYSTEM" ] || MIN_SYSTEM="14.0"

# The feed URL in bundle.sh is what the shipped app actually polls, so the repo
# to publish to, and the URLs to verify at the end, are derived from it.
FEED_URL="$(plist_value_in_bundle_sh SUFeedURL)"
[ -n "$FEED_URL" ] || die "no SUFeedURL in bundle.sh, cannot tell where the app looks for updates"
RELEASES_REPO="$(printf '%s' "$FEED_URL" | sed -n 's|^https://github.com/\([^/]*/[^/]*\)/releases/.*|\1|p')"
[ -n "$RELEASES_REPO" ] || die "cannot read owner/repo out of SUFeedURL: $FEED_URL"
DMG_FEED_URL="https://github.com/$RELEASES_REPO/releases/latest/download/$DMG"
DMG_PINNED_URL="https://github.com/$RELEASES_REPO/releases/download/$TAG/$DMG"

printf 'LiquidPad %s  (tag %s)\n' "$VERSION" "$TAG"
printf 'releases repo: %s\n' "$RELEASES_REPO"

# ---------------------------------------------------------------- preflight

step "Preflight"

[ "$(uname -s)" = "Darwin" ] || die \
  "this runs on macOS only. It needs Xcode, codesign, the notarization profile and the Sparkle key in the Keychain. The Linux VPS cannot build or sign LiquidPad."

for c in swift xcrun codesign hdiutil gh curl git; do
  command -v "$c" >/dev/null 2>&1 || die "missing command: $c"
done
[ -x /usr/libexec/PlistBuddy ] || die "missing /usr/libexec/PlistBuddy"
ok "macOS toolchain present"

for s in bundle.sh sign-and-notarize.sh make-dmg.sh; do
  [ -x "./$s" ] || die "missing or not executable: ./$s"
done

if [ -n "$NOTES_FILE" ]; then
  [ -f "$NOTES_FILE" ] || die "notes file not found: $NOTES_FILE"
fi

if [ -n "$(git status --porcelain)" ]; then
  git status --short >&2
  die "the working tree is not clean. Commit or stash first, so the release is reproducible from a known commit."
fi
ok "working tree clean at $(git rev-parse --short HEAD)"

# The signing identity. sign-and-notarize.sh requires DEVID; find it when unset.
if [ -z "${DEVID:-}" ]; then
  ids="$(security find-identity -v -p codesigning 2>/dev/null | grep 'Developer ID Application' || true)"
  count="$(printf '%s' "$ids" | grep -c 'Developer ID Application' || true)"
  case "$count" in
    0) die "no \"Developer ID Application\" certificate in the Keychain. See docs/RELEASING.md." ;;
    1) DEVID="$(printf '%s' "$ids" | sed -n 's/.*"\(Developer ID Application: [^"]*\)".*/\1/p')" ;;
    *) printf '%s\n' "$ids" >&2
       die "several Developer ID Application identities. Pick one: DEVID=\"Developer ID Application: ...\" ./release.sh" ;;
  esac
fi
export DEVID
ok "signing identity: $DEVID"

SIGN_UPDATE="$(find_sparkle_tool sign_update || true)"
[ -n "$SIGN_UPDATE" ] || die \
  "Sparkle's sign_update not found. Install it (brew install --cask sparkle) or point at it with SPARKLE_BIN=/path/to/sparkle/bin. See docs/RELEASING.md."
ok "sparkle tool: $SIGN_UPDATE"

if ! security find-generic-password -s "com.apple.gke.notary.tool" -a "$NOTARY_PROFILE" >/dev/null 2>&1; then
  warn "could not see a notarytool profile named '$NOTARY_PROFILE' in the Keychain. If notarization fails on credentials, re-run xcrun notarytool store-credentials (docs/RELEASING.md)."
fi

# GitHub, on the agentik-os account. The token is never printed nor written down.
if tok="$(gh auth token -u "$GH_ACCOUNT" -h github.com 2>/dev/null)" && [ -n "$tok" ]; then
  export GH_TOKEN="$tok"
fi
unset tok
gh_login="$(gh api user --jq .login 2>/dev/null || true)"
[ -n "$gh_login" ] || die "gh is not authenticated. Run: gh auth login  (as $GH_ACCOUNT)"
[ "$gh_login" = "$GH_ACCOUNT" ] || die \
  "gh is authenticated as '$gh_login', not '$GH_ACCOUNT'. Run: gh auth switch -u $GH_ACCOUNT"
ok "github: $gh_login"

gh api "repos/$RELEASES_REPO" >/dev/null 2>&1 || die "cannot reach repos/$RELEASES_REPO with this account"
if gh api "repos/$RELEASES_REPO/releases/tags/$TAG" >/dev/null 2>&1; then
  die "release $TAG already exists on $RELEASES_REPO. This script never overwrites a release. Bump the version in bundle.sh, or delete that release by hand if it was a mistake."
fi
if gh api "repos/$RELEASES_REPO/git/ref/tags/$TAG" >/dev/null 2>&1; then
  die "tag $TAG already exists on $RELEASES_REPO. This script never moves a tag."
fi
ok "$TAG is free on $RELEASES_REPO"

# ---------------------------------------------------------------- build

if [ "$SKIP_BUILD" -eq 1 ]; then
  step "Reusing the existing DMG (--skip-build)"
  [ -f "$DMG" ] || die "--skip-build but $DMG is not here. Run without it."
  [ -d "$APP" ] || die "--skip-build but $APP is not here. Run without it."
  ondisk="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$APP/Contents/Info.plist" 2>/dev/null || true)"
  [ "$ondisk" = "$VERSION" ] || die "--skip-build but the app on disk is version '${ondisk:-unreadable}', not $VERSION. Run without it."
  xcrun stapler validate "$DMG" >/dev/null 2>&1 || die "--skip-build but $DMG carries no stapled notarization ticket. Run without it."
  ok "$DMG is version $VERSION and stapled"
else
  # bundle.sh runs twice: once here so a version mismatch fails in seconds, and
  # once inside sign-and-notarize.sh (line 41). The swift build is incremental,
  # so the second pass costs seconds, and it buys a fail-fast gate in front of a
  # notarization that takes minutes.
  step "Building $APP"
  ./bundle.sh

  built="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$APP/Contents/Info.plist")"
  [ "$built" = "$VERSION" ] || die "the built app says $built but this release is $VERSION. bundle.sh and its own Info.plist disagree."
  ok "built app reports $built"

  step "Signing, notarizing and stapling (several minutes)"
  ./sign-and-notarize.sh
fi

[ -f "$DMG" ] || die "$DMG was not produced"
DMG_SIZE="$(stat -f%z "$DMG")"
ok "$DMG is $DMG_SIZE bytes"

# ---------------------------------------------------------------- appcast

step "Signing the appcast"

# sign_update reads the EdDSA private key from the Keychain and prints only the
# public half of the job: the signature and the length. The key never leaves the
# Keychain and is never echoed.
sig_line="$("$SIGN_UPDATE" "$DMG")"
ED_SIGNATURE="$(printf '%s' "$sig_line" | sed -n 's/.*sparkle:edSignature="\([^"]*\)".*/\1/p')"
SIGNED_LENGTH="$(printf '%s' "$sig_line" | sed -n 's/.*length="\([0-9]*\)".*/\1/p')"
[ -n "$ED_SIGNATURE" ] || die "sign_update returned no signature. Is the EdDSA private key in the Keychain (account ed25519, service https://sparkle-project.org)?"
[ "$SIGNED_LENGTH" = "$DMG_SIZE" ] || die "sign_update signed $SIGNED_LENGTH bytes but $DMG is $DMG_SIZE bytes"
ok "enclosure signed, $SIGNED_LENGTH bytes"

PUB_DATE="$(LC_ALL=C date '+%a, %d %b %Y %H:%M:%S %z')"
DESCRIPTION=""
if [ -n "$NOTES_FILE" ]; then
  DESCRIPTION="            <description><![CDATA[$(cdata_escape "$NOTES_FILE")]]></description>
"
fi

cat > "$APPCAST" <<XML
<?xml version="1.0" standalone="yes"?>
<rss xmlns:sparkle="http://www.andymatuschak.org/xml-namespaces/sparkle" version="2.0">
    <channel><title>LiquidPad</title>
        <item><title>$VERSION</title><pubDate>$PUB_DATE</pubDate>
            <sparkle:version>$VERSION</sparkle:version><sparkle:shortVersionString>$VERSION</sparkle:shortVersionString>
            <sparkle:minimumSystemVersion>$MIN_SYSTEM</sparkle:minimumSystemVersion>
$DESCRIPTION            <enclosure url="$DMG_PINNED_URL" length="$DMG_SIZE" type="application/octet-stream" sparkle:edSignature="$ED_SIGNATURE"/>
        </item></channel>
</rss>
XML

ok "wrote $APPCAST"
printf '%s\n' "----- $APPCAST -----"
cat "$APPCAST"
printf '%s\n' "--------------------"

# ---------------------------------------------------------------- publish

step "Creating release $TAG on $RELEASES_REPO"

if [ -n "$NOTES_FILE" ]; then
  gh release create "$TAG" --repo "$RELEASES_REPO" --title "$VERSION" --latest \
    --notes-file "$NOTES_FILE" "$DMG" "$APPCAST"
else
  gh release create "$TAG" --repo "$RELEASES_REPO" --title "$VERSION" --latest \
    --notes "LiquidPad $VERSION" "$DMG" "$APPCAST"
fi
ok "release created with both assets"

# ---------------------------------------------------------------- verify

step "Verifying the published feed, unauthenticated"

HDR="$(mktemp)"
BODY="$(mktemp)"
trap 'rm -f "$HDR" "$BODY"' EXIT

# The alias needs a moment to point at the new release, so retry a bounded
# number of times before calling it a failure.
code=""
for i in $(seq 1 "$VERIFY_TRIES"); do
  code="$(curl -sSL --max-time 30 -o "$BODY" -w '%{http_code}' "$FEED_URL" || true)"
  [ "$code" = "200" ] && break
  printf '  appcast not live yet (HTTP %s), retry %s/%s\n' "${code:-none}" "$i" "$VERIFY_TRIES"
  sleep "$VERIFY_SLEEP"
done
[ "$code" = "200" ] || die "the appcast alias returned HTTP ${code:-none}: $FEED_URL"
ok "appcast alias returns 200"

served_version="$(sed -n 's|.*<sparkle:shortVersionString>\([^<]*\)</sparkle:shortVersionString>.*|\1|p' "$BODY" | head -1)"
[ "$served_version" = "$VERSION" ] || die "the feed advertises '$served_version', this release is '$VERSION'"
ok "feed advertises $served_version"

served_length="$(sed -n 's/.*<enclosure [^>]*length="\([0-9]*\)".*/\1/p' "$BODY" | head -1)"
[ -n "$served_length" ] || die "no enclosure length in the served appcast"
[ "$served_length" = "$DMG_SIZE" ] || die "the feed advertises $served_length bytes, $DMG is $DMG_SIZE bytes"
ok "feed advertises the real byte length ($served_length)"

served_sig="$(sed -n 's/.*sparkle:edSignature="\([^"]*\)".*/\1/p' "$BODY" | head -1)"
[ "$served_sig" = "$ED_SIGNATURE" ] || die "the served signature is not the one just produced"
ok "feed carries the signature just produced"

# HEAD first. Some asset redirects refuse HEAD, so fall back to a one byte range
# request, which also hands back the real total size in Content-Range.
: > "$HDR"
dmg_code="$(curl -sIL --max-time 60 -o /dev/null -D "$HDR" -w '%{http_code}' "$DMG_FEED_URL" || true)"
if [ "$dmg_code" != "200" ]; then
  : > "$HDR"
  dmg_code="$(curl -sL --max-time 60 -r 0-0 -o /dev/null -D "$HDR" -w '%{http_code}' "$DMG_FEED_URL" || true)"
fi
case "$dmg_code" in
  200|206) ok "DMG alias returns $dmg_code" ;;
  *) die "the DMG alias returned HTTP ${dmg_code:-none}: $DMG_FEED_URL" ;;
esac

remote_size="$(sed -n 's|^[Cc]ontent-[Rr]ange:[[:space:]]*bytes 0-0/\([0-9]*\).*|\1|p' "$HDR" | tail -1)"
[ -n "$remote_size" ] || remote_size="$(sed -n 's/^[Cc]ontent-[Ll]ength:[[:space:]]*\([0-9]*\).*/\1/p' "$HDR" | tail -1)"
if [ -n "$remote_size" ]; then
  [ "$remote_size" = "$DMG_SIZE" ] || die "the published DMG is $remote_size bytes, the signed one is $DMG_SIZE bytes"
  ok "published DMG is $remote_size bytes, same as the signed one"
else
  warn "the DMG alias did not report a size, so only the appcast length was checked against the local file"
fi

# ---------------------------------------------------------------- done

cat <<EOF

✅ LiquidPad $VERSION is live.

   release   https://github.com/$RELEASES_REPO/releases/tag/$TAG
   dmg       $DMG_PINNED_URL
   download  $DMG_FEED_URL
   appcast   $FEED_URL

Existing installs pick it up on their next Sparkle check (hourly).
EOF
