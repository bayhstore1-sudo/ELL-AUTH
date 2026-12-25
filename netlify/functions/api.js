const crypto = require("crypto");
const fs = require("fs");
const path = require("path");

let getStore = null;
let connectLambda = null;
try {
  ({ getStore, connectLambda } = require("@netlify/blobs"));
} catch (_) {
  getStore = null;
  connectLambda = null;
}

const LOCAL_DB_PATH = path.join(process.env.TMPDIR || process.env.TEMP || "/tmp", "ellauth_db.json");

function randomId(len = 10) {
  const chars = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789";
  let out = "";
  const bytes = crypto.randomBytes(len);
  for (let i = 0; i < len; i++) out += chars[bytes[i] % chars.length];
  return out;
}

function randomKey(prefix = "ELL") {
  const seg = () => crypto.randomBytes(2).toString("hex").toUpperCase();
  return `${prefix}-${seg()}-${seg()}-${seg()}`;
}

function defaultState() {
  return {
    apps: [
      {
        id: "app_default_ell",
        name: "ELL",
        ownerid: "EL123",
        secret: "ell_default_secret",
        version: "1.0",
        description: "Default ELL Auth application",
        status: "ACTIVE",
        standing: "Good",
        createdAt: 1700000000
      }
    ],
    licenses: [],
    users: [],
    sessions: [],
    vars: [],
    admins: [],
    adminSessions: []
  };
}

function hashAdminPassword(password) {
  const salt = crypto.randomBytes(16).toString("hex");
  const hash = crypto.scryptSync(String(password), salt, 64).toString("hex");
  return `${salt}:${hash}`;
}

function verifyAdminPassword(password, stored) {
  if (!stored || !stored.includes(":")) return false;
  const [salt, keyHex] = stored.split(":");
  const derived = crypto.scryptSync(String(password), salt, 64);
  const keyBuf = Buffer.from(keyHex, "hex");
  if (derived.length !== keyBuf.length) return false;
  return crypto.timingSafeEqual(derived, keyBuf);
}

let storageMode = "tmp";
let storageError = "";

function parseDurationDays(raw, fallback = 30) {
  if (raw === undefined || raw === null || String(raw).trim() === "") {
    return fallback;
  }
  const num = Number(String(raw).trim());
  if (!Number.isFinite(num) || num < 0) return null;
  return num;
}

function computeExpiry(now, days) {
  if (days === 0) return 0; // Lifetime (matches KeyAuth non-expiring subscription convention)
  return Math.floor(now + days * 86400);
}

function getBlobStore() {
  if (!getStore) return null;
  try {
    // Support both Netlify Lambda runtime (connectLambda / event.blobs / NETLIFY_BLOBS_CONTEXT)
    // and explicit siteID + token env vars if configured. Do NOT pass consistency: "strong"
    // unless uncachedEdgeURL is configured, because Netlify Lambda v1 rejects it.
    const siteID = process.env.NETLIFY_SITE_ID || process.env.SITE_ID;
    const token = process.env.NETLIFY_AUTH_TOKEN || process.env.NETLIFY_TOKEN;
    if (siteID && token) {
      return getStore({ name: "ellauth", siteID, token });
    }
    return getStore("ellauth");
  } catch (err) {
    storageMode = "tmp";
    storageError = err && err.message ? err.message : String(err);
    return null;
  }
}

function isRunningOnNetlify(event) {
  return Boolean(
    process.env.AWS_LAMBDA_FUNCTION_NAME ||
    process.env.NETLIFY_BLOBS_CONTEXT ||
    process.env.NETLIFY ||
    process.env.CONTEXT ||
    (event && event.blobs) ||
    globalThis.netlifyBlobsContext
  );
}

let memState = null;

function normalizeState(data) {
  data.licenses = Array.isArray(data.licenses) ? data.licenses : [];
  data.users = Array.isArray(data.users) ? data.users : [];
  data.sessions = Array.isArray(data.sessions) ? data.sessions : [];
  data.vars = Array.isArray(data.vars) ? data.vars : [];
  data.admins = Array.isArray(data.admins) ? data.admins : [];
  data.adminSessions = Array.isArray(data.adminSessions) ? data.adminSessions : [];
  data.updatedAt = Number(data.updatedAt || 0);
  return data;
}

