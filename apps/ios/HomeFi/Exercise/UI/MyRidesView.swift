import SwiftUI
import UniformTypeIdentifiers

/// Rides shown before "Show all".
private let firstRides = 5
private let mountainWidth: CGFloat = 72
private let mountainHeight: CGFloat = 44
private let minTarget: CGFloat = 44

/// The `.homefiride` file type (declared in Info.plist by the integrator; until then a dynamic type that
/// still conforms to JSON, so the pickers and the share sheet work).
private let rideFileType = UTType(filenameExtension: SavedRidesStore.fileExtension, conformingTo: .json) ?? .json

/// A ride's text as a file for `fileExporter`.
private struct RideFileDocument: FileDocument {
    static var readableContentTypes: [UTType] { [rideFileType] }
    var text: String

    init(text: String) { self.text = text }

    init(configuration: ReadConfiguration) throws {
        text = String(decoding: configuration.file.regularFileContents ?? Data(), as: UTF8.self)
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: Data(text.utf8))
    }
}

/// What the rider chose to do with one saved ride from its menu.
private enum RideDialog: Identifiable {
    case rename(SavedRideSummary)
    case delete(SavedRideSummary)

    var id: String {
        switch self {
        case .rename(let ride): "rename-" + ride.id
        case .delete(let ride): "delete-" + ride.id
        }
    }
}

private struct ExportItem {
    let name: String
    let text: String
}

/// "My rides" on the Train tab: every ride built so far (the app keeps them by itself, the last few dozen
/// unless kept), favorites first. Riding one again needs no new build and no AI. Export and import use the
/// system pickers (Files, iCloud Drive) and the share sheet.
struct MyRidesView: View {
    @Environment(RideSession.self) private var ride
    @State private var importing = LoadingTask()
    @State private var showAll = false
    @State private var picking = false
    @State private var renaming: SavedRideSummary?
    @State private var newName = ""
    @State private var deleting: SavedRideSummary?
    @State private var saving: ExportItem?
    @State private var sharing: URL?

    var body: some View {
        let rides = ride.rides.list
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(ex("rides_title")).font(.headline)
                    Text(ex("rides_sub")).font(.footnote).foregroundStyle(.secondary)
                }
                Spacer()
                Button {
                    picking = true
                } label: {
                    HStack(spacing: 6) {
                        if importing.active { ProgressView().controlSize(.small) } else { Image(systemName: "square.and.arrow.down") }
                        Text(ex("rides_import"))
                    }
                    .frame(minHeight: minTarget)
                }
                .disabled(importing.active)
            }
            if rides.isEmpty {
                Text(ex("rides_empty")).font(.callout).foregroundStyle(.secondary).padding(.vertical, 8)
            }
            ForEach(showAll ? rides : Array(rides.prefix(firstRides)), id: \.id) { summary in
                RideCard(
                    summary: summary, loading: ride.loadingRide == summary.id,
                    onRide: { Haptics.selection(); ride.rideAgain(id: summary.id) },
                    onFavorite: { Haptics.selection(); ride.rides.setFavorite(id: summary.id, favorite: !summary.favorite) },
                    onKeep: { Task { await ride.rides.keep(id: summary.id) } },
                    onRename: { newName = summary.name; renaming = summary },
                    onDelete: { deleting = summary },
                    onSaveAs: { Task { await export(summary) { saving = $0 } } },
                    onShare: { Task { await export(summary) { sharing = temporaryFile($0) } } },
                )
            }
            if rides.count > firstRides {
                Button(showAll ? ex("rides_less") : ex("rides_all", rides.count)) { showAll.toggle() }
                    .frame(maxWidth: .infinity, minHeight: minTarget)
            }
        }
        .padding(.horizontal, 16)
        .onAppear { ride.rides.refresh() }
        .onDisappear { importing.cancel() }
        .fileImporter(isPresented: $picking, allowedContentTypes: [rideFileType, .json, .plainText]) { result in
            guard case .success(let url) = result else { return }
            importing.run { await importRide(url) }
        }
        .fileExporter(
            isPresented: Binding(get: { saving != nil }, set: { if !$0 { saving = nil } }),
            document: RideFileDocument(text: saving?.text ?? ""), contentType: rideFileType,
            defaultFilename: saving?.name ?? "ride",
        ) { _ in saving = nil }
        .sheet(isPresented: Binding(get: { sharing != nil }, set: { if !$0 { sharing = nil } })) {
            if let sharing { ShareSheet(items: [sharing]).presentationDetents([.medium, .large]) }
        }
        .alert(ex("rides_rename"), isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } })) {
            TextField(ex("rides_rename"), text: $newName)
            Button(ex("rides_save")) {
                if let target = renaming { Task { await ride.rides.rename(id: target.id, name: newName) } }
                renaming = nil
            }
            Button(ex("ex_cancel"), role: .cancel) { renaming = nil }
        }
        .alert(ex("rides_delete_title"), isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } })) {
            Button(ex("xfer_delete"), role: .destructive) {
                if let target = deleting { ride.rides.delete(id: target.id) }
                deleting = nil
            }
            Button(ex("ex_cancel"), role: .cancel) { deleting = nil }
        } message: {
            Text(ex("rides_delete_text", deleting?.name ?? ""))
        }
    }

    /// Reads a picked ride file (a security-scoped URL) and adds it; the store says what happened.
    private func importRide(_ url: URL) async {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        let text = await Task.detached(priority: .userInitiated) { try? String(contentsOf: url, encoding: .utf8) }.value
        guard let text else { return }
        await ride.rides.import(text: text)
    }

    private func export(_ summary: SavedRideSummary, then use: (ExportItem) -> Void) async {
        guard let text = await ride.rides.export(id: summary.id) else { return }
        use(ExportItem(name: Self.fileName(summary.name), text: text))
    }

    /// The ride's text in a temporary file, for the share sheet.
    private func temporaryFile(_ item: ExportItem) -> URL? {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(item.name + "." + SavedRidesStore.fileExtension)
        do {
            try Data(item.text.utf8).write(to: url, options: .atomic)
            return url
        } catch {
            return nil
        }
    }

    /// A ride's name as a file name: no separators or characters a file system refuses.
    private static func fileName(_ name: String) -> String {
        let refused = CharacterSet(charactersIn: "/\\:*?\"<>|").union(.controlCharacters)
        let clean = name.components(separatedBy: refused).joined(separator: " ").trimmingCharacters(in: .whitespaces)
        return clean.isEmpty ? "ride" : String(clean.prefix(80))
    }
}

