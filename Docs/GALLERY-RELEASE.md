# Releasing the Gallery as a disk image

The [Gallery DMG workflow](../.github/workflows/gallery-dmg.yml) builds
`SwiftMath-Gallery-<version>.dmg`: SwiftMath Gallery for the Mac, signed with a
Developer ID certificate and notarized by Apple. The app requires macOS 27
or later and a CPU architecture supported by the build. It runs by hand for an existing tag, builds the image
with
[`Examples/SwiftMathGallery/Scripts/make-dmg.sh`](../Examples/SwiftMathGallery/Scripts/make-dmg.sh)
and, when asked, attaches it and its SHA-256 checksum to the release.

Keep the tested disk image and its checksum together. If the release was
signed and notarized locally, upload those exact files. Running the workflow
again would create a different build. After verifying the public downloads,
[refresh the documentation site](DOCS-SITE.md#gallery-downloads).

## One-time setup

These steps need the Apple Developer account's Account Holder (for the
certificate) and a repository admin (for the secrets).

1. **Developer ID Application certificate.** In Xcode › Settings › Accounts,
   select the team, Manage Certificates…, **+**, *Developer ID Application*.
   Then, in Keychain Access, find *Developer ID Application: <name> (<team>)*
   under My Certificates, export it with its private key as a `.p12` file, and
   give it a password.
2. **App Store Connect API key** for notarization. An existing key works (the
   one MathDocs uses for TestFlight, for instance); otherwise create one in App
   Store Connect › Users and Access › Integrations › App Store Connect API with
   the *Developer* role. Note its Key ID and the Issuer ID, and keep the `.p8`.
3. **Repository secrets and variable** in Settings › Secrets and variables › Actions:

   | Name | Kind | Value |
   | --- | --- | --- |
   | `DEVELOPER_ID_CERTIFICATE` | secret | `base64 -i DeveloperID.p12 \| pbcopy`, then paste |
   | `DEVELOPER_ID_CERTIFICATE_PASSWORD` | secret | the `.p12`'s password |
   | `ASC_KEY_ID` | secret | the API key's Key ID |
   | `ASC_ISSUER_ID` | secret | the Issuer ID |
   | `ASC_API_KEY` | secret | the whole `.p8` file, `-----BEGIN PRIVATE KEY-----` included |
   | `APPLE_TEAM_ID` | variable | the ten-character Team ID |

The app needs no App ID, provisioning profile or App Store record: Developer ID
distribution outside the App Store only signs and notarizes it.

## Each release

Publishing a release does not start the workflow. For a release that exists:

1. **Rehearse.** Actions › Gallery DMG › Run workflow, with the tag (such as
   `1.1.0`) and *Attach* off. The run keeps the image as an artifact. Download
   it, compare its SHA-256 with the `.sha256` file, and open, edit and export a
   formula on a clean Mac with macOS 27.
2. **Attach.** Run the workflow again with *Attach* on. It attaches only an image
   that is signed with Developer ID, accepted by the notary service, stapled
   and accepted by Gatekeeper; anything else fails the run:

   | State | Result |
   | --- | --- |
   | No certificate | signed ad hoc, artifact only; *Attach* fails the run |
   | Certificate, no notary key | signed, not notarized, artifact only; *Attach* fails the run |
   | Notarization rejected or invalid | the run fails and prints the notary log |
   | Stapling or Gatekeeper check fails | the run fails |

   `Examples/SwiftMathGallery/Scripts/test_make_dmg.py` tries these cases with
   stand-ins for Apple's tools; a pull request that changes the packaging runs it.

3. Mention the download in the README only once the asset and its checksum
   resolve on the release page.

A tag older than the Gallery's app icon (any tag before 1.1.0) builds an app
with the default icon, because the app comes from the tag.

The same script builds an image locally on a Mac with Xcode 27; without
`TEAM_ID` it is signed ad hoc and opens only with Control-click › Open:

```bash
VERSION=1.1.0 bash Examples/SwiftMathGallery/Scripts/make-dmg.sh   # build/SwiftMath-Gallery-1.1.0.dmg
```

## Screenshots

The README's screenshots of the gallery come from an iPad simulator, in light
and dark appearance; taking them needs no screen-recording permission:

```bash
bash Examples/SwiftMathGallery/Scripts/screenshots.sh   # Docs/Images/gallery/*.png
```

The formula images of the README come from `swift-math` itself, on macOS or Linux:

```bash
bash Scripts/Docs/showcase.sh                            # Docs/Images/showcase/*.png
```
