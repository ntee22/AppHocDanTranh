import SwiftUI

/// Contents: lessons, with their exercises and songs indented underneath.
struct BookTOCView: View {
    let entries: [BookTOCEntry]
    let currentEntry: BookTOCEntry?
    let lastReadablePage: Int
    let onSelect: (Int) -> Void

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollViewReader { proxy in
                List(entries) { entry in
                    Button {
                        onSelect(entry.page)
                        dismiss()
                    } label: {
                        row(entry)
                    }
                    .listRowBackground(entry == currentEntry ? Color.sageSoft.opacity(0.35) : Color.clear)
                }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
                .background(Color.paper.ignoresSafeArea())
                .onAppear {
                    if let currentEntry { proxy.scrollTo(currentEntry.id, anchor: .center) }
                }
            }
            .navigationTitle(BookText.isEnglish ? "Contents" : "Mục lục")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(BookText.isEnglish ? "Close" : "Đóng", systemImage: "xmark") { dismiss() }
                }
            }
        }
        .tint(Color.woodDark)
    }

    private func row(_ entry: BookTOCEntry) -> some View {
        let isLesson = entry.level == .lesson
        let isLocked = entry.page > lastReadablePage
        return HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text(entry.title)
                .font(isLesson ? .system(.body, design: .serif).weight(.semibold) : .callout)
                .foregroundStyle(isLesson ? Color.inkDark : Color.inkSoft)
                .padding(.leading, isLesson ? 0 : 18)
            Spacer(minLength: 8)
            if isLocked {
                Image(systemName: "lock.fill")
                    .font(.caption2)
                    .foregroundStyle(Color.inkMuted)
                    .accessibilityLabel(BookText.isEnglish ? "Locked" : "Chưa mở khóa")
            }
            Text("\(entry.page)")
                .font(.callout.monospacedDigit())
                .foregroundStyle(Color.inkMuted)
        }
        .contentShape(Rectangle())
    }
}
