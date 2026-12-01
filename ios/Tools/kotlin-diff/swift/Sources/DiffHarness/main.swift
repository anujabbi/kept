import Foundation
import KeptCore

let dir = CommandLine.arguments[1]
FileManager.default.createFile(atPath: dir + "/swift.txt", contents: nil)
outHandle = FileHandle(forWritingAtPath: dir + "/swift.txt")!

var table: [String: Entry] = [:]
registerAll(&table)
manualSamples()

let data = try! String(contentsOfFile: dir + "/calls.tsv", encoding: .utf8)
for line in data.split(separator: "\n", omittingEmptySubsequences: true) {
    let parts = line.split(separator: "\t", omittingEmptySubsequences: false)
    let storing = parts[0] == "S"
    let rest = Array(storing ? parts.dropFirst(2) : parts.dropFirst(1))
    let id = String(rest[0])
    let toks = Array(rest.dropFirst())
    let key = ([id] + toks.map(String.init)).joined(separator: " ")
    guard let entry = table[id] else { fatalError("no entry for \(id)") }
    entry(toks, key, storing)
}
flushOut()

FileManager.default.createFile(atPath: dir + "/swift_manual.txt", contents: nil)
outHandle = FileHandle(forWritingAtPath: dir + "/swift_manual.txt")!
manualScenarios()
flushOut()
