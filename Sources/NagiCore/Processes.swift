import Foundation

/// 判定に使うプロセス情報の軽量な写し。
public struct ProcessInfoLite: Equatable {
    public var pid: Int32
    /// 実行ファイルのパス（分かる範囲）。
    public var executablePath: String
    /// 引数を含むコマンドライン。
    public var command: String

    public init(pid: Int32, executablePath: String, command: String) {
        self.pid = pid
        self.executablePath = executablePath
        self.command = command
    }

    public var isGUIApp: Bool {
        executablePath.contains(".app/Contents/MacOS/") || command.contains(".app/Contents/MacOS/")
    }

    public var name: String {
        (executablePath as NSString).lastPathComponent
    }
}

public protocol ProcessProviding {
    func list() -> [ProcessInfoLite]
}

/// `ps -axww -o pid=,args=` の出力を解析する。
public enum PSOutputParser {
    public static func parse(_ output: String) -> [ProcessInfoLite] {
        var result: [ProcessInfoLite] = []
        for rawLine in output.split(whereSeparator: \.isNewline) {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            guard !line.isEmpty else { continue }
            // 先頭トークンが PID。
            guard let space = line.firstIndex(where: { $0 == " " || $0 == "\t" }) else { continue }
            guard let pid = Int32(line[..<space]) else { continue }
            let rest = line[space...].drop(while: { $0 == " " || $0 == "\t" })
            guard !rest.isEmpty else { continue }

            let command = String(rest)
            let executable = firstToken(of: command)
            result.append(ProcessInfoLite(pid: pid, executablePath: executable, command: command))
        }
        return result
    }

    /// コマンドラインの先頭を実行ファイルパスとして取り出す。
    /// ".app/Contents/MacOS/" を含む場合はそこまでをパスとみなす。
    static func firstToken(of command: String) -> String {
        if let range = command.range(of: ".app/Contents/MacOS/") {
            let after = command[range.upperBound...]
            let tail = after.prefix(while: { $0 != " " && $0 != "\t" })
            return String(command[..<range.upperBound] + tail)
        }
        return String(command.prefix(while: { $0 != " " && $0 != "\t" }))
    }
}

/// 実際の `ps` を使うプロバイダ。
public struct PSProcessProvider: ProcessProviding {
    public init() {}

    public func list() -> [ProcessInfoLite] {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/ps")
        process.arguments = ["-axww", "-o", "pid=,args="]
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        do {
            try process.run()
        } catch {
            return []
        }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        guard let output = String(data: data, encoding: .utf8) else { return [] }
        return PSOutputParser.parse(output)
    }
}
