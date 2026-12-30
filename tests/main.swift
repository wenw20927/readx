import Foundation

var checks = 0

func check(_ name: String, _ condition: Bool) {
    guard condition else {
        fputs("FAIL \(name)\n", stderr)
        exit(1)
    }
    checks += 1
}

func run(_ name: String, _ body: () throws -> Void) {
    let start = checks
    do {
        try body()
        print("PASS \(name) (\(checks - start))")
    } catch {
        fputs("FAIL \(name) — \(error.localizedDescription)\n",stderr)
        exit(1)
    }
}

let temp = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
run("Synthetic sidebar", testSidebar)
run("Download checks") { try testDownloads(temp) }
run("Book import and text search") { try testDocuments(temp) }
print("PASS \(checks) checks")
