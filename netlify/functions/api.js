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
    vars: []
  };
}

let storageMode = "tmp";

async function loadState() {
  if (getStore && process.env.NETLIFY) {
    try {
      const store = getStore("ellauth");
      const data = await store.get("db", { type: "json" });
      storageMode = "blobs";
      if (data && Array.isArray(data.apps)) return data;
      const init = defaultState();
      await store.setJSON("db", init);
      return init;
    } catch (_) {
      storageMode = "tmp";
    }
  }
  try {
    if (fs.existsSync(LOCAL_DB_PATH)) {
      return JSON.parse(fs.readFileSync(LOCAL_DB_PATH, "utf8"));
    }
  } catch (_) {}
  const init = defaultState();
  saveState(init);
  return init;
}

async function saveState(state) {
  if (getStore && process.env.NETLIFY) {
    try {
      const store = getStore("ellauth");
      await store.setJSON("db", state);
      return;
    } catch (_) {}
  }
  try {
    fs.writeFileSync(LOCAL_DB_PATH, JSON.stringify(state, null, 2), "utf8");
  } catch (_) {}
}

function jsonRes(statusCode, body) {
  return {
    statusCode,
    headers: {
      "Content-Type": "application/json",
      "Access-Control-Allow-Origin": "*",
      "Access-Control-Allow-Headers": "Content-Type, Authorization",
      "Access-Control-Allow-Methods": "GET, POST, OPTIONS"
    },
    body: JSON.stringify(body)
  };
}

