const API_URL = "/.netlify/functions/api";
const LOCAL_KEY = "ell_auth_local_state_v1";

let state = { apps: [], licenses: [], users: [], sessions: [], vars: [] };
let selectedAppId = null;
let usingLocalFallback = false;
let userPage = 1;
const USER_PAGE_SIZE = 9;
let userFilterMode = "ALL"; // ALL | ACTIVE | EXPIRED
let selectedUserIds = new Set();
let openUserMenuId = null;

function esc(s) {
  return String(s ?? "").replace(/[&<>"']/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" }[c]));
}

function toast(msg, type = "ok") {
  const stack = document.getElementById("toastStack");
  const el = document.createElement("div");
  el.className = `toast ${type}`;
  el.textContent = msg;
  stack.appendChild(el);
  setTimeout(() => { el.style.opacity = "0"; setTimeout(() => el.remove(), 220); }, 2800);
}

function defaultLocalState() {
  return {
    apps: [{
      id: "app_default_ell",
      name: "ELL",
      ownerid: "EL123",
      secret: "local_secret",
      version: "1.0",
      description: "Default ELL Auth application",
      status: "ACTIVE",
      standing: "Good",
      createdAt: Math.floor(Date.now() / 1000)
    }],
    licenses: [], users: [], sessions: [], vars: []
  };
}

function updateSyncBadge(mode, errMsg = "") {
  const pill = document.getElementById("syncPill");
  const txt = document.getElementById("syncText");
  const dot = pill ? pill.querySelector(".sync-dot") : null;
  if (!txt) return;
  if (mode === "blobs") {
    txt.textContent = "Netlify Blobs (Persistent)";
    pill.title = "Data tersimpan permanen di Netlify Blobs";
    if (dot) dot.style.background = "#22c55e";
  } else if (mode === "tmp") {
    txt.textContent = "Temp /tmp (Not Persistent)";
    pill.title = errMsg ? `Netlify Blobs gagal: ${errMsg}` : "Server memakai /tmp, data bisa kereset saat cold start!";
    if (dot) dot.style.background = "#f59e0b";
  } else {
    txt.textContent = "Local Preview";
    pill.title = "Menyimpan sementara di localStorage browser";
    if (dot) dot.style.background = "#94a3b8";
  }
}

function parseDaysLocal(raw, fallback = 30) {
  if (raw === undefined || raw === null || String(raw).trim() === "") return fallback;
  const num = Number(String(raw).trim());
  if (!Number.isFinite(num) || num < 0) return null;
  return num;
}

function formatExpiry(exp, nowSec) {
  const e = Number(exp || 0);
  if (e === 0) return { dateStr: "Lifetime", leftStr: "Never", isExpired: false };
  const dateStr = new Date(e * 1000).toLocaleString();
  const diff = e - nowSec;
  if (diff <= 0) return { dateStr, leftStr: "Expired", isExpired: true };
  const d = Math.floor(diff / 86400);
  const h = Math.floor((diff % 86400) / 3600);
  const m = Math.floor((diff % 3600) / 60);
  let leftStr = "";
  if (d > 0) leftStr = `${d}d ${h}h left`;
  else if (h > 0) leftStr = `${h}h ${m}m left`;
  else leftStr = `${Math.max(1, m)}m left`;
  return { dateStr, leftStr, isExpired: false };
}

async function apiCall(adminAction, payload = {}) {
  if (!usingLocalFallback) {
    try {
      const res = await fetch(API_URL, {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ adminAction, ...payload })
      });
      const ct = (res.headers.get("content-type") || "").toLowerCase();
      if (ct.includes("application/json")) {
        const data = await res.json();
        if (data.state) state = data.state;
        updateSyncBadge(data.storage === "blobs" ? "blobs" : "tmp", data.storageError || "");
        if (data.storage === "tmp" && data.storageError && adminAction === "get_state") {
          toast("Warning: Netlify Blobs tidak aktif (" + data.storageError + ")", "err");
        }
        return data;
      }
      // Non-JSON response (e.g. local static server returning 404 HTML)
      if (!location.hostname.endsWith("netlify.app") && (location.hostname === "localhost" || location.hostname === "127.0.0.1" || location.protocol === "file:")) {
        usingLocalFallback = true;
      } else {
        return { success: false, message: `API error (HTTP ${res.status})` };
      }
    } catch (_) {
      if (location.hostname === "localhost" || location.hostname === "127.0.0.1" || location.protocol === "file:") {
        usingLocalFallback = true;
      } else {
        return { success: false, message: "Network error contacting API" };
      }
    }
  }
  updateSyncBadge("local");
  return localFallback(adminAction, payload);
}

