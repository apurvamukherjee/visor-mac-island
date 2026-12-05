// Run from the repo root:
//   swiftc -parse-as-library Visor/models/ShellBlock.swift scripts/check-shell-block.swift -o /tmp/check-shell-block \
//     && /tmp/check-shell-block
//
// ShellBlock rewrites someone's ~/.zshrc, so adding, changing and removing
// Visor's block must leave every other line exactly as it was.

import Foundation

@main
enum CheckShellBlock {
    static func main() {
        let theirs = "export EDITOR=vim\nalias ll='ls -l'\n"
        let added = ShellBlock.replacing(in: theirs, with: ["A"])
        precondition(added == theirs + "\n# >>> visor >>>\nA\n# <<< visor <<<\n")
        precondition(ShellBlock.lines(in: added) == ["A"])
        precondition(ShellBlock.outside(added) == theirs)

        // Changing the block rewrites it in place of the old one, never a second copy.
        let changed = ShellBlock.replacing(in: added, with: ["A", "B"])
        precondition(ShellBlock.lines(in: changed) == ["A", "B"])
        precondition(changed.components(separatedBy: ShellBlock.start).count == 2)
        precondition(ShellBlock.replacing(in: changed, with: []) == theirs)

        // Lines the person added after the block survive its removal.
        let later = added + "export LATER=1\n"
        precondition(ShellBlock.replacing(in: later, with: []) == theirs + "export LATER=1\n")

        // A new or empty file, and one without a final newline.
        precondition(ShellBlock.replacing(in: ShellBlock.replacing(in: "", with: ["A"]), with: []).isEmpty)
        precondition(ShellBlock.outside(ShellBlock.replacing(in: "x=1", with: ["A"])) == "x=1\n")

        // A lone start marker with no end isn't Visor's block: leave the file alone.
        let broken = "# >>> visor >>>\nmine\n"
        precondition(ShellBlock.lines(in: broken).isEmpty && ShellBlock.outside(broken) == broken)

        print("check-shell-block: ok")
    }
}
