# The documentation site

`https://thorfuchs.github.io/Swift-Math-Engine/` is one static site: a landing page with a quick start, the engine's capabilities, a Gallery and research, and the DocC documentation of every product. It always documents **the newest stable release**, built from that release's tag. Pull requests get a checked preview of the full candidate, which is never published.

| Path | Content | Comes from |
| --- | --- | --- |
| `/Swift-Math-Engine/` | landing page | `Docs/Site` (tooling) with values from the release |
| `/Swift-Math-Engine/<Module>/documentation/<module>/` | DocC for each product the release has | the release's catalogs and symbol graphs |
| `/Swift-Math-Engine/chemistry/` | how to write `\ce` and `\pu`: every example with its drawing and a sentence | the release's `chemistry.json` of `SwiftMathReference`, if it has one, drawn by the release's own `swift-math` |
| `/Swift-Math-Engine/papers/` | the PDFs of `Docs/Papers`, byte for byte | the release, if it contains them |
| `/Swift-Math-Engine/quickstart/` | SVG, PNG and PDF written by the quick start | `Examples/QuickStart` built and run against the release |
| `/Swift-Math-Engine/assets/drawings/` | the formula drawings | the release's own `swift-math` |
| `/Swift-Math-Engine/build-info.json` | version, tag, commit, routes, paper checksums | the build |

Everything that describes the package (version, products, articles, papers, drawings, export samples) comes from the documented commit, so a release's site shows only what that release contains: for 1.0.1 that is six products on Linux, seven on macOS, no Office Math, OpenDocument or papers, and up to 1.3.0 no chemistry page. The page design, the identity and the Gallery screenshots come from the workflow's own commit.

## The chemistry page

`Sources/SwiftMathReference/Resources/chemistry.json` holds the examples, their order and their explanations. The same file is `ReferenceCatalogue.chemistry` and the Chemistry page of SwiftMath Gallery, so a new example appears in all three. `Docs/Site/chemistry.html` is the page around them, and `reference` in `site.json` names both, the font and the `highlights` that the landing page shows. A highlight must be the source of an example.

## Gallery downloads

The landing page shows the Mac download and SHA-256 links together when the documented release contains both `SwiftMath-Gallery-<version>.dmg` and its matching `.dmg.sha256`. Previews and releases without the pair retain the source instructions.

Adding files to an existing release does not trigger a new publication. After verifying both downloads, run **Documentation site** on `main` to refresh the latest stable site. Check `releaseAssets` for `gallery-dmg` in `build-info.json` and follow both links under `#gallery-app`.

## Turning on GitHub Pages (once)

1. **Settings → Pages → Build and deployment → Source: GitHub Actions.**
2. **Settings → Environments → `github-pages` → Deployment branches and tags:** keep `main` (manual rebuilds) and add a **tag** rule `*.*.*` (stable release tags such as `1.1.0`). Without the tag rule, a release run stops at the deploy job with "not allowed to deploy to github-pages".
3. **Actions → Documentation site → Run workflow** on `main`. This publishes the current stable release; it is also the first setup when the newest release predates this workflow.
4. Verify (below). Then link the site from the README.

## Runner split

Ubuntu resolves the version, compiles the CLI and QuickStart, renders the examples, converts all nine catalogs with DocC, checks the site and publishes the Pages artifact. Linux rendering uses FreeType, HarfBuzz and Cairo. Native parity tests, SwiftUI builds and signing stay on Apple hosts.

Only the public symbol graphs of `SwiftMathSwiftUI` and `SwiftMathNative` need an Apple SDK. In particular, `RenderResult.renderedFormula` is absent from the Linux graph. The `xcode-27` job exports both graphs on the first build, after expiry or when native inputs change. The artifact contains no executable or rendered page. The producer replaces its checkout prefix, and the consumer restores paths under the documented commit before DocC builds links.

The key covers the export script, Xcode generation, package manifests, dependency lock and the source tree of both products including their dependencies. Catalog prose, CLI version, website, screenshots, release assets and unrelated targets do not invalidate it. When changing the dependency closure, review `UNRELATED` in `Scripts/Docs/apple-graphs.py`. Change the toolchain key when upgrading Xcode.

Only successful production runs of this repository's site workflow supply previous artifacts (30-day retention). Preview runs cannot supply production. On a graph miss, a successful tagged release of this same workflow can also supply the two compiled Apple catalogs while its Pages artifact is retained. The source and manifest trees, lockfile, articles and theme must match exactly, with only the CLI version file excluded. The build verifies the release identity and Apple entry points, relocates source links and replaces the old headers. The other seven catalogs, CLI, samples and landing page are built afresh. With neither input available the job runs Xcode. An invalid bundle fails the build before deployment. After a successful release build, manually dispatch the workflow on main for the same tag. The extraction job should be skipped and all nine catalogs, current release links and Gallery downloads should still be present.

## When it runs

| Event | Builds | Publishes |
| --- | --- | --- |
| Pull request to `main` that touches sources, docs, the quick start, these scripts or the workflow | the pull request's head, all nine catalogs required, assembled on Linux | no; artifact `docs-site-preview-<sha>` (a `.tar.gz` of the site) for 14 days |
| Release published, stable (`1.2.3`), not a draft or prerelease, highest stable version | the tag's commit | yes |
| Release that is older than the newest stable release, a prerelease or a draft | nothing (a notice in the run) | no |
| Run workflow, from `main` | the newest stable release's tag | yes |
| Run workflow from any other branch or tag | nothing; the run fails | no |