function localFallback(act, p) {
  let raw = localStorage.getItem(LOCAL_KEY);
  state = raw ? JSON.parse(raw) : defaultLocalState();
  const now = Math.floor(Date.now() / 1000);
  const save = () => localStorage.setItem(LOCAL_KEY, JSON.stringify(state));

  if (act === "get_state") { save(); return { success: true, state }; }
  if (act === "create_app") {
    state.apps.push({
      id: "app_" + Math.random().toString(36).slice(2, 9),
      name: p.name, ownerid: "ELL" + Math.random().toString(36).slice(2, 9),
      version: p.version || "1.0", description: p.description || "", status: "ACTIVE", standing: "Good", createdAt: now
    });
  } else if (act === "rename_app") {
    const a = state.apps.find((x) => x.id === p.id); if (a) a.name = p.name;
  } else if (act === "edit_desc") {
    const a = state.apps.find((x) => x.id === p.id); if (a) a.description = p.description;
  } else if (act === "toggle_pause") {
    const a = state.apps.find((x) => x.id === p.id); if (a) a.status = a.status === "ACTIVE" ? "PAUSED" : "ACTIVE";
  } else if (act === "delete_app") {
    state.apps = state.apps.filter((x) => x.id !== p.id);
    state.licenses = state.licenses.filter((x) => x.appId !== p.id);
    state.users = state.users.filter((x) => x.appId !== p.id);
    state.sessions = state.sessions.filter((x) => x.appId !== p.id);
    state.vars = state.vars.filter((x) => x.appId !== p.id);
  } else if (act === "create_license") {
    const cnt = Math.min(50, Math.max(1, parseInt(p.count || 1, 10) || 1));
    const days = parseDaysLocal(p.days, 30);
    if (days === null) return { success: false, message: "Invalid duration (days must be 0 or higher)" };
    const pfx = (p.prefix || "ELL").toUpperCase();
    const seg = () => Math.random().toString(16).slice(2, 6).toUpperCase();
    for (let i = 0; i < cnt; i++) {
      state.licenses.push({ id: "lic_" + Math.random().toString(36).slice(2, 9), appId: p.appId, key: `${pfx}-${seg()}-${seg()}-${seg()}`, days, level: parseInt(p.level || 1, 10) || 1, used: false, usedBy: "", banned: false });
    }
  } else if (act === "delete_license") {
    state.licenses = state.licenses.filter((x) => x.id !== p.id);
  } else if (act === "ban_license") {
    const l = state.licenses.find((x) => x.id === p.id); if (l) l.banned = !l.banned;
  } else if (act === "reset_hwid") {
    const u = state.users.find((x) => x.id === p.id); if (u) u.hwid = "";
  } else if (act === "ban_user") {
    const u = state.users.find((x) => x.id === p.id); if (u) u.banned = !u.banned;
  } else if (act === "delete_user") {
    state.users = state.users.filter((x) => x.id !== p.id);
  } else if (act === "create_user") {
    const days = parseDaysLocal(p.days, 30);
    if (days === null) return { success: false, message: "Invalid duration (days must be 0 or higher)" };
    state.users.push({
      id: "usr_" + Math.random().toString(36).slice(2, 9),
      appId: p.appId, username: p.username, hwid: "", ip: "N/A",
      level: parseInt(p.level || 1, 10) || 1, days,
      banned: false, createdAt: now, lastLogin: 0,
      expiresAt: days === 0 ? 0 : Math.floor(now + days * 86400)
    });
  } else if (act === "extend_user") {
    const u = state.users.find((x) => x.id === p.id);
    const days = parseDaysLocal(p.days, 30);
    if (u && days && days > 0 && u.expiresAt !== 0) {
      u.expiresAt = Math.floor(Math.max(now, u.expiresAt || now) + days * 86400);
    }
  } else if (act === "set_user_expiry") {
    const u = state.users.find((x) => x.id === p.id);
    const days = parseDaysLocal(p.days, 30);
    if (u && days !== null) {
      u.days = days;
      u.expiresAt = days === 0 ? 0 : Math.floor(now + days * 86400);
    }
  } else if (act === "kill_session") {
    state.sessions = state.sessions.filter((x) => x.id !== p.id);
  } else if (act === "set_var") {
    const v = state.vars.find((x) => x.appId === p.appId && x.name === p.name);
    if (v) v.value = p.value;
    else state.vars.push({ id: "var_" + Math.random().toString(36).slice(2, 9), appId: p.appId, name: p.name, value: p.value });
  } else if (act === "delete_var") {
    state.vars = state.vars.filter((x) => x.id !== p.id);
  }
  save();
  return { success: true, state };
}

