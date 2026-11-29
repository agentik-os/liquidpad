# Releasing LiquidPad

One command, run on the Mac:

```bash
./release.sh
```

That is the whole release. It builds the app, signs it, notarizes it, staples the
ticket, signs the Sparkle appcast, creates the GitHub release with both assets,
then checks the published feed from the outside and fails loudly if anything is
wrong.

Before this script existed, steps 4 to 6 were manual, so versions 3.57 to 3.61
and 3.64 were built and never reached a single user. That is the failure this
page exists to prevent.

## This cannot run on the Linux VPS

`release.sh` refuses immediately on anything but macOS, and it is right to. It
needs Xcode and the Swift toolchain, `codesign`, `hdiutil`, `xcrun notarytool`,
and three secrets that live in the operator's macOS Keychain and nowhere else.
There is no way to release LiquidPad from the VPS, by design.

`./release.sh --help` runs anywhere and builds nothing, so the usage text is
readable from any machine.

## What must exist on the Mac, once

1. **Xcode** with the command line tools. Check: `swift --version`, `xcrun --version`.
2. **A Developer ID Application certificate** in the login Keychain.
   Xcode, Settings, Accounts, your Apple ID, Manage Certificates, plus,
   "Developer ID Application". Check: `security find-identity -v -p codesigning`.
   `release.sh` picks it up automatically when there is exactly one. With several,
   name the one you want:
   `DEVID="Developer ID Application: Your Name (TEAMID)" ./release.sh`
3. **The notarization profile**, stored once under the name `liquidpad-notary`,
   using an app-specific password from appleid.apple.com:
   ```bash
   xcrun notarytool store-credentials liquidpad-notary \
     --apple-id "you@example.com" --team-id "YOURTEAMID" \
     --password "xxxx-xxxx-xxxx-xxxx"
   ```
   Override the name with `NOTARY_PROFILE=other-name ./release.sh`.
   The preflight only warns when it cannot see this profile, because the Keychain
   layout notarytool uses is not a documented contract. A warning here is not a
   reason to stop: if the credentials really are missing, notarytool says so
   plainly a minute later.
4. **The Sparkle EdDSA private key** in the Keychain (service
   `https://sparkle-project.org`, account `ed25519`). Its public half is pinned in
   `bundle.sh` as `SUPublicEDKey`. Without the matching private key, updates the
   app downloads will not validate. The key is never read, printed, copied or
   passed as an argument by this script: Sparkle's own `sign_update` reads it from
   the Keychain and prints only the signature.
5. **Sparkle's `sign_update` tool.** The simplest install is
   `brew install --cask sparkle`. `release.sh` also looks in the SwiftPM and Xcode
   artifact caches. If your copy lives elsewhere, point at its directory:
   `SPARKLE_BIN=/path/to/Sparkle/bin ./release.sh`.
6. **`gh` logged in as `agentik-os`.** Check: `gh api user --jq .login`.
   If it prints another account: `gh auth switch -u agentik-os`.
   The releases repo is public (`agentik-os/liquidpad-releases`) and separate from
   this private code repo, which is why the account matters.

## How to bump the version

Edit **`bundle.sh`** and nothing else. Both keys, same value:

```
<key>CFBundleVersion</key>         <string>3.65</string>
<key>CFBundleShortVersionString</key><string>3.65</string>
```

Commit that, then run `./release.sh`. The script reads the version back out of
`bundle.sh` and never writes it, so the shipped `Info.plist`, the git tag, the
release title and the appcast cannot drift apart. Passing a version explicitly
(`./release.sh 3.65`) is only an assertion: if `bundle.sh` says something else the
script refuses and tells you to bump `bundle.sh` first.

The releases repo and the update feed URL are read out of `bundle.sh` too, from
the `SUFeedURL` the shipped app actually polls. Change the feed there and the
release follows it automatically.

## Release notes

Optional. Write an HTML snippet and pass it:

```bash
./release.sh --notes notes-3.65.html
```

It becomes both the Sparkle update dialog text and the GitHub release body.
Without it, the appcast carries no description and the release body is just the
version. Keep the notes free of long dashes, they read as machine written.

## What it refuses to do

* It will not run on a dirty working tree, so every release traces to a commit.
* It will not overwrite an existing release, and will not move an existing tag.
  If `v3.65` is already on the releases repo it stops and says so. Bump the
  version, or delete that release by hand if it was a mistake.
* It never pushes anything, and never force-pushes anything. Pushing the code
  repo stays a separate, deliberate act.
* It never writes a key, a token or a password anywhere. The GitHub token is read
  into a variable and never printed, which is also why you should never run this
  script under `bash -x`.

## When notarization is rejected

`xcrun notarytool submit --wait` prints a submission id and the status. On
`Invalid`, ask Apple what it disliked:

```bash
xcrun notarytool log <submission-id> --keychain-profile liquidpad-notary
```

The usual causes, in the order they actually happen here:

* **A nested binary signed without the hardened runtime.** Sparkle is signed
  inside out by `sign-and-notarize.sh` (XPC services, then `Autoupdate`, then
  `Updater.app`, then the framework, then the app without `--deep`). If that order
  is disturbed, notarization fails on the nested bundles.
* **A missing secure timestamp.** Every `codesign` call needs `--timestamp`, which
  needs working network access to Apple.
* **Expired or revoked certificate.** `security find-identity -v -p codesigning`
  stops listing it. Issue a new Developer ID Application certificate.
* **Credentials rejected.** The app-specific password was revoked, or the Apple ID
  was moved to a different team. Re-run `notarytool store-credentials`.

Nothing has been published at that point: notarization happens before the GitHub
release is created, so a rejection leaves the feed untouched. Fix the cause and
run `./release.sh` again from the top.

## When the upload fails after notarization succeeded

Notarization takes minutes and does not need repeating. The DMG on disk is
already signed, notarized and stapled, so resume with:

```bash
./release.sh --skip-build
```

It re-checks that the DMG is really stapled and really is the version you are
releasing, then signs the appcast and publishes. It refuses if either check
fails, so it can never publish a stale build.

## What "done" looks like

The final self check runs unauthenticated, the way a user's app sees it, and the
script exits non-zero if any part disagrees:

* the feed the app polls returns HTTP 200,
* the version it advertises is the version just released,
* the floating DMG download returns 200 or 206,
* the byte length in the appcast equals the real size of the DMG, both the local
  file and the published one,
* the signature served is the one just produced.

Then it prints the release, DMG and appcast URLs. Existing installs pick the
update up on their next Sparkle check, which runs hourly.