A failed build or check stops the run before the deploy job, so the live site keeps the last good build. Production runs share one concurrency group and are never cancelled midway. Just before publishing, the deploy job asks GitHub again for the newest stable release and its tag's commit; if either changed during the build, it refuses. After publishing it reads `build-info.json` from the live site until it reports the built commit (up to five minutes).

Only the deploy job has `pages: write` and `id-token: write`, inside the `github-pages` environment. Every other job reads only. The deploy job publishes the Pages artifact that the build job of the same run uploaded after its checks.

## Checks

`Scripts/Docs/site.sh` fails when any of these fails:

- `Scripts/CI/docs.sh` with warnings as errors, for every catalog of the documented commit;
- the quick start compiles and runs against the documented commit and writes its three drawings;
- `swift-math` of the documented commit draws every formula of `Docs/Site/site.json` and every example of the chemistry page, and renders the export sample for every documented export module;
- `Scripts/Docs/check-site.py`: every local link, image, script and stylesheet resolves and stays below `/Swift-Math-Engine/`; every reference in the DocC render JSON resolves in its archive; each module has its route, navigator index and the right base path; the landing page, the DocC header bar and `build-info.json` state the same version and commit, and a release's version equals its tag; the PDFs are byte-identical with `Docs/Papers`; no build-machine path leaks; every https link of the landing page answers (`--external`).

`python3 Scripts/Docs/test_docs_site.py` tests the release decisions (stable, older tag, prerelease, draft, manual rebuild from `main` and from another ref, stale builds), the template and the checker. The workflow runs it first.

## Local preview

```bash
bash Scripts/Docs/site.sh --out /tmp/site               # this checkout, as a preview
python3 Scripts/Docs/serve.py /tmp/site                 # http://localhost:8000/Swift-Math-Engine/
```

A pull request's preview: download the run's artifact, unpack it with `mkdir /tmp/site && tar -xzf docs-site-preview.tar.gz -C /tmp/site`, and serve it the same way.

To build a release exactly as the workflow does, check the tag out next to the repository and pass it as the source:

```bash
git worktree add /tmp/release 1.0.1
bash Scripts/Docs/site.sh --out /tmp/site --source /tmp/release --mode release --tag 1.0.1 \
    --release-url https://github.com/ThorFuchs/Swift-Math-Engine/releases/tag/1.0.1 \
    --release-date 2026-12-18T14:28:30Z
```

A local Linux build without Apple inputs omits `SwiftMathSwiftUI` and uses the Linux renderer API. CI requires the Apple inputs and checks that all nine catalogs are present. `SITE_WORK=/tmp/work` keeps the archives and the quick start's output so that `Scripts/Docs/site.py` can be rerun alone while working on the page.

## Recovery

- **Live site wrong, broken or missing:** Actions → Documentation site → Run workflow on `main`. It rebuilds the newest stable release from its tag.
- **A release run did nothing:** read its notice. An older tag, a prerelease or a draft is skipped on purpose. A new release that was the newest when published but lost a race is published by the run that follows it, or by a manual run.
- **Deploy refused, "no longer the newest stable release" or "tag moved":** another release was published, or the tag was moved, during the build. Run the workflow again from `main`.
- **Deploy refused by the environment:** add the tag rule of step 2 above.
- **Roll back:** the site always shows the newest stable release. To show an older one, that release must become the newest again (delete or turn the newer release into a draft, then run the workflow), or GitHub's Pages settings can unpublish the site.

## Verifying the live site

In a private browser window: open `https://thorfuchs.github.io/Swift-Math-Engine/`, check the version, release date and commit in the hero against the [release](https://github.com/ThorFuchs/Swift-Math-Engine/releases/latest); reload a symbol page such as `/Swift-Math-Engine/SwiftMathNative/documentation/swiftmathnative/formularenderer/`; press `/` on a module page and search for a symbol; open both PDFs from Research once a release contains them. `build-info.json` on the site gives tag and commit.

## Reusing it for another Swift package

The generic parts need no change except the content file and the page:

| Part | Reuse |
| --- | --- |
| `Scripts/CI/docs.sh` | the `DOCS_SOURCE`, `DOCS_HOSTING_BASE` and `DOCS_SOURCE_URL` handling and `modules.txt`; keep each package's module list |
| `Scripts/Docs/resolve-release.py` | as it is: stable-release policy, manual rebuild, recheck |
| `Scripts/Docs/check-site.py`, `serve.py`, `test_docs_site.py` | as they are (the version meta tag name `swift-math-docs:*` can be renamed in both template and checker) |
| `Scripts/Docs/site.sh`, `site.py` | as they are; they read `Docs/Site/site.json` |
| `Docs/Site/` | per package: `site.json` (modules, drawings, a reference page, exports, quick start, papers, articles), `index.html`, styles, identity |
| `.github/workflows/docs-site.yml` | change the module list of the preview and the `paths` filter |

Each repository keeps its own copy; there is no shared action or cross-repository dependency.
