import SwiftUI

struct LensFilterChip: View {
    let title: String
    var selected: Bool
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(selected ? LensTheme.accent : LensTheme.muted)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(selected ? LensTheme.accent.opacity(0.16) : LensTheme.elevated, in: Capsule())
                .overlay {
                    Capsule().stroke(selected ? LensTheme.accent.opacity(0.5) : LensTheme.stroke.opacity(0.7), lineWidth: 1)
                }
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

struct LibrarySearchChrome: View {
    @Binding var request: RepoSearchRequest
    var searching: Bool
    var status: String?
    var statusIsError: Bool
    var focused: FocusState<Bool>.Binding
    var onSubmit: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            field
            filters
            if searching {
                HStack(spacing: 8) {
                    ProgressView()
                        .controlSize(.small)
                    Text("Searching GitHub…")
                        .font(.caption)
                        .foregroundStyle(LensTheme.muted)
                }
            } else if let status {
                Text(status)
                    .font(.caption)
                    .foregroundStyle(statusIsError ? LensTheme.coral : LensTheme.muted)
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .padding(.bottom, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(LensTheme.surface)
    }

    private var field: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(LensTheme.accent)
            TextField("Search repositories", text: $request.text)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.search)
                .focused(focused)
                .onSubmit(onSubmit)
            if !request.text.isEmpty {
                Button {
                    request.text = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(LensTheme.muted)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Clear search")
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .background(LensTheme.void, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(focused.wrappedValue ? LensTheme.accent.opacity(0.7) : LensTheme.stroke.opacity(0.8), lineWidth: 1)
        }
    }

    private var filters: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(RepoSearchSort.allCases) { sort in
                    LensFilterChip(title: sort.title, selected: request.sort == sort) {
                        request.sort = sort
                    }
                }
                railDivider
                ForEach(RepoSearchScope.allCases) { scope in
                    LensFilterChip(title: scope.title, selected: request.scope == scope) {
                        request.scope = scope
                    }
                }
                railDivider
                LensFilterChip(title: "Any lang", selected: request.language == nil) {
                    request.language = nil
                }
                ForEach(RepoSearchRequest.languages, id: \.self) { language in
                    LensFilterChip(title: language, selected: request.language == language) {
                        request.language = request.language == language ? nil : language
                    }
                }
                railDivider
                ForEach(RepoStarFloor.allCases) { floor in
                    LensFilterChip(title: floor.title, selected: request.starFloor == floor) {
                        request.starFloor = floor
                    }
                    .disabled(request.scope == .library)
                    .opacity(request.scope == .library ? 0.35 : 1)
                }
            }
            .padding(.vertical, 2)
        }
    }

    private var railDivider: some View {
        Rectangle()
            .fill(LensTheme.stroke)
            .frame(width: 1, height: 18)
    }
}