function getSelectedApp() {
  if (!state.apps.length) return null;
  let app = state.apps.find((a) => a.id === selectedAppId);
  if (!app) { app = state.apps[0]; selectedAppId = app.id; }
  return app;
}

function animateNumber(el, target) {
  const start = parseInt(el.textContent || "0", 10) || 0;
  if (start === target) { el.textContent = target; return; }
  const t0 = performance.now();
  const dur = 320;
  const step = (now) => {
    const p = Math.min(1, (now - t0) / dur);
    el.textContent = Math.round(start + (target - start) * p);
    if (p < 1) requestAnimationFrame(step);
  };
  requestAnimationFrame(step);
}

function renderCredentials() {
  const app = getSelectedApp();
  const box = document.getElementById("credCodeBox");
  const lang = document.getElementById("langSelect").value;
  const full = document.getElementById("toggleSnippet").checked;
  if (!app) { box.textContent = "// Create an application first"; return; }

  const site = location.origin.startsWith("http") ? location.origin : "https://YOUR-SITE.netlify.app";
  if (lang === "csharp") {
    box.innerHTML =
      `<span class="tok-kw">public static</span> <span class="tok-type">api</span> KeyAuthApp = <span class="tok-kw">new</span> <span class="tok-type">api</span>(\n` +
      `    name: <span class="tok-str">"${esc(app.name)}"</span>,\n` +
      `    ownerid: <span class="tok-str">"${esc(app.ownerid)}"</span>,\n` +
      `    version: <span class="tok-str">"${esc(app.version)}"</span>\n` +
      `    <span class="tok-cmt">//path: @"Your_Path_Here"</span>\n` +
      `);` +
      (full ? `\n\n<span class="tok-cmt">// Set your Netlify API URL once:</span>\nEllAuth.api.BaseUrl = <span class="tok-str">"${esc(site)}/api/1.2/"</span>;\nKeyAuthApp.init();\nKeyAuthApp.license(<span class="tok-str">"ELL-XXXX-XXXX-XXXX"</span>);` : "");
  } else if (lang === "cpp") {
    box.innerHTML =
      `<span class="tok-type">EllAuth::api</span> KeyAuthApp(\n` +
      `    <span class="tok-str">"${esc(app.name)}"</span>,\n` +
      `    <span class="tok-str">"${esc(app.ownerid)}"</span>,\n` +
      `    <span class="tok-str">"${esc(app.version)}"</span>\n` +
      `);` +
      (full ? `\n\nKeyAuthApp.init();\nKeyAuthApp.license(<span class="tok-str">"ELL-XXXX-XXXX-XXXX"</span>);` : "");
  } else {
    box.innerHTML =
      `keyauthapp = api(\n` +
      `    name=<span class="tok-str">"${esc(app.name)}"</span>,\n` +
      `    ownerid=<span class="tok-str">"${esc(app.ownerid)}"</span>,\n` +
      `    version=<span class="tok-str">"${esc(app.version)}"</span>\n` +
      `)`;
  }
}

