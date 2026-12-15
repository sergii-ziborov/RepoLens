# Weavatrix for iPhone and iPad

<img src="https://weavatrix.com/assets/weavatrix-mark.png" alt="Weavatrix mark" width="64" height="64">

Native iPhone and iPad app for seeing the graph of a Git repository.

Clone a public or private repo onto the device, or import a zip of your own tree. The current `weavatrix-rust` engine is linked into the app and builds the typed evidence graph on the iPhone or iPad: files, packages, symbols, imports, calls, and endpoints. The app draws that graph as a 3D architecture map you can orbit, search, and inspect.

There is no analysis relay. Clone over HTTPS directly from the Git host. Analysis stays on the device. An existing `graph.json` can still be imported, but the app does not need Weavatrix Online to build a graph.

> See the graph. Keep the source.

**Price:** Free. The source is available under the [MIT License](LICENSE).

Source: [github.com/sergii-ziborov/RepoLens](https://github.com/sergii-ziborov/RepoLens) (legacy repository name).

## What it does

- **Sign in** to your GitHub account and list your repositories. Add anyone else's repository from the + button. Private repos use a token kept in the Keychain.
- **Import** a `.zip` of a working tree, or a Weavatrix `{ nodes, links }` / `{ nodes, edges }` graph.
- **Build** the real Weavatrix evidence graph on-device with the linked `weavatrix-rust` engine: repository → packages → files → symbols, plus import and call edges, HTTP endpoints, communities, god nodes, and a module map.
- **See** the graph in SceneKit: glowing nodes, community clusters, bloom, orbit camera, language / community / kind / degree color modes.
- **Inspect** a node, its neighborhood, and a source snippet when the clone is still on disk.
- **Insights** for god nodes, communities, modules, languages, and endpoints.

The on-device builder links the current `weavatrix-rust` crate (language support, including Rust, and no git or network features). Xcode compiles it with `scripts/build_engine.sh` for the device or the simulator. The script uses the sibling `weavatrix-rust` checkout, `WEAVATRIX_RUST_DIR`, or a fresh clone of `github.com/sergii-ziborov/weavatrix-rust`. Rust 1.89 or newer is required.

## Requirements

- iOS / iPadOS 18
- Xcode 16 or newer (the project is generated for Xcode 27 as well)
- [XcodeGen](https://github.com/yonaskolb/XcodeGen)

```sh
brew install xcodegen
cd repolens
xcodegen generate
open RepoLens.xcodeproj
```

Signing uses team `XMS5ZC28UJ`. Change `DEVELOPMENT_TEAM` in `project.yml` if you are building with another Apple ID.

To put a signed build on a plugged-in iPhone or iPad:

```sh
./scripts/install_device.sh
```

## Layout

```
RepoLens/
  App/           SwiftUI shell
  DesignSystem/  void / cyan / magenta palette
  Engine/        scan, extract, resolve, communities, force layout
  Git/           URL parsing, shallow HTTPS clone, ZIP import, GitHub Keychain token
  Persistence/   Application Support library
  Scene/         SceneKit 3D lens
  Features/      Library, Add, Graph, Inspector, Insights, Settings
```

Unit tests cover URL parsing, extraction, Weavatrix JSON, analytics, and layout.

## Privacy

Analysis is local. Network is used only when you search GitHub or download a repository. Tokens live in the Keychain. The app does not send source or graphs to a relay. See [PRIVACY.md](PRIVACY.md).

## License

[MIT License](LICENSE). Weavatrix for iPhone and iPad is free. Third-party notices are in [NOTICE](NOTICE).
