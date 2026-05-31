package cdrive.service

import std.fs.*
import std.io.*
import std.collection.*
import std.env.*

// Seed the cloud drive with project source files
public func seedProjectFiles(fileSvc: FileService): Unit {
    println("  Seeding project source files...")
    let projectRoot = canonicalize(getWorkingDirectory()).join("src")
    fileSvc.createDirectory("/", "project-source")
    fileSvc.pruneProjectSourceToSrcOnly()
    fileSvc.createDirectory("/project-source", "src")
    if (fileSvc.listFiles("/project-source/src") != "[]") {
        println("  Project source src already seeded, skipping")
        return
    }
    let count = seedDirectory(fileSvc, projectRoot, "/project-source/src")
    println("  Seeded ${count} src files")
}

func seedDirectory(fileSvc: FileService, dirPath: Path, cloudParent: String): Int64 {
    var count: Int64 = 0
    let entries = Directory.readFrom(dirPath)

    for (entry in entries) {
        let childPath = entry.path
        let relativePath = normalizePath(canonicalize(childPath).toString())
        if (shouldSkipPath(relativePath)) {
            continue
        }

        if (entry.isDirectory()) {
            fileSvc.createDirectory(cloudParent, entry.name)
            count += seedDirectory(fileSvc, childPath, "${cloudParent}/${entry.name}")
            continue
        }

        if (!shouldSeedFile(entry)) {
            continue
        }

        try {
            let data = File.readFrom(childPath)
            if (data.size == 0 || data.size > 5 * 1024 * 1024) {
                continue
            }
            let contentType = guessContentType(entry.name)
            fileSvc.uploadFile(cloudParent, entry.name, data, contentType)
            count += 1
        } catch (_: Exception) {
        }
    }

    return count
}

func shouldSkipPath(path: String): Bool {
    let normalized = normalizePath(path)
    return containsPathSegment(normalized, "/.git/")
        || containsPathSegment(normalized, "/target/")
        || containsPathSegment(normalized, "/node_modules/")
        || containsPathSegment(normalized, "/.idea/")
        || containsPathSegment(normalized, "/.vscode/")
        || containsPathSegment(normalized, "/data/")
        || containsPathSegment(normalized, "/cangjie-docs-")
}

func shouldSeedFile(info: FileInfo): Bool {
    if (!info.isRegular()) {
        return false
    }

    let name = info.name
    if (name == "LICENSE" || name == ".gitignore") {
        return true
    }

    let ext = getExtension(name)
    return ext == "cj" || ext == "toml" || ext == "sql" || ext == "sh"
        || ext == "md" || ext == "html" || ext == "css" || ext == "js"
        || ext == "json" || ext == "yml" || ext == "yaml" || ext == "txt"
        || ext == "xml" || ext == "csv" || ext == "cfg" || ext == "properties"
        || ext == "env" || ext == "go" || ext == "java" || ext == "rs"
        || ext == "c" || ext == "h" || ext == "cpp" || ext == "hpp"
        || ext == "ts" || ext == "tsx" || ext == "jsx"
}

func getExtension(name: String): String {
    let bytes = name.toArray()
    var lastDot: Int64 = -1
    for (i in 0..bytes.size) {
        if (bytes[i] == 46) { lastDot = i }
    }
    if (lastDot < 0 || lastDot == bytes.size - 1) { return "" }
    return String.fromUtf8(bytes[(lastDot + 1)..bytes.size])
}

func normalizePath(path: String): String {
    let bytes = path.toArray()
    let sb = StringBuilder()

    if (bytes.size == 0 || bytes[0] != 47) {
        sb.append("/")
    }

    for (b in bytes) {
        if (b == 92) {
            sb.append("/")
        } else {
            sb.append(String.fromUtf8([b]))
        }
    }

    let normalized = sb.toString()
    if (normalized.size == 0) {
        return "/"
    }
    if (normalized[normalized.size - 1] != 47) {
        return normalized + "/"
    }
    return normalized
}

func containsPathSegment(path: String, segment: String): Bool {
    return path.contains(segment)
}

func guessContentType(name: String): String {
    let ext = getExtension(name)
    if (ext == "cj") { return "text/plain; charset=utf-8" }
    if (ext == "toml") { return "text/plain; charset=utf-8" }
    if (ext == "md") { return "text/markdown; charset=utf-8" }
    if (ext == "html") { return "text/html; charset=utf-8" }
    if (ext == "css") { return "text/css; charset=utf-8" }
    if (ext == "js") { return "application/javascript; charset=utf-8" }
    if (ext == "json") { return "application/json; charset=utf-8" }
    if (ext == "sql") { return "text/sql; charset=utf-8" }
    if (ext == "sh") { return "text/x-shellscript; charset=utf-8" }
    if (ext == "yml" || ext == "yaml") { return "text/yaml; charset=utf-8" }
    if (ext == "txt") { return "text/plain; charset=utf-8" }
    if (ext == "xml") { return "application/xml; charset=utf-8" }
    if (ext == "png") { return "image/png" }
    if (ext == "jpg" || ext == "jpeg") { return "image/jpeg" }
    if (ext == "gif") { return "image/gif" }
    if (ext == "svg") { return "image/svg+xml" }
    if (ext == "pdf") { return "application/pdf" }
    if (ext == "zip") { return "application/zip" }
    return "application/octet-stream"
}