function pickNewerState(a, b) {
  if (!a) return b;
  if (!b) return a;
  return Number(b.updatedAt || 0) >= Number(a.updatedAt || 0) ? b : a;
}

async function loadState(event) {
  storageError = "";
  const store = getBlobStore();
  if (store) {
    try {
      const data = await store.get("db", { type: "json" });
      storageMode = "blobs";
      if (data && Array.isArray(data.apps)) {
        const blobState = normalizeState(data);
        // Guard against eventual-consistency edge cache returning an older snapshot
        // than what this warm Lambda container just wrote.
        if (memState && Number(memState.updatedAt || 0) > Number(blobState.updatedAt || 0)) {
          return memState;
        }
        memState = blobState;
        return blobState;
      }
      if (memState) return memState;
      const init = normalizeState(defaultState());
      init.updatedAt = Date.now();
      memState = init;
      await store.setJSON("db", init);
      return init;
    } catch (err) {
      storageMode = "tmp";
      storageError = err && err.message ? err.message : String(err);
      console.error("[ELL-AUTH] Netlify Blobs load failed:", storageError);
      if (isRunningOnNetlify(event) && memState) {
        return memState;
      }
    }
  }
  try {
    if (fs.existsSync(LOCAL_DB_PATH)) {
      const data = JSON.parse(fs.readFileSync(LOCAL_DB_PATH, "utf8"));
      if (data && Array.isArray(data.apps)) {
        const localState = normalizeState(data);
        memState = pickNewerState(memState, localState);
        return memState;
      }
    }
  } catch (_) {}
  const init = normalizeState(defaultState());
  init.updatedAt = Date.now();
  await saveState(init);
  return init;
}

async function saveState(state) {
  state.updatedAt = Math.max(Date.now(), Number(state.updatedAt || 0) + 1);
  memState = state;
  const store = getBlobStore();
  if (store) {
    try {
      await store.setJSON("db", state);
      storageMode = "blobs";
      storageError = "";
      return true;
    } catch (err) {
      storageMode = "tmp";
      storageError = err && err.message ? err.message : String(err);
      console.error("[ELL-AUTH] Netlify Blobs save failed:", storageError);
    }
  }
  try {
    fs.writeFileSync(LOCAL_DB_PATH, JSON.stringify(state, null, 2), "utf8");
  } catch (_) {}
  return false;
}

function jsonRes(statusCode, body) {
  return {
    statusCode,
    headers: {
      "Content-Type": "application/json",
      "Cache-Control": "no-store, no-cache, must-revalidate",
      "Access-Control-Allow-Origin": "*",
      "Access-Control-Allow-Headers": "Content-Type, Authorization",
      "Access-Control-Allow-Methods": "GET, POST, OPTIONS"
    },
    body: JSON.stringify(body)
  };
}

function parseBody(event) {
  const headers = event.headers || {};
  const ct = (headers["content-type"] || headers["Content-Type"] || "").toLowerCase();
  const raw = event.isBase64Encoded
    ? Buffer.from(event.body || "", "base64").toString("utf8")
    : (event.body || "");
  if (!raw) return {};
  if (ct.includes("application/json")) {
    try { return JSON.parse(raw); } catch (_) { return {}; }
  }
  const params = new URLSearchParams(raw);
  const obj = {};
  for (const [k, v] of params.entries()) obj[k] = v;
  return obj;
}