function renderApps() {
  const activeCount = state.apps.filter((a) => a.status === "ACTIVE").length;
  const pausedCount = state.apps.filter((a) => a.status === "PAUSED").length;
  animateNumber(document.getElementById("statTotal"), state.apps.length);
  animateNumber(document.getElementById("statActive"), activeCount);
  animateNumber(document.getElementById("statPaused"), pausedCount);
  animateNumber(document.getElementById("statSessions"), state.sessions.length);

  const q = document.getElementById("appSearch").value.toLowerCase();
  const flt = document.getElementById("appFilter").value;
  const list = document.getElementById("appsList");
  const cur = getSelectedApp();

  const filtered = state.apps.filter((a) => {
    if (flt !== "ALL" && a.status !== flt) return false;
    if (q && !a.name.toLowerCase().includes(q)) return false;
    return true;
  });

  if (!filtered.length) {
    list.innerHTML = `<div class="muted" style="padding:18px;text-align:center">No applications found.</div>`;
    return;
  }

  list.innerHTML = filtered.map((a) => {
    const users = state.users.filter((u) => u.appId === a.id).length;
    const isSel = cur && cur.id === a.id;
    const isAct = a.status === "ACTIVE";
    return `
      <div class="app-card ${isSel ? "selected" : ""}">
        <div class="app-card-top">
          <div class="app-name">${esc(a.name)}</div>
          <span class="badge-status ${isAct ? "badge-active" : "badge-paused"}">${esc(a.status)}</span>
        </div>
        <div class="app-meta">
          <div><div class="meta-lbl">App Version</div><div class="meta-val">${esc(a.version)}</div></div>
          <div><div class="meta-lbl">Users</div><div class="meta-val">${users}</div></div>
          <div><div class="meta-lbl">Application Standing</div><div class="meta-val">${esc(a.standing || "Good")}</div></div>
        </div>
        <div class="app-actions">
          <button class="btn btn-sm ${isSel ? "btn-green" : "btn-slate"}" onclick="selectApp('${a.id}')">${isSel ? "Selected" : "Select"}</button>
          <button class="btn btn-sm btn-purple" onclick="renameApp('${a.id}')">Rename</button>
          <button class="btn btn-sm btn-cyan" onclick="editDesc('${a.id}')">Edit Description</button>
          <button class="btn btn-sm btn-orange" onclick="togglePause('${a.id}')">${isAct ? "Pause" : "Resume"}</button>
          <button class="btn btn-sm btn-red" onclick="deleteApp('${a.id}')">Delete</button>
        </div>
      </div>`;
  }).join("");
}