function parseBody(event) {
  const ct = (event.headers["content-type"] || event.headers["Content-Type"] || "").toLowerCase();
  const raw = event.body || "";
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
    try { connectLambda(event); } catch (_) {}
  }

  const q = event.queryStringParameters || {};
  const b = parseBody(event);
  const input = { ...q, ...b };

  const state = await loadState();
  const now = Math.floor(Date.now() / 1000);

  // Clean expired sessions (> 24h)
  state.sessions = state.sessions.filter((s) => now - s.createdAt < 86400);

  // -------------------------------------------------------------------------
  // Admin Dashboard Actions
  // -------------------------------------------------------------------------
  if (input.adminAction) {
    const act = input.adminAction;

    if (act === "get_state") {
      return jsonRes(200, { success: true, storage: storageMode, state });
    }

    if (act === "create_app") {
      const name = String(input.name || "").trim();
      if (!name) return jsonRes(400, { success: false, message: "Application name required" });
      if (state.apps.some((a) => a.name.toLowerCase() === name.toLowerCase())) {
        return jsonRes(400, { success: false, message: "Application name already exists" });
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
      return jsonRes(200, { success: true, app, state });
    }

    if (act === "rename_app") {
      const app = state.apps.find((a) => a.id === input.id);
      if (!app) return jsonRes(404, { success: false, message: "App not found" });
      app.name = String(input.name || app.name).trim();
      await saveState(state);
      return jsonRes(200, { success: true, state });
    }

    if (act === "edit_desc") {
      const app = state.apps.find((a) => a.id === input.id);
      if (!app) return jsonRes(404, { success: false, message: "App not found" });
      app.description = String(input.description || "");
      await saveState(state);
      return jsonRes(200, { success: true, state });
    }

    if (act === "toggle_pause") {
      const app = state.apps.find((a) => a.id === input.id);
      if (!app) return jsonRes(404, { success: false, message: "App not found" });
      app.status = app.status === "ACTIVE" ? "PAUSED" : "ACTIVE";
      await saveState(state);
      return jsonRes(200, { success: true, state });
    }

    if (act === "delete_app") {
      state.apps = state.apps.filter((a) => a.id !== input.id);
      state.licenses = state.licenses.filter((l) => l.appId !== input.id);
      state.users = state.users.filter((u) => u.appId !== input.id);
      state.sessions = state.sessions.filter((s) => s.appId !== input.id);
      state.vars = state.vars.filter((v) => v.appId !== input.id);
      await saveState(state);
      return jsonRes(200, { success: true, state });
    }

    if (act === "create_license") {
      const count = Math.min(50, Math.max(1, parseInt(input.count || "1", 10)));
      const days = Math.max(1, parseInt(input.days || "30", 10));
      const level = parseInt(input.level || "1", 10);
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
      return jsonRes(200, { success: true, created, state });
    }

    if (act === "delete_license") {
      state.licenses = state.licenses.filter((l) => l.id !== input.id);
      await saveState(state);
      return jsonRes(200, { success: true, state });
    }

    if (act === "ban_license") {
      const lic = state.licenses.find((l) => l.id === input.id);
      if (lic) lic.banned = !lic.banned;
      await saveState(state);
      return jsonRes(200, { success: true, state });
    }

    if (act === "reset_hwid") {
      const u = state.users.find((x) => x.id === input.id);
      if (u) u.hwid = "";
      await saveState(state);
      return jsonRes(200, { success: true, state });
    }

    if (act === "ban_user") {
      const u = state.users.find((x) => x.id === input.id);
      if (u) u.banned = !u.banned;
      await saveState(state);
      return jsonRes(200, { success: true, state });
    }

    if (act === "delete_user") {
      state.users = state.users.filter((u) => u.id !== input.id);
      await saveState(state);
      return jsonRes(200, { success: true, state });
    }

    if (act === "create_user") {
      const username = String(input.username || "").trim();
      const pass = String(input.pass || "");
      const days = Math.max(1, parseInt(input.days || "30", 10));
      if (!username) return jsonRes(400, { success: false, message: "Username required" });
      if (state.users.some((u) => u.appId === input.appId && u.username.toLowerCase() === username.toLowerCase())) {
        return jsonRes(400, { success: false, message: "Username already exists" });
      }
      state.users.push({
        id: "usr_" + randomId(8),
        appId: input.appId,
        username,
        passHash: pass ? crypto.createHash("sha256").update(pass).digest("hex") : "",
        hwid: "",
        ip: "N/A",
        level: 1,
        banned: false,
        createdAt: now,
        lastLogin: 0,
        expiresAt: now + days * 86400
      });
      await saveState(state);
      return jsonRes(200, { success: true, state });
    }

    if (act === "extend_user") {
      const u = state.users.find((x) => x.id === input.id);
      const days = Math.max(1, parseInt(input.days || "30", 10));
      if (u) u.expiresAt = Math.max(now, u.expiresAt || now) + days * 86400;
      await saveState(state);
      return jsonRes(200, { success: true, state });
    }

    if (act === "kill_session") {
      state.sessions = state.sessions.filter((s) => s.id !== input.id);
      await saveState(state);
      return jsonRes(200, { success: true, state });
    }

    if (act === "set_var") {
      const existing = state.vars.find((v) => v.appId === input.appId && v.name === input.name);
      if (existing) existing.value = String(input.value || "");
      else state.vars.push({ id: "var_" + randomId(8), appId: input.appId, name: String(input.name || ""), value: String(input.value || "") });
      await saveState(state);
      return jsonRes(200, { success: true, state });
    }

    if (act === "delete_var") {
      state.vars = state.vars.filter((v) => v.id !== input.id);
      await saveState(state);
      return jsonRes(200, { success: true, state });
    }

    return jsonRes(400, { success: false, message: "Unknown adminAction" });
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

  if (type === "license") {
    const key = String(input.key || "").trim();
    const hwid = String(input.hwid || "").trim();
    const lic = state.licenses.find((l) => l.appId === app.id && l.key === key);
    if (!lic) return jsonRes(200, { success: false, message: "Invalid license key" });
    if (lic.banned) return jsonRes(200, { success: false, message: "License key is banned" });

    let user = state.users.find((u) => u.appId === app.id && u.username === key);
    if (!user) {
      const exp = now + lic.days * 86400;
      user = {
        id: "usr_" + randomId(8),
        appId: app.id,
        username: key,
        passHash: "",
        hwid,
        level: lic.level,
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
      if (user.hwid && hwid && user.hwid !== hwid) return jsonRes(200, { success: false, message: "HWID mismatch" });
      if (!user.hwid && hwid) user.hwid = hwid;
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
        subscriptions: [{ subscription: "default", key: user.username, expiry: String(user.expiresAt), timeleft: Math.max(0, user.expiresAt - now) }],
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

    const exp = now + lic.days * 86400;
    const user = {
      id: "usr_" + randomId(8),
      appId: app.id,
      username,
      passHash: crypto.createHash("sha256").update(pass).digest("hex"),
      hwid,
      level: lic.level,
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
        subscriptions: [{ subscription: "default", expiry: String(user.expiresAt), timeleft: Math.max(0, user.expiresAt - now) }],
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
    if (user.hwid && hwid && user.hwid !== hwid) return jsonRes(200, { success: false, message: "HWID mismatch" });
    if (!user.hwid && hwid) user.hwid = hwid;
    user.lastLogin = now;
    sess.validated = true;
    sess.user = username;
    await saveState(state);

    return jsonRes(200, {
      success: true,
      message: "Logged in!",
      info: {
        username,
        subscriptions: [{ subscription: "default", expiry: String(user.expiresAt), timeleft: Math.max(0, user.expiresAt - now) }],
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
