import SwiftUI

/// Renders the design to PNGs and offers them for sharing / saving.
struct ExportSheet: View {
    let design: Design
    @Environment(\.dismiss) private var dismiss
    @State private var urls: [URL]?
    @State private var failed = false

    var body: some View {
        NavigationStack {
            Group {
                if let urls {
                    List {
                        Section {
                            ShareLink("Share All (\(urls.count) images)", items: urls)
                        }
                        Section("Files") {
                            ForEach(urls, id: \.self) { url in
                                ShareLink(item: url) {
                                    Label(url.lastPathComponent, systemImage: "photo")
                                }
                            }
                        }
                    }
                } else if failed {
                    ContentUnavailableView("Export failed", systemImage: "exclamationmark.triangle")
                } else {
                    ProgressView("Rendering…")
                }
            }
            .navigationTitle("Export")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Done") { dismiss() } } }
        }
        .frame(minWidth: 320, minHeight: 360)
        .task {
            await Task.yield()   // let the progress view appear before the heavy render
            do { urls = try Exporter.exportAll(design: design) } catch { failed = true }
        }
    }
}
