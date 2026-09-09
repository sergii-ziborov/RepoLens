# Privacy Policy — RepoLens

Last updated: 9 September 2026

RepoLens analyzes Git repositories on your iPhone or iPad. It does not run an account system and does not upload source code to a RepoLens server.

## Data the app stores on the device

- Cloned or imported repository files, under the app’s Application Support directory.
- Derived graphs (`graph.json`) next to those files.
- An optional Git personal access token, in the Keychain on this device.

Deleting a library item deletes its local clone and graph. Uninstalling the app deletes the rest.

## Network

RepoLens talks to the network only when you ask it to:

- Search public GitHub repositories.
- Download a repository archive from GitHub, GitLab, Bitbucket, Codeberg, or a URL you paste.
- Open the Weavatrix website from Settings.

If you save a token, it is sent only as an `Authorization` header to the Git host you are cloning or searching. It is never sent to a RepoLens backend — there isn’t one.

## Analytics and tracking

RepoLens does not include third-party analytics, advertising, or crash-reporting SDKs. It does not track you across apps or websites.

## Contact

Use the support address in [SUPPORT.md](SUPPORT.md).