exports.handler = async (event) => {
  if (event.httpMethod === "OPTIONS") return jsonRes(204, {});

  if (connectLambda && event && event.blobs) {
    try { connectLambda(event); } catch (err) {
      console.error("[ELL-AUTH] connectLambda failed:", err && err.message ? err.message : err);
    }
  }

  const q = event.queryStringParameters || {};
  const b = parseBody(event);
  const input = { ...q, ...b };

  const state = await loadState(event);
  const now = Math.floor(Date.now() / 1000);

  // Clean expired sessions (> 24h) and admin sessions (> 30d)
  const prevSessionCount = state.sessions.length;
  const prevAdminSessionCount = state.adminSessions.length;
  state.sessions = state.sessions.filter((s) => now - s.createdAt < 86400);
  state.adminSessions = state.adminSessions.filter((s) => now - s.createdAt < 30 * 86400);
  if (state.sessions.length !== prevSessionCount || state.adminSessions.length !== prevAdminSessionCount) {
    await saveState(state);
  }

  // -------------------------------------------------------------------------
  // Admin Dashboard Actions
  // -------------------------------------------------------------------------
  if (input.adminAction) {
    const act = input.adminAction;
    const sanitize = (body) => {
      if (!body || !body.state) return body;
      const { admins, adminSessions, ...publicState } = body.state;
      return {
        ...body,
        state: {
          ...publicState,
          adminCount: Array.isArray(admins) ? admins.length : 0
        }
      };
    };
    const adminRes = (status, body) =>
      jsonRes(status, { ...sanitize(body), storage: storageMode, ...(storageError ? { storageError } : {}) });

    if (act === "admin_register") {
      const username = String(input.username || "").trim();
      const password = String(input.password || input.pass || "");
      if (username.length < 3) {
        return adminRes(400, { success: false, message: "Username minimal 3 karakter" });
      }
      if (password.length < 4) {
        return adminRes(400, { success: false, message: "Password minimal 4 karakter" });
      }
      if (state.admins.some((a) => a.username.toLowerCase() === username.toLowerCase())) {
        return adminRes(400, { success: false, message: "Username sudah terdaftar" });
      }
      const admin = {
        id: "adm_" + randomId(8),
        username,
        passHash: hashAdminPassword(password),
        role: state.admins.length === 0 ? "owner" : "admin",
        createdAt: now,
        lastLogin: now
      };
      const token = crypto.randomBytes(24).toString("hex");
      state.admins.push(admin);
      state.adminSessions.push({
        token,
        adminId: admin.id,
        username: admin.username,
        createdAt: now
      });
      await saveState(state);
      return adminRes(200, {
        success: true,
        message: "Akun berhasil dibuat!",
        token,
        admin: { id: admin.id, username: admin.username, role: admin.role, createdAt: admin.createdAt }
      });
    }

    if (act === "admin_login") {
      const username = String(input.username || "").trim();
      const password = String(input.password || input.pass || "");
      const admin = state.admins.find((a) => a.username.toLowerCase() === username.toLowerCase());
      if (!admin || !verifyAdminPassword(password, admin.passHash)) {
        return adminRes(401, { success: false, message: "Username atau password salah" });
      }
      admin.lastLogin = now;
      const token = crypto.randomBytes(24).toString("hex");
      state.adminSessions.push({
        token,
        adminId: admin.id,
        username: admin.username,
        createdAt: now
      });
      await saveState(state);
      return adminRes(200, {
        success: true,
        message: "Login berhasil!",
        token,
        admin: { id: admin.id, username: admin.username, role: admin.role, createdAt: admin.createdAt, lastLogin: admin.lastLogin }
      });
    }

    if (act === "admin_me") {
      const token = String(input.token || "").trim();
      const sess = state.adminSessions.find((s) => s.token === token);
      if (!sess) return adminRes(401, { success: false, message: "Sesi tidak valid" });
      const admin = state.admins.find((a) => a.id === sess.adminId);
      if (!admin) return adminRes(401, { success: false, message: "Akun tidak ditemukan" });
      return adminRes(200, {
        success: true,
        admin: { id: admin.id, username: admin.username, role: admin.role, createdAt: admin.createdAt, lastLogin: admin.lastLogin }
      });
    }

    if (act === "admin_logout") {
      const token = String(input.token || "").trim();
      if (token) {
        state.adminSessions = state.adminSessions.filter((s) => s.token !== token);
        await saveState(state);
      }
      return adminRes(200, { success: true, message: "Logged out" });
    }

    if (act === "get_state") {
      return adminRes(200, { success: true, state });
    }

    if (act === "create_app") {
      const name = String(input.name || "").trim();
      if (!name) return adminRes(400, { success: false, message: "Application name required" });
      if (state.apps.some((a) => a.name.toLowerCase() === name.toLowerCase())) {
        return adminRes(400, { success: false, message: "Application name already exists" });
      }
      const app = {
        id: "app_" + randomId(8),
        name,
        ownerid: "ELL" + randomId(7),
        secret: crypto.randomBytes(16).toString("hex"),
        version: String(input.version || "1.0"),
        description: String(input.description || "ELL Auth Protected App"),
        status: "ACTIVE",
        standing: "Good",
        createdAt: now
      };
      state.apps.push(app);
      await saveState(state);
      return adminRes(200, { success: true, app, state });
    }

    if (act === "rename_app") {
      const app = state.apps.find((a) => a.id === input.id);
      if (!app) return adminRes(404, { success: false, message: "App not found" });
      app.name = String(input.name || app.name).trim();
      await saveState(state);
      return adminRes(200, { success: true, state });
    }

    if (act === "edit_desc") {
      const app = state.apps.find((a) => a.id === input.id);
      if (!app) return adminRes(404, { success: false, message: "App not found" });
      app.description = String(input.description || "");
      await saveState(state);
      return adminRes(200, { success: true, state });
    }

    if (act === "toggle_pause") {
      const app = state.apps.find((a) => a.id === input.id);
      if (!app) return adminRes(404, { success: false, message: "App not found" });
      app.status = app.status === "ACTIVE" ? "PAUSED" : "ACTIVE";
      await saveState(state);
      return adminRes(200, { success: true, state });
    }

    if (act === "delete_app") {
      state.apps = state.apps.filter((a) => a.id !== input.id);
      state.licenses = state.licenses.filter((l) => l.appId !== input.id);
      state.users = state.users.filter((u) => u.appId !== input.id);
      state.sessions = state.sessions.filter((s) => s.appId !== input.id);
      state.vars = state.vars.filter((v) => v.appId !== input.id);
      await saveState(state);
      return adminRes(200, { success: true, state });
    }

    if (act === "create_license") {
      const countRaw = parseInt(input.count || "1", 10);
      const count = Math.min(50, Math.max(1, Number.isFinite(countRaw) ? countRaw : 1));
      const days = parseDurationDays(input.days, 30);
      if (days === null) {
        return adminRes(400, { success: false, message: "Invalid duration (days must be 0 or higher)" });
      }
      const levelRaw = parseInt(input.level || "1", 10);
      const level = Number.isFinite(levelRaw) && levelRaw >= 1 ? levelRaw : 1;
      const prefix = String(input.prefix || "ELL").toUpperCase().replace(/[^A-Z0-9]/g, "") || "ELL";
      const created = [];
      for (let i = 0; i < count; i++) {
        const lic = {
          id: "lic_" + randomId(8),
          appId: input.appId,
          key: randomKey(prefix),
          days,
          level,
          used: false,
          usedBy: "",
          banned: false,
          createdAt: now,
          expiresAt: 0
        };
        state.licenses.push(lic);
        created.push(lic);
      }
      await saveState(state);
      return adminRes(200, { success: true, created, state });
    }

    if (act === "delete_license") {
      state.licenses = state.licenses.filter((l) => l.id !== input.id);
      await saveState(state);
      return adminRes(200, { success: true, state });
    }

    if (act === "ban_license") {
      const lic = state.licenses.find((l) => l.id === input.id);
      if (lic) lic.banned = !lic.banned;
      await saveState(state);
      return adminRes(200, { success: true, state });
    }

    if (act === "reset_hwid") {
      const u = state.users.find((x) => x.id === input.id);
      if (u) u.hwid = "";
      await saveState(state);
      return adminRes(200, { success: true, state });
    }

    if (act === "toggle_hwid_lock") {
      const u = state.users.find((x) => x.id === input.id);
      if (!u) return adminRes(404, { success: false, message: "User not found" });
      u.lockHwid = u.lockHwid === false ? true : false;
      await saveState(state);
      return adminRes(200, { success: true, user: u, state });
    }

    if (act === "ban_user") {
      const u = state.users.find((x) => x.id === input.id);
      if (u) u.banned = !u.banned;
      await saveState(state);
      return adminRes(200, { success: true, state });
    }

    if (act === "delete_user") {
      const target = state.users.find((u) => u.id === input.id);
      if (!target) {
        return adminRes(404, { success: false, message: "User tidak ditemukan", state });
      }
      state.users = state.users.filter((u) => u.id !== target.id);
      // Kill active client sessions for this deleted user immediately
      state.sessions = state.sessions.filter(
        (s) => !(s.appId === target.appId && s.user === target.username)
      );
      // Also remove matching license key if this user was created via license login,
      // so the deleted key cannot silently auto-recreate a brand new user.
      state.licenses = state.licenses.filter(
        (l) => !(l.appId === target.appId && l.key === target.username)
      );
      await saveState(state);
      return adminRes(200, { success: true, deletedId: target.id, state });
    }

    if (act === "create_user") {
      const username = String(input.username || "").trim();
      const pass = String(input.pass || "");
      const unit = String(input.durationUnit || (input.hours !== undefined && input.days === undefined ? "hour" : "day")).toLowerCase() === "hour" ? "hour" : "day";
      const rawVal = unit === "hour" ? (input.durationValue ?? input.hours) : (input.durationValue ?? input.days);
      if (!username) return adminRes(400, { success: false, message: "Username wajib diisi" });
      if (rawVal === undefined || rawVal === null || String(rawVal).trim() === "") {
        return adminRes(400, { success: false, message: unit === "hour" ? "Isi jumlah jam terlebih dahulu" : "Isi jumlah hari terlebih dahulu" });
      }
      const val = parseDurationDays(rawVal, -1);
      if (val === null || val < 0) {
        return adminRes(400, { success: false, message: `Durasi ${unit === "hour" ? "jam" : "hari"} tidak valid (minimal 0 untuk Lifetime)` });
      }
      if (state.users.some((u) => u.appId === input.appId && u.username.toLowerCase() === username.toLowerCase())) {
        return adminRes(400, { success: false, message: "Username already exists" });
      }
      const lockHwid = input.lockHwid === false || String(input.lockHwid).toLowerCase() === "false" ? false : true;
      const multiplier = unit === "hour" ? 3600 : 86400;
      const expiresAt = val === 0 ? 0 : Math.floor(now + val * multiplier);
      const user = {
        id: "usr_" + randomId(8),
        appId: input.appId,
        username,
        passHash: pass ? crypto.createHash("sha256").update(pass).digest("hex") : "",
        hwid: "",
        lockHwid,
        ip: "N/A",
        durationUnit: unit,
        durationValue: val,
        days: unit === "day" ? val : Number((val / 24).toFixed(2)),
        banned: false,
        createdAt: now,
        lastLogin: 0,
        expiresAt
      };
      state.users.push(user);
      await saveState(state);
      return adminRes(200, { success: true, user, state });
    }

    if (act === "extend_user") {
      const u = state.users.find((x) => x.id === input.id);
      if (!u) return adminRes(404, { success: false, message: "User not found" });
      const days = parseDurationDays(input.days, 30);
      if (days === null || days <= 0) {
        return adminRes(400, { success: false, message: "Invalid extend days" });
      }
      if (u.expiresAt === 0) {
        return adminRes(200, { success: true, message: "User is already Lifetime", state });
      }
      const base = Math.max(now, u.expiresAt || now);
      u.expiresAt = Math.floor(base + days * 86400);
      await saveState(state);
      return adminRes(200, { success: true, user: u, state });
    }

    if (act === "set_user_expiry") {
      const u = state.users.find((x) => x.id === input.id);
      if (!u) return adminRes(404, { success: false, message: "User not found" });
      const unit = String(input.durationUnit || (input.hours !== undefined && input.days === undefined ? "hour" : "day")).toLowerCase() === "hour" ? "hour" : "day";
      const rawVal = unit === "hour" ? (input.durationValue ?? input.hours) : (input.durationValue ?? input.days);
      if (rawVal === undefined || rawVal === null || String(rawVal).trim() === "") {
        return adminRes(400, { success: false, message: unit === "hour" ? "Isi jumlah jam terlebih dahulu" : "Isi jumlah hari terlebih dahulu" });
      }
      const val = parseDurationDays(rawVal, -1);
      if (val === null || val < 0) {
        return adminRes(400, { success: false, message: `Durasi ${unit === "hour" ? "jam" : "hari"} tidak valid` });
      }
      const multiplier = unit === "hour" ? 3600 : 86400;
      u.durationUnit = unit;
      u.durationValue = val;
      u.days = unit === "day" ? val : Number((val / 24).toFixed(2));
      u.expiresAt = val === 0 ? 0 : Math.floor(now + val * multiplier);
      await saveState(state);
      return adminRes(200, { success: true, user: u, state });
    }

    if (act === "kill_session") {
      state.sessions = state.sessions.filter((s) => s.id !== input.id);
      await saveState(state);
      return adminRes(200, { success: true, state });
    }

    if (act === "set_var") {
      const existing = state.vars.find((v) => v.appId === input.appId && v.name === input.name);
      if (existing) existing.value = String(input.value || "");
      else state.vars.push({ id: "var_" + randomId(8), appId: input.appId, name: String(input.name || ""), value: String(input.value || "") });
      await saveState(state);
      return adminRes(200, { success: true, state });
    }

    if (act === "delete_var") {
      state.vars = state.vars.filter((v) => v.id !== input.id);
      await saveState(state);
      return adminRes(200, { success: true, state });
    }

    return adminRes(400, { success: false, message: "Unknown adminAction" });
  }

  // -------------------------------------------------------------------------
  // KeyAuth-Compatible Client API (type=init|license|login|register|check|var|logout)
  // -------------------------------------------------------------------------
  const type = String(input.type || "").toLowerCase();
  const appName = String(input.name || "");
  const ownerid = String(input.ownerid || "");

  const app = state.apps.find((a) => a.name === appName && a.ownerid === ownerid);
  if (!app) {
    return jsonRes(200, { success: false, message: "Application not found or invalid ownerid" });
  }
  if (app.status !== "ACTIVE") {
    return jsonRes(200, { success: false, message: "Application is currently paused" });
  }

  if (type === "init") {
    if (input.ver && input.ver !== app.version) {
      return jsonRes(200, { success: false, message: `Update required (latest v${app.version})` });
    }
    const sid = crypto.randomBytes(16).toString("hex");
    state.sessions.push({
      id: sid,
      appId: app.id,
      user: "guest",
      ip: event.headers["x-nf-client-connection-ip"] || event.headers["client-ip"] || "127.0.0.1",
      validated: false,
      createdAt: now
    });
    await saveState(state);
    return jsonRes(200, {
      success: true,
      message: "Initialized",
      sessionid: sid,
      appinfo: {
        numUsers: String(state.users.filter((u) => u.appId === app.id).length),
        numOnlineUsers: String(state.sessions.filter((s) => s.appId === app.id).length),
        numKeys: String(state.licenses.filter((l) => l.appId === app.id).length),
        version: app.version,
        customerPanelLink: ""
      }
    });
  }

  const sess = state.sessions.find((s) => s.id === input.sessionid && s.appId === app.id);
  if (!sess) {
    return jsonRes(200, { success: false, message: "Session not found or expired" });
  }

  const buildSub = (user, keyName) => {
    const exp = Number(user.expiresAt || 0);
    const sub = {
      subscription: "default",
      expiry: String(exp),
      timeleft: exp === 0 ? 0 : Math.max(0, exp - now)
    };
    if (keyName) sub.key = keyName;
    return [sub];
  };

  if (type === "license") {
    const key = String(input.key || "").trim();
    const hwid = String(input.hwid || "").trim();
    const lic = state.licenses.find((l) => l.appId === app.id && l.key === key);
    if (!lic) return jsonRes(200, { success: false, message: "Invalid license key" });
    if (lic.banned) return jsonRes(200, { success: false, message: "License key is banned" });

    let user = state.users.find((u) => u.appId === app.id && u.username === key);
    if (!user) {
      if (lic.used) {
        return jsonRes(200, { success: false, message: "License already used or user deleted" });
      }
      const exp = computeExpiry(now, Number(lic.days || 0));
      user = {
        id: "usr_" + randomId(8),
        appId: app.id,
        username: key,
        passHash: "",
        hwid,
        ip: sess.ip,
        level: lic.level,
        days: Number(lic.days || 0),
        banned: false,
        createdAt: now,
        lastLogin: now,
        expiresAt: exp
      };
      lic.used = true;
      lic.usedBy = key;
      lic.expiresAt = exp;
      state.users.push(user);
    } else {
      if (user.banned) return jsonRes(200, { success: false, message: "User is banned" });
      if (user.expiresAt > 0 && now > user.expiresAt) return jsonRes(200, { success: false, message: "License expired" });
      if (user.lockHwid !== false) {
        if (user.hwid && hwid && user.hwid !== hwid) return jsonRes(200, { success: false, message: "HWID mismatch" });
        if (!user.hwid && hwid) user.hwid = hwid;
      }
      user.ip = sess.ip;
      user.lastLogin = now;
    }

    sess.validated = true;
    sess.user = user.username;
    await saveState(state);

    return jsonRes(200, {
      success: true,
      message: "Logged in!",
      info: {
        username: user.username,
        subscriptions: buildSub(user, user.username),
        ip: sess.ip,
        hwid: user.hwid,
        createdate: String(user.createdAt),
        lastlogin: String(user.lastLogin)
      }
    });
  }

  if (type === "register") {
    const username = String(input.username || "").trim();
    const pass = String(input.pass || "");
    const key = String(input.key || "").trim();
    const hwid = String(input.hwid || "").trim();

    if (!username || !pass || !key) return jsonRes(200, { success: false, message: "Missing username, password, or license key" });
    if (state.users.some((u) => u.appId === app.id && u.username.toLowerCase() === username.toLowerCase())) {
      return jsonRes(200, { success: false, message: "Username already taken" });
    }
    const lic = state.licenses.find((l) => l.appId === app.id && l.key === key);
    if (!lic || lic.used || lic.banned) return jsonRes(200, { success: false, message: "Invalid or already used license key" });

    const exp = computeExpiry(now, Number(lic.days || 0));
    const user = {
      id: "usr_" + randomId(8),
      appId: app.id,
      username,
      passHash: crypto.createHash("sha256").update(pass).digest("hex"),
      hwid,
      ip: sess.ip,
      level: lic.level,
      days: Number(lic.days || 0),
      banned: false,
      createdAt: now,
      lastLogin: now,
      expiresAt: exp
    };
    lic.used = true;
    lic.usedBy = username;
    lic.expiresAt = exp;
    state.users.push(user);
    sess.validated = true;
    sess.user = username;
    await saveState(state);

    return jsonRes(200, {
      success: true,
      message: "Registered!",
      info: {
        username,
        subscriptions: buildSub(user),
        ip: sess.ip,
        hwid: user.hwid,
        createdate: String(user.createdAt),
        lastlogin: String(user.lastLogin)
      }
    });
  }

  if (type === "login") {
    const username = String(input.username || "").trim();
    const pass = String(input.pass || "");
    const hwid = String(input.hwid || "").trim();
    const passHash = crypto.createHash("sha256").update(pass).digest("hex");

    const user = state.users.find((u) => u.appId === app.id && u.username.toLowerCase() === username.toLowerCase());
    if (!user) return jsonRes(200, { success: false, message: "Invalid username or password" });
    if (user.passHash && user.passHash !== passHash) return jsonRes(200, { success: false, message: "Invalid username or password" });
    if (user.banned) return jsonRes(200, { success: false, message: "User is banned" });
    if (user.expiresAt > 0 && now > user.expiresAt) return jsonRes(200, { success: false, message: "Subscription expired" });
    if (user.lockHwid !== false) {
      if (user.hwid && hwid && user.hwid !== hwid) return jsonRes(200, { success: false, message: "HWID mismatch" });
      if (!user.hwid && hwid) user.hwid = hwid;
    }
    user.ip = sess.ip;
    user.lastLogin = now;
    sess.validated = true;
    sess.user = user.username;
    await saveState(state);

    return jsonRes(200, {
      success: true,
      message: "Logged in!",
      info: {
        username: user.username,
        subscriptions: buildSub(user),
        ip: sess.ip,
        hwid: user.hwid,
        createdate: String(user.createdAt),
        lastlogin: String(user.lastLogin)
      }
    });
  }

  if (type === "check") {
    return jsonRes(200, { success: !!sess.validated, message: sess.validated ? "Session valid" : "Session not authenticated" });
  }

  if (type === "var") {
    if (!sess.validated) return jsonRes(200, { success: false, message: "Not authenticated" });
    const v = state.vars.find((x) => x.appId === app.id && x.name === input.varid);
    if (!v) return jsonRes(200, { success: false, message: "Variable not found" });
    return jsonRes(200, { success: true, message: v.value });
  }

  if (type === "logout") {
    state.sessions = state.sessions.filter((s) => s.id !== sess.id);
    await saveState(state);
    return jsonRes(200, { success: true, message: "Logged out" });
  }

  return jsonRes(200, { success: false, message: "Invalid request type" });
};
