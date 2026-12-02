import Foundation
import KeptCore

let US: Character = "\u{001F}"
let RS: Character = "\u{001E}"
let zoneNames = ["Europe/London", "America/Los_Angeles", "Asia/Kolkata", "UTC", "Pacific/Auckland", "America/St_Johns", "Australia/Lord_Howe"]
let zones: [TimeZone] = zoneNames.map { TimeZone(identifier: $0)! }

var outHandle: FileHandle!
var outBuffer = Data()

func write(_ line: String) {
    outBuffer.append(contentsOf: line.utf8)
    outBuffer.append(0x0A)
    if outBuffer.count > 1 << 20 { outHandle.write(outBuffer); outBuffer.removeAll(keepingCapacity: true) }
}

func flushOut() { outHandle.write(outBuffer); outBuffer.removeAll() }

func emit(_ key: String, _ value: Any) { write(key + "\t=> " + canon(value)) }

func quote(_ s: String) -> String {
    var out = "\""
    for u in s.unicodeScalars {
        if u == "\"" { out += "\\\"" }
        else if u == "\\" { out += "\\\\" }
        else if (0x20...0x7E).contains(u.value) { out.unicodeScalars.append(u) }
        else { out += "\\u{" + String(u.value, radix: 16, uppercase: true) + "}" }
    }
    return out + "\""
}

func unquote(_ t: Substring) -> String {
    precondition(t.count >= 2 && t.first == "\"" && t.last == "\"", "not quoted: \(t)")
    let u = Array(t.unicodeScalars)
    var out = String.UnicodeScalarView()
    var i = 1
    while i < u.count - 1 {
        if u[i] == "\\" {
            if u[i + 1] == "u" {
                var j = i + 3
                var hex = ""
                while u[j] != "}" { hex.unicodeScalars.append(u[j]); j += 1 }
                out.append(Unicode.Scalar(UInt32(hex, radix: 16)!)!)
                i = j + 1
            } else { out.append(u[i + 1]); i += 2 }
        } else { out.append(u[i]); i += 1 }
    }
    return String(out)
}

func typeName(_ x: Any) -> String { String(describing: type(of: x)) }

func canon(_ x: Any) -> String {
    switch x {
    case let v as Bool: return v ? "true" : "false"
    case let v as Int: return String(v)
    case let v as UInt32: return String(v)
    case let v as Double: return "~\(v)"
    case let v as Float: return "~\(Double(v))"
    case let v as String: return quote(v)
    case let v as Character: return quote(String(v))
    case let v as LocalDate: return "D\(v.description)"
    case let v as Instant: return "I\(v.epochMilli)"
    default: break
    }
    let m = Mirror(reflecting: x)
    switch m.displayStyle {
    case .optional:
        return m.children.first.map { canon($0.value) } ?? "nil"
    case .collection:
        return "[" + m.children.map { canon($0.value) }.joined(separator: ", ") + "]"
    case .set:
        return "{" + m.children.map { canon($0.value) }.sorted().joined(separator: ", ") + "}"
    case .dictionary:
        return "{" + m.children.map { child -> String in
            let kv = Mirror(reflecting: child.value).children.map { canon($0.value) }
            return kv[0] + ": " + kv[1]
        }.sorted().joined(separator: ", ") + "}"
    case .tuple:
        return "(" + m.children.map { canon($0.value) }.joined(separator: ", ") + ")"
    case .struct:
        return typeName(x) + "(" + m.children.map { "\($0.label ?? "_")=\(canon($0.value))" }.joined(separator: ", ") + ")"
    case .enum:
        guard let child = m.children.first, let label = child.label else { return String(describing: x) }
        let name = label.prefix(1).uppercased() + label.dropFirst()
        let payload = Mirror(reflecting: child.value)
        if payload.displayStyle == .struct && typeName(child.value) == name { return canon(child.value) }
        if payload.displayStyle == .tuple {
            return name + "(" + payload.children.map { "\($0.label ?? "_")=\(canon($0.value))" }.joined(separator: ", ") + ")"
        }
        return name + "(_=" + canon(child.value) + ")"
    default:
        return "?" + String(describing: x)
    }
}

func tInt(_ t: Substring) -> Int { Int(t)! }
func tBool(_ t: Substring) -> Bool { t == "true" }
func tDouble(_ t: Substring) -> Double { Double(t)! }
func tStr(_ t: Substring) -> String { unquote(t) }
func tOpt<T>(_ t: Substring, _ f: (Substring) -> T) -> T? { t == "nil" ? nil : f(t) }
func tList<T>(_ t: Substring, _ f: (Substring) -> T) -> [T] {
    t.isEmpty ? [] : t.split(separator: US, omittingEmptySubsequences: false).map(f)
}
func tMap<K: Hashable, V>(_ t: Substring, _ kf: (Substring) -> K, _ vf: (Substring) -> V) -> [K: V] {
    var out: [K: V] = [:]
    if t.isEmpty { return out }
    for entry in t.split(separator: US, omittingEmptySubsequences: false) {
        let kv = entry.split(separator: RS, omittingEmptySubsequences: false)
        out[kf(kv[0])] = vf(kv[1])
    }
    return out
}
func tEnum<E: CaseIterable>(_ t: Substring, _: E.Type) -> E { Array(E.allCases)[tInt(t)] }
func tZone(_ t: Substring) -> TimeZone { zones[tInt(t)] }
func tDateTime(_ t: Substring) -> LocalDateTime {
    let p = t.split(separator: ":")
    let m = tInt(p[1])
    return LocalDate.ofEpochDay(tInt(p[0])).atTime(m / 60, m % 60)
}

typealias Entry = (_ a: [Substring], _ key: String, _ storing: Bool) -> Void