function renderSubTables() {
  const app = getSelectedApp();
  const appName = app ? app.name : "-";
  document.getElementById("licAppLabel").textContent = appName;
  document.getElementById("usrAppLabel").textContent = appName;
  document.getElementById("sesAppLabel").textContent = appName;

  const lics = app ? state.licenses.filter((l) => l.appId === app.id) : [];
  document.getElementById("licensesBody").innerHTML = lics.length ? lics.map((l) => `
    <tr>
      <td class="mono">${esc(l.key)}</td>
      <td>${Number(l.days) === 0 ? "Lifetime" : `${l.days}d`}</td>
      <td>${l.banned ? '<span class="badge-status badge-paused">BANNED</span>' : (l.used ? "Used" : "Unused")}</td>
      <td>${esc(l.usedBy || "-")}</td>
      <td>
        <button class="btn btn-sm btn-blue" onclick="copyText('${esc(l.key)}')">Copy</button>
        <button class="btn btn-sm btn-orange" onclick="banLicense('${l.id}')">${l.banned ? "Unban" : "Ban"}</button>
        <button class="btn btn-sm btn-red" onclick="delLicense('${l.id}')">Delete</button>
      </td>
    </tr>`).join("") : `<tr><td colspan="5" class="muted">No licenses yet.</td></tr>`;

  const nowSec = Math.floor(Date.now() / 1000);
  const qUsr = (document.getElementById("userSearch")?.value || "").toLowerCase();
  let usrs = app ? state.users.filter((u) => u.appId === app.id) : [];
  usrs = usrs.filter((u) => {
    const isExp = u.banned || (u.expiresAt > 0 && nowSec > u.expiresAt);
    if (userFilterMode === "ACTIVE" && isExp) return false;
    if (userFilterMode === "EXPIRED" && !isExp) return false;
    if (qUsr && !u.username.toLowerCase().includes(qUsr)) return false;
    return true;
  });

  const totalPages = Math.max(1, Math.ceil(usrs.length / USER_PAGE_SIZE));
  if (userPage > totalPages) userPage = totalPages;
  const pageItems = usrs.slice((userPage - 1) * USER_PAGE_SIZE, userPage * USER_PAGE_SIZE);

  document.getElementById("usrPageLabel").textContent = `Showing page ${userPage} of ${totalPages}`;
  document.getElementById("usrPrevBtn").disabled = userPage <= 1;
  document.getElementById("usrNextBtn").disabled = userPage >= totalPages;

  const grid = document.getElementById("usersGrid");
  grid.innerHTML = pageItems.length ? pageItems.map((u) => {
    const expInfo = formatExpiry(u.expiresAt, nowSec);
    const isExp = u.banned || expInfo.isExpired;
    const statusTxt = u.banned ? "Status: Banned" : (expInfo.isExpired ? "Status: Expired" : "Status: Active");
    const createdStr = u.createdAt ? new Date(u.createdAt * 1000).toLocaleString() : "N/A";
    const lastStr = u.lastLogin ? new Date(u.lastLogin * 1000).toLocaleString() : "N/A";
    const chk = selectedUserIds.has(u.id) ? "checked" : "";
    const menuOpen = openUserMenuId === u.id ? "open" : "";
    return `
      <div class="user-card">
        <div class="user-card-head">
          <div class="user-card-title">
            <input type="checkbox" class="user-chk" ${chk} onchange="toggleSelectUser('${u.id}', this.checked)" />
            <span>${esc(u.username)}</span>
          </div>
          <div class="user-card-right">
            <span class="status-pill ${isExp ? "sp-expired" : "sp-active"}">${statusTxt}</span>
            <button class="dots-btn" onclick="toggleUserMenu(event, '${u.id}')">&#8942;</button>
          </div>
        </div>
        <div class="user-meta-grid">
          <div>Created: <span class="val">${esc(createdStr)}</span></div>
          <div class="user-meta-r">Last Login: <span class="val">${esc(lastStr)}</span></div>
          <div>Expires: <span class="val">${esc(expInfo.dateStr)}</span></div>
          <div class="user-meta-r">Time Left: <span class="val">${esc(expInfo.leftStr)}</span></div>
          <div>IP: <span class="val">${esc(u.ip || "N/A")}</span></div>
          <div class="user-meta-r">HWID Bound: <span class="val">${u.hwid ? "Yes" : "No"}</span></div>
          <div>LOCK HWID: <span class="val">${u.lockHwid === false ? "OFF" : "ON"}</span></div>
          <div class="user-meta-r">2FA: <span class="val">Disabled</span></div>
        </div>
        <div class="user-dropdown ${menuOpen}">
          <button onclick="resetHwid('${u.id}')">Reset HWID</button>
          <button onclick="toggleHwidLock('${u.id}')">${u.lockHwid === false ? "Enable" : "Disable"} LOCK HWID</button>
          <button onclick="extendUser('${u.id}')">Extend (+30d)</button>
          <button onclick="setUserExpiry('${u.id}')">Set Expiry</button>
          <button onclick="banUser('${u.id}')">${u.banned ? "Unban" : "Ban"}</button>
          <button class="danger" onclick="delUser('${u.id}')">Delete</button>
        </div>
      </div>`;
  }).join("") : `<div class="muted" style="grid-column:1/-1;padding:20px;text-align:center">No users found for this application.</div>`;

  const sess = app ? state.sessions.filter((s) => s.appId === app.id) : [];
  document.getElementById("sessionsBody").innerHTML = sess.length ? sess.map((s) => `
    <tr>
      <td class="mono">${esc(s.id.slice(0, 14))}...</td>
      <td>${esc(s.user)}</td>
      <td>${esc(s.ip)}</td>
      <td>${s.validated ? "Yes" : "No"}</td>
      <td><button class="btn btn-sm btn-red" onclick="killSession('${s.id}')">Kill</button></td>
    </tr>`).join("") : `<tr><td colspan="5" class="muted">No active sessions.</td></tr>`;

  const vars = app ? state.vars.filter((v) => v.appId === app.id) : [];
  document.getElementById("varsBody").innerHTML = vars.length ? vars.map((v) => `
    <tr>
      <td class="mono">${esc(v.name)}</td>
      <td class="mono">${esc(v.value)}</td>
      <td><button class="btn btn-sm btn-red" onclick="delVar('${v.id}')">Delete</button></td>
    </tr>`).join("") : `<tr><td colspan="3" class="muted">No variables set.</td></tr>`;
}

function renderAll() {
  renderApps();
  renderCredentials();
  renderSubTables();
}

function openModal(title, bodyHtml, footHtml) {
  document.getElementById("modalTitle").textContent = title;
  document.getElementById("modalBody").innerHTML = bodyHtml;
  document.getElementById("modalFoot").innerHTML = footHtml;
  document.getElementById("modalBackdrop").classList.add("open");
}
function closeModal() { document.getElementById("modalBackdrop").classList.remove("open"); }
document.getElementById("modalClose").onclick = closeModal;

