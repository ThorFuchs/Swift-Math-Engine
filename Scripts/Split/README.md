# Repository split

The package moves into a new public repository. This repository becomes the
lab repository and keeps the full history, the research, the specifications,
the coordination records, the milestone records (`Docs/SM*`), their scripts
(`Scripts/SM*`) and the archived milestone workflows
(`Coordination/Archive/Workflows`).

`public-paths.txt` lists what the public repository holds. `export.sh` copies
exactly those paths into an empty directory:

```bash
bash Scripts/Split/export.sh /path/to/empty/directory
```

## What the exported tree must pass

Run in the exported tree, without any lab folder present:

1. `bash Scripts/CI/test.sh`: the whole suite. Test inputs come from
   `Tests/Fixtures`; tests that write evidence write to temporary directories.
2. `bash Tools/Coverage/run.sh`: the MathML coverage gate and golden.
3. `bash Tools/Coverage/freetype.sh`: the native goldens on Linux.
4. `bash Scripts/CI/platform-floor-client.sh`: the downstream client.
5. On macOS, CI also runs the native coverage gate, the KaTeX parity gate,
   the platform floors and the Gallery app.

## Order of the steps

1. The split branch is merged into `main` of this repository.
2. The owner renames this repository (for example to `Swift-Math-Engine-Lab`)
   and makes it private.
3. The owner creates a new, empty public repository under the old name, with
   no README, licence or gitignore, and gives Claude access to it.
4. The exported tree of `main` is pushed to the new repository as its first
   commit, CI runs there, and the release tags start from it.
