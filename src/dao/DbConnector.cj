package cdrive.dao

import std.database.sql.*
import std.collection.*
import std.time.*
import cangjie_tpc::opengauss.driver.*

public class DbConnector {
    private let url: String

    public init(url: String) {
        this.url = url
    }

    public func getConnection(): Connection {
        for (attempt in 0..10) {
            try {
                let driver = DriverManager.getDriver("opengauss").getOrThrow()
                return driver.open(url, []).connect()
            } catch (ex: Exception) {
                if (attempt == 9) {
                    throw ex
                }
                sleep(Duration.second)
            }
        }
        throw Exception("Failed to connect to database")
    }

    public func ensureSchema(): Unit {
        if (!tableExists("files")) {
            execute(
                "CREATE TABLE files ("
                + "id SERIAL PRIMARY KEY, "
                + "name VARCHAR(500) NOT NULL, "
                + "path VARCHAR(1000) NOT NULL, "
                + "s3_key VARCHAR(1000) NOT NULL UNIQUE, "
                + "size BIGINT DEFAULT 0, "
                + "content_type VARCHAR(200) DEFAULT 'application/octet-stream', "
                + "is_directory BOOLEAN DEFAULT FALSE, "
                + "parent_path VARCHAR(1000) DEFAULT '/', "
                + "etag VARCHAR(200), "
                + "created_at TIMESTAMP DEFAULT NOW(), "
                + "updated_at TIMESTAMP DEFAULT NOW()"
                + ")",
                []
            )
        }

        if (!indexExists("idx_files_path")) {
            execute("CREATE INDEX idx_files_path ON files(path)", [])
        }
        if (!indexExists("idx_files_parent_path")) {
            execute("CREATE INDEX idx_files_parent_path ON files(parent_path)", [])
        }
        if (!indexExists("idx_files_s3_key")) {
            execute("CREATE INDEX idx_files_s3_key ON files(s3_key)", [])
        }

        if (queryFirstValue("SELECT id::text FROM files WHERE s3_key = '/'", []).size == 0) {
            execute(
                "INSERT INTO files (name, path, s3_key, is_directory, parent_path) VALUES ('/', '/', '/', TRUE, '')",
                []
            )
        }
    }

    private func tableExists(name: String): Bool {
        return queryFirstValue(
            "SELECT table_name FROM information_schema.tables WHERE table_schema = current_schema() AND table_name = ?",
            [name]
        ).size > 0
    }

    private func indexExists(name: String): Bool {
        return queryFirstValue(
            "SELECT indexname FROM pg_indexes WHERE schemaname = current_schema() AND indexname = ?",
            [name]
        ).size > 0
    }

    public func queryToJson(
        sqlStr: String,
        params: Array<Any>,
        columns: Array<String>
    ): String {
        let conn = getConnection()
        try {
            let stmt = conn.prepareStatement(sqlStr)
            try {
                for (i in 0..params.size) {
                    stmt.set(i, params[i])
                }
                let rs = stmt.query()
                let sb = StringBuilder()
                sb.append("[")
                var first = true
                while (rs.next()) {
                    if (!first) { sb.append(",") }
                    first = false
                    sb.append("{")
                    for (j in 0..columns.size) {
                        if (j > 0) { sb.append(",") }
                        sb.append("\"${escapeJson(columns[j])}\":")
                        sb.append("\"${escapeJson(rs.getOrNull<String>(j) ?? "")}\"")
                    }
                    sb.append("}")
                }
                sb.append("]")
                return sb.toString()
            } finally {
                stmt.close()
            }
        } finally {
            conn.close()
        }
    }

    public func queryFirstValue(sqlStr: String, params: Array<Any>): String {
        let conn = getConnection()
        try {
            let stmt = conn.prepareStatement(sqlStr)
            try {
                for (i in 0..params.size) {
                    stmt.set(i, params[i])
                }
                let rs = stmt.query()
                if (rs.next()) {
                    return rs.getOrNull<String>(0) ?? ""
                }
                return ""
            } finally {
                stmt.close()
            }
        } finally {
            conn.close()
        }
    }

    public func execute(sqlStr: String, params: Array<Any>): Int64 {
        let conn = getConnection()
        try {
            let stmt = conn.prepareStatement(sqlStr)
            try {
                for (i in 0..params.size) {
                    stmt.set(i, params[i])
                }
                return stmt.update().rowCount
            } finally {
                stmt.close()
            }
        } finally {
            conn.close()
        }
    }
}
