import SwiftUI
import AppKit

/// Read the same bundled Markdown as the repository, without a web view or a login.
struct GuideView: View {
    let language: AppLanguage
    let done: () -> Void
    let switchLanguage: () -> Void
    private let blocks: [Block]

    private enum Block {
        case heading(Int, String)
        case body(AttributedString)
        case code(String)
    }

    init(language: AppLanguage, done: @escaping () -> Void, switchLanguage: @escaping () -> Void) {
        self.language = language
        self.done = done
        self.switchLanguage = switchLanguage
        var result: [Block] = []
        let name = language.pick("SETUP.zh-CN", "SETUP")
        if let path = Bundle.main.url(forResource: name, withExtension: "md"),
           let text = try? String(contentsOf: path, encoding: .utf8) {
            var code: [String]? = nil
            for line in text.components(separatedBy: .newlines) {
                if line.hasPrefix("```") {
                    if let contents = code {
                        result.append(.code(contents.joined(separator: "\n")))
                        code = nil
                    } else { code = [] }
                } else if code != nil {
                    code?.append(line)
                } else if line.hasPrefix("#") {
                    let level = line.prefix(while: { $0 == "#" }).count
                    result.append(.heading(level, String(line.dropFirst(level)).trimmingCharacters(in: .whitespaces)))
                } else if !line.isEmpty {
                    let content = line.hasPrefix("- ") ? "• " + String(line.dropFirst(2)) : line
                    let rich = try? AttributedString(markdown: content,
                        options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace))
                    result.append(.body(rich ?? AttributedString(content)))
                }
            }
        }
        blocks = result
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Button(language.pick("English", "简体中文"), action: switchLanguage).buttonStyle(.link)
                Spacer()
                Button(language.pick("完成", "Done"), action: done)
                    .keyboardShortcut(.cancelAction)
            }
            .padding(.horizontal, 24).padding(.vertical, 9)
            Divider()
            guideText
        }
        .frame(minWidth: 440, idealWidth: 560, minHeight: 340, idealHeight: 570)
    }

    private var guideText: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 11) {
                if blocks.isEmpty {
                    Text(language.pick("请查看仓库中的接入教程。", "See the setup guide in the repository."))
                }
                ForEach(blocks.indices, id: \.self) { i in
                    switch blocks[i] {
                    case let .heading(level, title):
                        if level == 2 { Divider().padding(.top, 10) }
                        Text(title)
                            .font(.system(size: level == 1 ? 24 : level == 2 ? 18 : 14, weight: .semibold))
                    case .body(let text):
                        Text(text).font(.system(size: 13)).lineSpacing(3)
                            .fixedSize(horizontal: false, vertical: true)
                    case .code(let text):
                        CodeSnippet(text: text, language: language)
                    }
                }
            }
            .textSelection(.enabled)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(26)
        }
        .id(language)
    }
}

private struct CodeSnippet: View {
    let text: String
    let language: AppLanguage
    @State private var copied = false

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Text(text).font(.system(size: 12, design: .monospaced))
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            Button {
                NSPasteboard.general.clearContents()
                copied = NSPasteboard.general.setString(text, forType: .string)
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.4) { copied = false }
            } label: {
                Image(systemName: copied ? "checkmark" : "doc.on.doc").frame(width: 16, height: 16)
            }
            .buttonStyle(.borderless)
            .help(language.pick("复制命令", "Copy command"))
            .accessibilityLabel(language.pick("复制命令", "Copy command"))
        }
        .padding(11)
        .background(RoundedRectangle(cornerRadius: 8).fill(Color.primary.opacity(0.06)))
    }
}
