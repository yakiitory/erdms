const mysql = require("mysql2/promise");
const fs = require("fs");
const path = require("path");
require("dotenv").config();

/**
 * Database
 * Handles MySQL connection pooling and queries for ERDMS.
 * Reads credentials from environment variables (.env file).
 * Automatically initializes the schema from schema.sql on first run.
 */
class Database {
  constructor() {
    this._pool = null;
    this._transactionConnection = null;
    this._createPool();
  }

  // ------------------------------------------------------------------
  // Schema Initialization
  // ------------------------------------------------------------------

  /**
   * Call this once after constructing the Database instance.
   * Reads schema.sql from the same directory and executes all statements.
   * Safe to re-run; all tables use CREATE TABLE IF NOT EXISTS.
   */
  async initializeSchema() {
    const schemaPath = path.join(__dirname, "schema.sql");

    if (!fs.existsSync(schemaPath)) {
      console.log(`[DB] Schema file not found at ${schemaPath}, skipping initialization.`);
      return false;
    }

    const connection = await this._pool.getConnection();
    try {
      const sql = fs.readFileSync(schemaPath, "utf-8");

      const statements = sql
        .split(";")
        .map((s) => s.trim())
        .filter((s) => s.length > 0 && !s.startsWith("--"));

      console.log(`[DB] Executing ${statements.length} SQL statements from schema.sql...`);

      for (const stmt of statements) {
        await connection.query(stmt);
      }

      console.log("[DB] Schema initialized successfully.");
      return true;
    } catch (err) {
      console.error("[DB ERROR] Failed to initialize schema:", err.message);
      return false;
    } finally {
      connection.release();
    }
  }

  // ------------------------------------------------------------------
  // Connection Pool
  // ------------------------------------------------------------------

  /**
   * Initializes the MySQL2 connection pool from .env credentials.
   *
   * Required .env keys:
   *   DB_HOST, DB_PORT, DB_USER, DB_PASSWORD, DB_NAME
   * Optional:
   *   DB_POOL_SIZE (default: 5)
   */
  _createPool() {
    try {
      this._pool = mysql.createPool({
        host:              process.env.DB_HOST,
        port:              parseInt(process.env.DB_PORT) || 3306,
        user:              process.env.DB_USER,
        password:          process.env.DB_PASSWORD,
        database:          process.env.DB_NAME,
        connectionLimit:   parseInt(process.env.DB_POOL_SIZE) || 5,
        waitForConnections: true,
        queueLimit:        0,
      });
      console.log("[DB] Connection pool created successfully.");
    } catch (err) {
      console.error("[DB ERROR] Failed to create connection pool:", err.message);
      throw err;
    }
  }

  // ------------------------------------------------------------------
  // Transaction Support
  // ------------------------------------------------------------------

  /**
   * Starts a transaction by holding a dedicated connection.
   * All execute / fetchOne / fetchAll calls will use this connection
   * until commit() or rollback() is called.
   */
  async beginTransaction() {
    if (this._transactionConnection) {
      console.warn("[DB WARN] Transaction already in progress.");
      return;
    }
    this._transactionConnection = await this._pool.getConnection();
    await this._transactionConnection.beginTransaction();
    console.log("[DB] Transaction started.");
  }

  /**
   * Commits the active transaction and releases the connection back to the pool.
   */
  async commit() {
    if (!this._transactionConnection) {
      console.warn("[DB WARN] Commit called but no transaction is active.");
      return;
    }
    try {
      await this._transactionConnection.commit();
      console.log("[DB] Transaction committed.");
    } finally {
      this._transactionConnection.release();
      this._transactionConnection = null;
    }
  }

  /**
   * Rolls back the active transaction and releases the connection back to the pool.
   */
  async rollback() {
    if (!this._transactionConnection) {
      console.warn("[DB WARN] Rollback called but no transaction is active.");
      return;
    }
    try {
      await this._transactionConnection.rollback();
      console.log("[DB] Transaction rolled back.");
    } finally {
      this._transactionConnection.release();
      this._transactionConnection = null;
    }
  }

  // ------------------------------------------------------------------
  // Query Execution
  // ------------------------------------------------------------------

  /**
   * Executes an INSERT, UPDATE, or DELETE statement.
   *
   * @param {string} query - SQL query with ? placeholders
   * @param {Array}  params - Values to bind
   * @returns {Promise<number|null>}
   *   INSERT  -> insertId
   *   UPDATE/DELETE -> affectedRows
   *   On failure -> null
   */
  async execute(query, params = []) {
    const conn = this._transactionConnection || this._pool;
    try {
      const [result] = await conn.execute(query, params);
      const verb = query.trimStart().toUpperCase();
      if (verb.startsWith("UPDATE") || verb.startsWith("DELETE")) {
        return result.affectedRows;
      }
      return result.insertId;
    } catch (err) {
      console.error("[DB ERROR] execute failed:", err.message);
      return null;
    }
  }

  /**
   * Executes a SELECT and returns the first row as an object, or null.
   *
   * @param {string} query
   * @param {Array}  params
   * @returns {Promise<object|null>}
   */
  async fetchOne(query, params = []) {
    const conn = this._transactionConnection || this._pool;
    try {
      const [rows] = await conn.execute(query, params);
      return rows[0] ?? null;
    } catch (err) {
      console.error("[DB ERROR] fetchOne failed:", err.message);
      return null;
    }
  }

  /**
   * Executes a SELECT and returns all rows as an array of objects.
   *
   * @param {string} query
   * @param {Array}  params
   * @returns {Promise<object[]>}
   */
  async fetchAll(query, params = []) {
    const conn = this._transactionConnection || this._pool;
    try {
      const [rows] = await conn.execute(query, params);
      return rows;
    } catch (err) {
      console.error("[DB ERROR] fetchAll failed:", err.message);
      return [];
    }
  }
}

// Export a single shared instance (singleton)
const db = new Database();
module.exports = db;
