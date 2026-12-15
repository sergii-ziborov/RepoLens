# Weavatrix for iPhone and iPad

<img src="https://weavatrix.com/assets/weavatrix-mark.png" alt="Weavatrix" width="64" height="64">

Native iPhone and iPad app for seeing the graph of a Git repository.

Clone a public or private repo onto the device, import a zip of your own tree, or open a `graph.json` written by [Weavatrix Online](https://app.weavatrix.com). Weavatrix walks the files on-device, builds a typed evidence graph (files, packages, symbols, imports, calls, endpoints), and draws it as a 3D architecture map you can orbit, search, and inspect.

There is no analysis server. Source never leaves the device unless you choose to clone from a Git host.

> See the graph. Keep the source.

**Price:** $3.99 one-time on the App Store, no subscription. This repository is public for review; it is **not** MIT and not free to ship as your own product. See [LICENSE](LICENSE).

Source: [github.com/sergii-ziborov/RepoLens](https://github.com/sergii-ziborov/RepoLens) (legacy repository name).

## What it does

- **Clone** GitHub, GitLab, Bitbucket, and Codeberg repositories as zip archives (private repos with a personal access token in Settings).
- **Import** a `.zip` of a working tree, or a Weavatrix `{ nodes, links }` / `{ nodes, edges }` graph.
- **Build** a Weavatrix-shaped graph on-device: repository → packages → files → symbols, plus import and call edges, HTTP endpoints, communities, god nodes, and a module map.
- **See** the graph in SceneKit: glowing nodes, community clusters, bloom, orbit camera, language / community / kind / degree color modes.
- **Inspect** a node, its neighborhood, and a source snippet when the clone is still on disk.
- **Insights** for god nodes, communities, modules, languages, and endpoints.

The on-device builder is a practical Swift extraction of the Weavatrix graph *shape*. It is not a re-bundle of `weavatrix-rust`. Desktop Weavatrix remains the lossless engine; this app is its mobile map, and it can display a graph that Weavatrix already built.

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
  Git/           URL parse, zip clone, Keychain token
  Persistence/   Application Support library
  Scene/         SceneKit 3D lens
  Features/      Library, Add, Graph, Inspector, Insights, Settings
```

Unit tests cover URL parsing, extraction, Weavatrix JSON, analytics, and layout.

## Privacy

Analysis is local. Network is used only when you search GitHub or download a repository. Tokens live in the Keychain. See [PRIVACY.md](PRIVACY.md).

## License

[Weavatrix Proprietary License](LICENSE) — source-available, not open source. Third-party notices are in [NOTICE](NOTICE).
