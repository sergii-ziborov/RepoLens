import Foundation

enum SampleGraph {
    static let itemID = UUID(uuidString: "A1B2C3D4-E5F6-7890-ABCD-EF1234567890")!

    static func make() -> RepoGraph {
        let files: [ScannedFile] = [
            ScannedFile(
                relativePath: "README.md",
                language: .markdown,
                source: """
                # Orbits

                A tiny order service used as the Weavatrix sample graph.

                ## Layout
                cmd, internal, web
                """
            ),
            ScannedFile(
                relativePath: "cmd/server/main.go",
                language: .go,
                source: """
                package main
                import "orbits/internal/httpapi"
                import "orbits/internal/auth"
                func main() {
                    auth.MustKey()
                    httpapi.Listen()
                }
                """
            ),
            ScannedFile(
                relativePath: "internal/httpapi/server.go",
                language: .go,
                source: """
                package httpapi
                import "orbits/internal/auth"
                import "orbits/internal/orders"
                func Listen() {
                    auth.Middleware()
                    orders.Mount()
                }
                func health() {}
                """
            ),
            ScannedFile(
                relativePath: "internal/auth/auth.go",
                language: .go,
                source: """
                package auth
                func MustKey() {}
                func Middleware() {}
                func ParseToken() {}
                """
            ),
            ScannedFile(
                relativePath: "internal/orders/orders.go",
                language: .go,
                source: """
                package orders
                import "orbits/internal/auth"
                func Mount() {
                    auth.ParseToken()
                    List()
                    Create()
                }
                func List() {}
                func Create() {}
                """
            ),
            ScannedFile(
                relativePath: "web/app.ts",
                language: .typescript,
                source: """
                import { api } from "./client";
                export function boot() {
                  api("/api/orders");
                }
                """
            ),
            ScannedFile(
                relativePath: "web/client.ts",
                language: .typescript,
                source: """
                export function api(path: string) {
                  fetch(path);
                }
                export const routes = {
                  orders: "/api/orders",
                  login: "/api/login"
                };
                """
            ),
            ScannedFile(
                relativePath: "web/Login.tsx",
                language: .tsx,
                source: """
                import { api } from "./client";
                export function Login() {
                  api("/api/login");
                }
                """
            )
        ]
        var graph = GraphBuilder.build(name: "orbits-sample", files: files)
        graph.revision = "sample"
        return graph
    }

    static func libraryItem() -> LibraryItem {
        let graph = make()
        return LibraryItem(
            id: itemID,
            name: "orbits-sample",
            owner: "Weavatrix",
            host: "local",
            remoteURL: nil,
            defaultBranch: nil,
            origin: .sample,
            languageHint: "go",
            addedAt: Date(),
            lastOpenedAt: nil,
            nodeCount: graph.stats.nodeCount,
            edgeCount: graph.stats.edgeCount,
            fileCount: graph.stats.fileCount,
            buildMilliseconds: graph.stats.buildMilliseconds,
            revision: "sample",
            notes: "Bundled tour graph so the 3D map is never empty on first launch."
        )
    }
}
