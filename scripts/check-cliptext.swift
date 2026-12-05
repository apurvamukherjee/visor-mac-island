// Run from the repo root:
//   swiftc -parse-as-library Visor/models/ClipText.swift scripts/check-cliptext.swift -o /tmp/check-cliptext \
//     && /tmp/check-cliptext

import Foundation

@main
enum CheckClipText {
    static func main() {
        precondition(ClipText.link(in: " https://github.com/a/b/pull/42\n")?.absoluteString == "https://github.com/a/b/pull/42")
        precondition(ClipText.link(in: "see https://example.com") == nil)
        precondition(ClipText.link(in: "file:///etc/hosts") == nil)
        precondition(ClipText.link(in: "hello") == nil)

        precondition(ClipText.looksLikeCode("func main() {\n    print(1)\n}"))
        precondition(ClipText.looksLikeCode("const x = items.map((i) => i.id);"))
        precondition(ClipText.looksLikeCode("if (a[0] == b) { c(); }"))
        precondition(!ClipText.looksLikeCode("Meet at the cafe tomorrow, then call Sam."))
        precondition(!ClipText.looksLikeCode("Shopping list\nmilk\neggs"))

        precondition(ClipText.markdownLink(URL(string: "https://www.example.com/docs/")!) == "[example.com/docs](https://www.example.com/docs/)")
        precondition(ClipText.markdownLink(URL(string: "https://example.com")!) == "[example.com](https://example.com)")
        precondition(ClipText.codeBlock("let a = 1") == "```\nlet a = 1\n```")
        precondition(ClipText.codeBlock("a\n") == "```\na\n```")
        print("clip text checks passed")
    }
}
