# Releasing the Gallery as a disk image

The [Gallery DMG workflow](../.github/workflows/gallery-dmg.yml) builds
`SwiftMath-Gallery-<version>.dmg`: SwiftMath Gallery for the Mac, signed with a
Developer ID certificate and notarized by Apple, so it opens on any Mac with
macOS 27 without a warning. It builds the image when a release is published,
with
[`Examples/SwiftMathGallery/Scripts/make-dmg.sh`](../Examples/SwiftMathGallery/Scripts/make-dmg.sh),
and attaches it and its SHA-256 checksum to the release.

The workflow has not run yet, and no release carries the image so far. Until a
run has been verified, the Gallery is built from source
([SwiftMath Gallery](../Examples/SwiftMathGallery/README.md)).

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

Nothing to do: publishing the release starts the workflow, which attaches the
image about 15 minutes later. To build it for a release that already exists, run
the workflow by hand (Actions › Gallery DMG › Run workflow) with the tag, such
as `1.0.1`.

Without the certificate secrets, the workflow still builds the image, signed ad
hoc, and keeps it only as an artifact of the run; such an image opens only with
Control-click › Open. The same script builds one locally on a Mac with Xcode 27:

```bash
VERSION=1.0.1 bash Examples/SwiftMathGallery/Scripts/make-dmg.sh   # build/SwiftMath-Gallery-1.0.1.dmg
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