private struct RideCard: View {
    let summary: SavedRideSummary
    let loading: Bool
    let onRide: () -> Void
    let onFavorite: () -> Void
    let onKeep: () -> Void
    let onRename: () -> Void
    let onDelete: () -> Void
    let onSaveAs: () -> Void
    let onShare: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 12) {
                MountainProfile(profile: summary.profile)
                    .frame(width: mountainWidth, height: mountainHeight)
                VStack(alignment: .leading, spacing: 2) {
                    Text(summary.name).font(.subheadline.weight(.semibold)).lineLimit(2)
                    Text(summary.line).font(.footnote).foregroundStyle(.secondary).lineLimit(2)
                    HStack(spacing: 8) {
                        if summary.timesRidden > 0 {
                            Text(exPlural("rides_times", Int(summary.timesRidden))).font(.caption2).foregroundStyle(.secondary)
                        }
                        if summary.auto { Text(ex("rides_auto")).font(.caption2).foregroundStyle(.tint) }
                    }
                }
                Spacer(minLength: 0)
                Button(action: onFavorite) {
                    Image(systemName: summary.favorite ? "star.fill" : "star")
                        .foregroundStyle(summary.favorite ? Color.accentColor : .secondary)
                        .frame(width: minTarget, height: minTarget)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(summary.favorite ? ex("rides_unfavorite") : ex("rides_favorite"))
            }
            HStack {
                Button(action: onRide) {
                    HStack(spacing: 6) {
                        if loading { ProgressView().controlSize(.small) } else { Image(systemName: "play.fill") }
                        Text(ex("rides_again"))
                    }
                    .frame(minHeight: minTarget)
                }
                .buttonStyle(.bordered)
                .disabled(loading)
                Spacer()
                Menu {
                    if summary.auto { Button(ex("rides_keep"), systemImage: "pin", action: onKeep) }
                    Button(ex("rides_rename"), systemImage: "pencil", action: onRename)
                    Button(ex("rides_save_file"), systemImage: "square.and.arrow.down", action: onSaveAs)
                    Button(ex("rides_share"), systemImage: "square.and.arrow.up", action: onShare)
                    Button(ex("xfer_delete"), systemImage: "trash", role: .destructive, action: onDelete)
                } label: {
                    Image(systemName: "ellipsis").frame(width: minTarget, height: minTarget)
                }
                .accessibilityLabel(ex("rides_more"))
            }
            // the ride's songs on the phone, to ride it with no internet ("Ready offline" once they all are)
            RideOfflineButton(key: summary.id, name: summary.name, songs: summary.songSources)
        }
        .padding(12)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14))
    }
}

/// The system share sheet for a file.
private struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}
