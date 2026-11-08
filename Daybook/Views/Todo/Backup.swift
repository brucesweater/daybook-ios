import Observation
import SwiftUI
import UniformTypeIdentifiers

/// The state of exporting and importing a backup, the app's only settings.
@Observable @MainActor
final class BackupFlow {
    var isExporting = false
    var document: BackupDocument?
    var isImporting = false
    /// A valid file waiting for the user to confirm it may replace everything.
    var pendingImport: DaybookContents?
    var showsRejection = false

    /// Reads a picked file. A file that fails validation changes nothing.
    func receive(result: Result<URL, Error>) {
        guard case .success(let url) = result else { return }
        let needsScope = url.startAccessingSecurityScopedResource()
        defer { if needsScope { url.stopAccessingSecurityScopedResource() } }
        do {
            pendingImport = try DaybookFile.decode(Data(contentsOf: url))
        } catch {
            showsRejection = true
        }
    }
}

/// A backup as a document the system's file exporter can write.
struct BackupDocument: FileDocument {
    static let readableContentTypes: [UTType] = [.json]

    let data: Data

    init(data: Data) {
        self.data = data
    }

    init(configuration: ReadConfiguration) throws {
        data = configuration.file.regularFileContents ?? Data()
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}

/// The `…` menu in the To-Do toolbar.
struct BackupMenu: View {
    let flow: BackupFlow

    @Environment(DaybookStore.self) private var store

    var body: some View {
        Menu {
            Button("Export Backup…", systemImage: "square.and.arrow.up") {
                guard let data = try? store.exportData() else { return }
                flow.document = BackupDocument(data: data)
                flow.isExporting = true
            }
            Button("Import Backup…", systemImage: "square.and.arrow.down") {
                flow.isImporting = true
            }
        } label: {
            Label("Backup", systemImage: menuSymbol)
        }
        .accessibilityIdentifier("backupMenu")
    }

    /// iOS 26 draws the glass circle itself.
    private var menuSymbol: String {
        if #available(iOS 26, *) { "ellipsis" } else { "ellipsis.circle" }
    }
}

/// Attaches the file pickers and alerts of a backup to a screen.
struct BackupFlowPresenter: ViewModifier {
    @Bindable var flow: BackupFlow

    @Environment(DaybookStore.self) private var store

    func body(content: Content) -> some View {
        content
            .fileExporter(isPresented: $flow.isExporting,
                          document: flow.document,
                          contentType: .json,
                          defaultFilename: Wording.backupFileName(day: store.today)) { _ in
                flow.document = nil
            }
            .fileImporter(isPresented: $flow.isImporting, allowedContentTypes: [.json]) { result in
                flow.receive(result: result)
            }
            .alert("Import Backup", isPresented: pendingBinding, presenting: flow.pendingImport) { contents in
                Button("Replace", role: .destructive) {
                    withMotion { store.replaceAll(with: contents) }
                    flow.pendingImport = nil
                }
                .accessibilityIdentifier("confirmImport")
                Button("Cancel", role: .cancel) {
                    flow.pendingImport = nil
                }
            } message: { contents in
                Text(Wording.importQuestion(events: contents.events.count, tasks: contents.tasks.count))
            }
            .alert(Wording.invalidBackupMessage, isPresented: $flow.showsRejection) {
                Button("OK", role: .cancel) {}
            }
    }

    private var pendingBinding: Binding<Bool> {
        Binding(get: { flow.pendingImport != nil }, set: { if !$0 { flow.pendingImport = nil } })
    }
}
