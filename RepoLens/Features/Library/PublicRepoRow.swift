import SwiftUI

struct PublicRepoRow: View {
    let repo: RemoteRepo
    var inLibrary: Bool

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            avatar
            VStack(alignment: .leading, spacing: 6) {
                Text("\(repo.owner)/\(repo.name)")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(LensTheme.ink)
                    .lineLimit(1)
                if let description = repo.description, !description.isEmpty {
                    Text(description)
                        .font(.caption)
                        .foregroundStyle(LensTheme.muted)
                        .lineLimit(2)
                }
                meta
                if !repo.topics.isEmpty {
                    Text(repo.topics.prefix(3).map { "#\($0)" }.joined(separator: "  "))
                        .font(.caption2)
                        .foregroundStyle(LensTheme.ice)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 8) {
                if let starText = repo.starText {
                    Label(starText, systemImage: "star.fill")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(LensTheme.gold)
                        .accessibilityLabel("\(repo.stars ?? 0) stars")
                }
                Image(systemName: inLibrary ? "checkmark.circle.fill" : "plus.circle.fill")
                    .font(.title3)
                    .foregroundStyle(inLibrary ? LensTheme.mint : LensTheme.accent)
                    .accessibilityHidden(true)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(LensTheme.elevated, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(LensTheme.stroke.opacity(0.7), lineWidth: 1)
        }
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private var avatar: some View {
        if let avatarURL = repo.avatarURL, let url = URL(string: avatarURL) {
            AsyncImage(url: url) { phase in
                switch phase {
                case .success(let image):
                    image.resizable().scaledToFill()
                default:
                    avatarPlaceholder
                }
            }
            .frame(width: 40, height: 40)
            .clipShape(Circle())
        } else {
            avatarPlaceholder
        }
    }

    private var avatarPlaceholder: some View {
        Circle()
            .fill(LensTheme.surface)
            .frame(width: 40, height: 40)
            .overlay {
                Text(String(repo.owner.prefix(1)).uppercased())
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(LensTheme.accent)
            }
    }

    @ViewBuilder
    private var meta: some View {
        HStack(spacing: 8) {
            if let language = repo.language, !language.isEmpty {
                HStack(spacing: 4) {
                    Circle()
                        .fill(LensTheme.languageColor(language))
                        .frame(width: 7, height: 7)
                    Text(language)
                }
            }
            if let forks = repo.forks, forks > 0 {
                Label(RemoteRepo.formatCount(forks), systemImage: "arrow.triangle.branch")
            }
            if let updatedAt = repo.updatedAt {
                Text(updatedAt, format: .relative(presentation: .named))
            }
            if let license = repo.license, !license.isEmpty {
                Text(license)
            }
            if repo.isPrivate {
                Label("Private", systemImage: "lock.fill")
            }
        }
        .font(.caption2)
        .foregroundStyle(LensTheme.muted)
        .lineLimit(1)
    }
}
