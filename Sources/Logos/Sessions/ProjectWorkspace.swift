/// The file tree, the open files and the preview of one project in one account. They stay while
/// another project is shown (#152).
@MainActor
final class ProjectWorkspace {
    /// A folder or a `.code-workspace` file; `nil` when no project is open.
    let path: String?
    let files: WorkspaceModel
    let preview = PDFLivePreviewModel()

    init(path: String?, persistence: WorkspacePersistence) {
        self.path = path
        files = WorkspaceModel(persistence: persistence)
    }

    func load() async {
        guard let path, files.rootNode == nil, !files.isLoading else { return }
        await files.openWorkspaceAsync(at: path)
    }
}
