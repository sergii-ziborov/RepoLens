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

- Sign in to GitHub and list repositories on that account.
- Search public GitHub repositories.
- Clone Git repositories over HTTPS from GitHub, GitLab, Bitbucket, Codeberg, or another HTTPS Git host. A direct ZIP URL downloads an archive.

Analysis does not use the network. The Weavatrix engine is linked into the app and reads only the files stored on the device.

GitHub credentials are stored in Keychain and used for GitHub API and Git HTTPS requests. The app keeps the local checkout, commit and graph in its own storage.

## Analytics and tracking

RepoLens does not include third-party analytics, advertising, or crash-reporting SDKs. It does not track you across apps or websites.

## Contact

Use the support address in [SUPPORT.md](SUPPORT.md).
