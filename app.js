const API_URL = "/.netlify/functions/api";
const LOCAL_KEY = "ell_auth_local_state_v1";

let state = { apps: [], licenses: [], users: [], sessions: [], vars: [] };
let selectedAppId = null;
let usingLocalFallback = false;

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
      id: "app_default_wd",
      name: "wd",
      ownerid: "ELL" + Math.random().toString(36).slice(2, 9),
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

async function apiCall(adminAction, payload = {}) {
  if (!usingLocalFallback) {
    try {
      const res = await fetch(API_URL, {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ adminAction, ...payload })
      });
      if (res.ok) {
        const data = await res.json();
        if (data.state) state = data.state;
        document.getElementById("syncText").textContent = "Netlify Cloud";
        return data;
      }
    } catch (_) {
      usingLocalFallback = true;
    }
  }
  document.getElementById("syncText").textContent = "Local Preview";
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
  } else if (act === "create_license") {
    const cnt = Math.min(50, Math.max(1, parseInt(p.count || 1, 10)));
    const pfx = (p.prefix || "ELL").toUpperCase();
    const seg = () => Math.random().toString(16).slice(2, 6).toUpperCase();
    for (let i = 0; i < cnt; i++) {
      state.licenses.push({ id: "lic_" + Math.random().toString(36).slice(2, 9), appId: p.appId, key: `${pfx}-${seg()}-${seg()}-${seg()}`, days: parseInt(p.days || 30, 10), level: parseInt(p.level || 1, 10), used: false, usedBy: "", banned: false });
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
      <td>${l.days}d</td>
      <td>${l.banned ? '<span class="badge-status badge-paused">BANNED</span>' : (l.used ? "Used" : "Unused")}</td>
      <td>${esc(l.usedBy || "-")}</td>
      <td>
        <button class="btn btn-sm btn-blue" onclick="copyText('${esc(l.key)}')">Copy</button>
        <button class="btn btn-sm btn-orange" onclick="banLicense('${l.id}')">${l.banned ? "Unban" : "Ban"}</button>
        <button class="btn btn-sm btn-red" onclick="delLicense('${l.id}')">Delete</button>
      </td>
    </tr>`).join("") : `<tr><td colspan="5" class="muted">No licenses yet.</td></tr>`;

  const usrs = app ? state.users.filter((u) => u.appId === app.id) : [];
  document.getElementById("usersBody").innerHTML = usrs.length ? usrs.map((u) => `
    <tr>
      <td class="mono">${esc(u.username)}</td>
      <td class="mono">${esc(u.hwid || "Unbound")}</td>
      <td>${u.expiresAt ? new Date(u.expiresAt * 1000).toLocaleDateString() : "Never"}</td>
      <td>${u.banned ? "Banned" : "Active"}</td>
      <td>
        <button class="btn btn-sm btn-cyan" onclick="resetHwid('${u.id}')">Reset HWID</button>
        <button class="btn btn-sm btn-orange" onclick="banUser('${u.id}')">${u.banned ? "Unban" : "Ban"}</button>
        <button class="btn btn-sm btn-red" onclick="delUser('${u.id}')">Delete</button>
      </td>
    </tr>`).join("") : `<tr><td colspan="5" class="muted">No users yet.</td></tr>`;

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