window.copyText = (t) => { navigator.clipboard.writeText(t); toast("Copied to clipboard"); };
window.selectApp = (id) => { selectedAppId = id; renderAll(); toast("Application selected"); };

window.renameApp = (id) => {
  const a = state.apps.find((x) => x.id === id);
  openModal("Rename Application", `<input id="mInput" class="input-dark full-w" value="${esc(a?.name || "")}" />`,
    `<button class="btn btn-slate" onclick="closeModal()">Cancel</button><button class="btn btn-purple" id="mSave">Save</button>`);
  document.getElementById("mSave").onclick = async () => {
    await apiCall("rename_app", { id, name: document.getElementById("mInput").value });
    closeModal(); renderAll(); toast("Application renamed");
  };
};

window.editDesc = (id) => {
  const a = state.apps.find((x) => x.id === id);
  openModal("Edit Description", `<input id="mInput" class="input-dark full-w" value="${esc(a?.description || "")}" />`,
    `<button class="btn btn-slate" onclick="closeModal()">Cancel</button><button class="btn btn-cyan" id="mSave">Save</button>`);
  document.getElementById("mSave").onclick = async () => {
    await apiCall("edit_desc", { id, description: document.getElementById("mInput").value });
    closeModal(); renderAll(); toast("Description updated");
  };
};

window.togglePause = async (id) => { await apiCall("toggle_pause", { id }); renderAll(); toast("Status updated"); };
window.deleteApp = async (id) => { await apiCall("delete_app", { id }); renderAll(); toast("Application deleted", "err"); };
window.banLicense = async (id) => { await apiCall("ban_license", { id }); renderAll(); toast("License updated"); };
window.delLicense = async (id) => { await apiCall("delete_license", { id }); renderAll(); toast("License deleted", "err"); };
window.resetHwid = async (id) => { await apiCall("reset_hwid", { id }); renderAll(); toast("HWID reset"); };
window.banUser = async (id) => { await apiCall("ban_user", { id }); renderAll(); toast("User updated"); };
window.delUser = async (id) => { await apiCall("delete_user", { id }); renderAll(); toast("User deleted", "err"); };
window.killSession = async (id) => { await apiCall("kill_session", { id }); renderAll(); toast("Session killed", "err"); };
window.delVar = async (id) => { await apiCall("delete_var", { id }); renderAll(); toast("Variable deleted", "err"); };

// Buttons
document.getElementById("createAppBtn").onclick = () => {
  openModal("Create Application",
    `<input id="mName" class="input-dark full-w" placeholder="Application Name (e.g. ell_loader)" />
     <input id="mVer" class="input-dark full-w" value="1.0" placeholder="Version" />`,
    `<button class="btn btn-slate" onclick="closeModal()">Cancel</button><button class="btn btn-blue" id="mCreate">Create</button>`);
  document.getElementById("mCreate").onclick = async () => {
    const res = await apiCall("create_app", { name: document.getElementById("mName").value, version: document.getElementById("mVer").value });
    if (res.success && res.app) selectedAppId = res.app.id;
    closeModal(); renderAll(); toast(res.success ? "Application created!" : (res.message || "Error"), res.success ? "ok" : "err");
  };
};

document.getElementById("copyCodeBtn").onclick = () => {
  navigator.clipboard.writeText(document.getElementById("credCodeBox").textContent);
  toast("Credentials copied!");
};

document.getElementById("viewExampleBtn").onclick = () => {
  const site = location.origin.startsWith("http") ? location.origin : "https://YOUR-SITE.netlify.app";
  openModal("SDK Example (C# & C++)",
    `<p class="muted">Include <code>sdk/EllAuth.cs</code> (C#) or <code>sdk/EllAuth.hpp</code> (C++) in your project and point BaseUrl to:</p>
     <pre class="code-box">${esc(site)}/api/1.2/</pre>`,
    `<button class="btn btn-blue" onclick="closeModal()">Got it</button>`);
};

document.getElementById("viewTutorialBtn").onclick = () => {
  openModal("Deploy to Netlify",
    `<p class="muted">1. Push folder <code>ell-auth</code> ke GitHub atau drag-and-drop / deploy via Netlify CLI (<code>netlify deploy --prod</code>).<br/>2. Endpoint API otomatis aktif di <code>/api/1.2/</code>.<br/>3. Buat aplikasi, generate license key di menu <b>Licenses</b>, lalu tempel credentials ke project C#/C++ kamu.</p>`,
    `<button class="btn btn-blue" onclick="closeModal()">Close</button>`);
};

