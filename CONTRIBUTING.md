# Contributing

The source code and assets were removed from `main` so that each teammate adds their own files and gets individual commit history. The complete original import is preserved on the `full-import-backup` branch.

## How to add your files

1. Clone the repo: `git clone https://github.com/shubham18-hub/Fashion-Design-App.git`
2. Copy your files into the folder structure at their **exact original paths** (see below). Do not flatten or rename folders.
3. Commit and push from your own GitHub account (check `git config user.name` and `git config user.email` first).
4. `git pull --rebase` before you push so you do not overwrite a teammate's work.

You can take files from the backup branch: `git checkout full-import-backup -- "CanvasStudio/Core/Theme.swift"`

## Layout

```
CanvasStudio/
  App/                 app entry point and tab file
  Core/                models, store, rendering, theme, helpers
  Components/          shared UI components
  Features/            Canvas/, Home/, Inspiration/ screens
  Assets.xcassets/     one folder per image
```

The Xcode project (`CanvasStudio 4.xcodeproj`) uses a folder-synced group, so files you add under `CanvasStudio/` are picked up automatically with no edits to the project file.

## Assets

Every `.imageset` folder needs **both** its `Contents.json` and the PNG it references, for example:

```
Assets.xcassets/flat_dress.imageset/Contents.json
Assets.xcassets/flat_dress.imageset/flat_dress.png
```

A missing `Contents.json` or PNG gives a blank image or a build warning.

## Shared files: one owner each

Some files are used by everything and are easy to overwrite by accident. Agree on **one owner** for each of these, and everyone else requests changes through that person:

- `CanvasStudio/Core/Models.swift`
- `CanvasStudio/Core/Rendering.swift`
- the app entry / tab file, `CanvasStudio/App/CanvasStudioApp.swift`

Keep `README.md`, `CHANGELOG.md` and `.gitignore` as they are unless you are updating them on purpose.