document.getElementById("genLicenseBtn").onclick = async () => {
  const app = getSelectedApp();
  if (!app) return toast("Select an application first", "err");
  await apiCall("create_license", {
    appId: app.id,
    prefix: document.getElementById("licPrefix").value,
    days: document.getElementById("licDays").value,
    count: document.getElementById("licCount").value,
    level: document.getElementById("licLevel").value
  });
  renderAll();
  toast("License key(s) generated!");
};

document.getElementById("saveVarBtn").onclick = async () => {
  const app = getSelectedApp();
  if (!app) return toast("Select an application first", "err");
  await apiCall("set_var", {
    appId: app.id,
    name: document.getElementById("varName").value,
    value: document.getElementById("varVal").value
  });
  renderAll();
  toast("Variable saved");
};

document.getElementById("toggleSnippet").onchange = renderCredentials;
document.getElementById("langSelect").onchange = renderCredentials;
document.getElementById("appSearch").oninput = renderApps;
document.getElementById("appFilter").onchange = renderApps;

// Users toolbar & card actions
window.toggleSelectUser = (id, checked) => {
  if (checked) selectedUserIds.add(id);
  else selectedUserIds.delete(id);
};
window.toggleUserMenu = (ev, id) => {
  ev.stopPropagation();
  openUserMenuId = (openUserMenuId === id) ? null : id;
  renderSubTables();
};
window.extendUser = async (id) => {
  openUserMenuId = null;
  const res = await apiCall("extend_user", { id, days: 30 });
  renderAll();
  toast(res.success ? (res.message || "Extended +30 days") : (res.message || "Error"), res.success ? "ok" : "err");
};
window.toggleHwidLock = async (id) => {
  openUserMenuId = null;
  const res = await apiCall("toggle_hwid_lock", { id });
  renderAll();
  const isOn = res.user ? res.user.lockHwid !== false : true;
  toast(`LOCK HWID: ${isOn ? "ON" : "OFF"}`);
};
window.setUserExpiry = (id) => {
  openUserMenuId = null;
  const u = state.users.find((x) => x.id === id);
  if (!u) return;
  openModal("Set Expiry",
    `<label class="muted" style="font-size:12px">User: <b>${esc(u.username)}</b></label>
     <select id="mExpUnit" class="input-dark full-w">
       <option value="day" ${u.durationUnit === "hour" ? "" : "selected"}>Day Only</option>
       <option value="hour" ${u.durationUnit === "hour" ? "selected" : ""}>Hour Only</option>
     </select>
     <input id="mExpVal" class="input-dark full-w" type="number" min="0" step="1" value="" placeholder="Isi jumlah hari/jam (0 = Lifetime)" />`,
    `<button class="btn btn-slate" onclick="closeModal()">Cancel</button><button class="btn btn-blue" id="mExpSave">Save Expiry</button>`);
  document.getElementById("mExpSave").onclick = async () => {
    const unit = document.getElementById("mExpUnit").value;
    const val = document.getElementById("mExpVal").value;
    const res = await apiCall("set_user_expiry", { id, durationUnit: unit, durationValue: val });
    if (!res.success) return toast(res.message || "Durasi tidak valid", "err");
    closeModal(); renderAll(); toast("Expiry updated!");
  };
};
document.addEventListener("click", () => {
  if (openUserMenuId !== null) { openUserMenuId = null; renderSubTables(); }
});

document.getElementById("userSearch").oninput = () => { userPage = 1; renderSubTables(); };
document.getElementById("userSelectAll").onchange = (e) => {
  const app = getSelectedApp();
  const usrs = app ? state.users.filter((u) => u.appId === app.id) : [];
  selectedUserIds.clear();
  if (e.target.checked) usrs.forEach((u) => selectedUserIds.add(u.id));
  renderSubTables();
};
document.getElementById("usrFilterBtn").onclick = () => {
  userFilterMode = userFilterMode === "ALL" ? "ACTIVE" : (userFilterMode === "ACTIVE" ? "EXPIRED" : "ALL");
  userPage = 1;
  renderSubTables();
  toast("Filter: " + userFilterMode);
};
document.getElementById("usrCreateBtn").onclick = () => {
  const app = getSelectedApp();
  if (!app) return toast("Select an application first", "err");
  openModal("Create User",
    `<label class="muted" style="font-size:12px">Username</label>
     <input id="mUsrName" class="input-dark full-w" placeholder="Username" />
     <label class="muted" style="font-size:12px">Password</label>
     <input id="mUsrPass" class="input-dark full-w" type="password" placeholder="Password" />
     <label class="muted" style="font-size:12px">Duration Type</label>
     <select id="mUsrUnit" class="input-dark full-w">
       <option value="day">Day Only</option>
       <option value="hour">Hour Only</option>
     </select>
     <input id="mUsrVal" class="input-dark full-w" type="number" min="0" step="1" value="" placeholder="Isi jumlah hari (0 = Lifetime)" />
     <label class="toggle-row" style="margin-top:6px;margin-bottom:0">
       <input type="checkbox" id="mUsrLockHwid" checked />
       <span class="toggle-slider"></span>
       <span>LOCK HWID (ON = 1 Komputer, OFF = Bebas)</span>
     </label>`,
    `<button class="btn btn-slate" onclick="closeModal()">Cancel</button><button class="btn btn-green" id="mUsrSave">Create</button>`);
  document.getElementById("mUsrUnit").onchange = (e) => {
    document.getElementById("mUsrVal").placeholder =
      e.target.value === "hour" ? "Isi jumlah jam (0 = Lifetime)" : "Isi jumlah hari (0 = Lifetime)";
  };
  document.getElementById("mUsrSave").onclick = async () => {
    const res = await apiCall("create_user", {
      appId: app.id,
      username: document.getElementById("mUsrName").value,
      pass: document.getElementById("mUsrPass").value,
      durationUnit: document.getElementById("mUsrUnit").value,
      durationValue: document.getElementById("mUsrVal").value,
      lockHwid: document.getElementById("mUsrLockHwid").checked
    });
    if (!res.success) return toast(res.message || "Error", "err");
    closeModal(); renderAll(); toast("User created!");
  };
};
document.getElementById("usrExtendSelBtn").onclick = async () => {
  if (!selectedUserIds.size) return toast("Select user(s) first", "err");
  for (const id of selectedUserIds) await apiCall("extend_user", { id, days: 30 });
  renderAll(); toast("Extended selected users (+30d)");
};
document.getElementById("usrResetSelBtn").onclick = async () => {
  if (!selectedUserIds.size) return toast("Select user(s) first", "err");
  for (const id of selectedUserIds) await apiCall("reset_hwid", { id });
  renderAll(); toast("Reset HWID for selected users");
};
document.getElementById("usrDelSelBtn").onclick = async () => {
  if (!selectedUserIds.size) return toast("Select user(s) first", "err");
  for (const id of selectedUserIds) await apiCall("delete_user", { id });
  selectedUserIds.clear();
  document.getElementById("userSelectAll").checked = false;
  renderAll(); toast("Deleted selected users", "err");
};
document.getElementById("usrExportBtn").onclick = () => {
  const app = getSelectedApp();
  const usrs = app ? state.users.filter((u) => u.appId === app.id) : [];
  navigator.clipboard.writeText(JSON.stringify(usrs, null, 2));
  toast("Exported users JSON to clipboard");
};
document.getElementById("usrPrevBtn").onclick = () => { if (userPage > 1) { userPage--; renderSubTables(); } };
document.getElementById("usrNextBtn").onclick = () => { userPage++; renderSubTables(); };

// Sidebar Navigation
document.querySelectorAll(".nav-item").forEach((btn) => {
  btn.onclick = () => {
    document.querySelectorAll(".nav-item").forEach((b) => b.classList.remove("active"));
    btn.classList.add("active");
    const tab = btn.dataset.tab;
    document.querySelectorAll(".tab-view").forEach((v) => v.classList.remove("active"));
    const direct = document.getElementById("tab-" + tab);
    if (direct) direct.classList.add("active");
    else {
      document.getElementById("tab-extra").classList.add("active");
      document.getElementById("extraTitle").textContent = btn.innerText.trim();
      document.getElementById("extraBody").textContent = `Section "${btn.innerText.trim()}" is ready to extend with Netlify Functions in netlify/functions/api.js.`;
    }
  };
});

(async () => {
  await apiCall("get_state");
  renderAll();
})();
