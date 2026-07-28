/* ============================================================
   Agent Pulse 原型 — 交互与数据
   数据均取自本机真实情况（2026-07-28 实测）：
   - Codex: ~/.codex/sessions → 每周窗口 78%，plan_type=plus
   - Qoder: state.vscdb secret://aicoding.auth.creditUsage（safeStorage 加密，
     实现时经钥匙串解密）→ 套餐 Credits 3000/3000、资源包 2959/3000
   - WorkBuddy: 积分余额走 CodeBuddy 云端接口 /v2/user/cloudagent/quota
     实时拉取（Cookie 经钥匙串解密）；本地 workbuddy.db 仅作用量统计
   - Claude Code / Gemini / Copilot / OpenCode: 本机无数据 → 不展示
   ============================================================ */

/* ---------- Agent 数据 ---------- */
const AGENTS = [
  {
    id: "codex",
    name: "Codex",
    brand: "--brand-codex",
    plan: "Plus",
    planAuto: true, // 订阅从会话日志 plan_type 自动识别
    official: true,
    source: "~/.codex/sessions",
    detected: true,
    windows: [
      { name: "每周额度", pct: 78, reset: "周日 11:16 重置" },
    ],
    stats: {
      day:  { total: "0", peak: "—", task: "—", streakNow: "0 天", streakMax: "2 天", sessions: "0 次" },
      week: { total: "7,746 万", peak: "7,356 万", task: "6.2 小时", streakNow: "0 天", streakMax: "2 天", sessions: "5 次" },
      all:  { total: "2.1 亿", peak: "7,356 万", task: "3 天", streakNow: "0 天", streakMax: "2 天", sessions: "26 次" },
    },
    todaySub: "今日暂无用量",
    heatSeed: 7,
  },
  {
    id: "qoder",
    name: "Qoder",
    brand: "--brand-qoder",
    iconImg: "assets/icons/qoder.png",
    plan: "Teams",
    planAuto: true, // 从 state.vscdb 的 userPlan/creditUsage 自动读取
    official: true,
    source: "~/Library/Application Support/Qoder · state.vscdb",
    detected: true,
    windows: [
      { name: "套餐内 Credits", pct: 100, reset: "8 月 1 日刷新" },
      { name: "资源包", pct: 99, reset: "剩余 34 Credits" },
    ],
    stats: {
      day:  { total: "0", peak: "—", task: "—", streakNow: "0 天", streakMax: "12 天", sessions: "0 次" },
      week: { total: "1,410 Credits", peak: "96", task: "1.4 小时", streakNow: "0 天", streakMax: "12 天", sessions: "31 次" },
      all:  { total: "5,959 Credits", peak: "186", task: "9 小时", streakNow: "0 天", streakMax: "12 天", sessions: "188 次" },
    },
    todaySub: "套餐 3000/3000 · 资源包剩 34",
    heatSeed: 19,
  },
  {
    id: "workbuddy",
    name: "WorkBuddy",
    brand: "--brand-workbuddy",
    iconImg: "assets/icons/workbuddy.png",
    plan: "体验版",
    planAuto: true, // 从 CodeBuddy 云端接口自动读取
    official: true,
    source: "CodeBuddy 云端接口 + ~/.workbuddy/workbuddy.db",
    detected: true,
    windows: [
      { name: "积分余额", pct: null, credits: "1,608.58", reset: "实时余额" },
    ],
    stats: {
      day:  { total: "0", peak: "—", task: "—", streakNow: "0 天", streakMax: "9 天", sessions: "0 次" },
      week: { total: "8.6 万", peak: "4.4 万", task: "31 分钟", streakNow: "0 天", streakMax: "9 天", sessions: "2 次" },
      all:  { total: "427 万", peak: "4.4 万", task: "1.8 小时", streakNow: "0 天", streakMax: "9 天", sessions: "73 次" },
    },
    todaySub: "积分余额 1,608.58 · 实时",
    heatSeed: 53,
  },
  /* 以下 agent 本机无数据，适配器存在但不展示 */
  { id: "claude", name: "Claude Code", brand: "--brand-claude", detected: false },
  { id: "gemini", name: "Gemini CLI", brand: "--brand-gemini", detected: false },
  { id: "copilot", name: "Copilot CLI", brand: "--brand-copilot", detected: false },
  { id: "opencode", name: "OpenCode", brand: "--brand-opencode", detected: false },
];

/* ---------- 图标：Codex 用 OpenAI 官方 logo，Qoder/WorkBuddy 用真实应用图标 png ---------- */
const ICONS = {
  codex: '<svg viewBox="0 0 24 24" fill="currentColor"><path d="M22.2819 9.8211a5.9847 5.9847 0 0 0-.5157-4.9108 6.0462 6.0462 0 0 0-6.5098-2.9A6.0651 6.0651 0 0 0 4.9807 4.1818a5.9847 5.9847 0 0 0-3.9977 2.9 6.0462 6.0462 0 0 0 .7427 7.0966 5.98 5.98 0 0 0 .511 4.9107 6.051 6.051 0 0 0 6.5146 2.9001A5.9847 5.9847 0 0 0 13.2599 24a6.0557 6.0557 0 0 0 5.7718-4.2058 5.9894 5.9894 0 0 0 3.9977-2.9001 6.0557 6.0557 0 0 0-.7475-7.073zM13.2599 22.4301a4.4755 4.4755 0 0 1-2.8764-1.04l.1419-.0804 4.7783-2.7582a.7948.7948 0 0 0 .3927-.6813v-6.7369l2.02 1.1686a.071.071 0 0 1 .038.052v5.5826a4.504 4.504 0 0 1-4.4945 4.4944zm-9.6607-4.1254a4.4708 4.4708 0 0 1-.5346-3.0137l.142.0852 4.783 2.7582a.7712.7712 0 0 0 .7806 0l5.8428-3.3685v2.3324a.0804.0804 0 0 1-.0332.0615L9.74 19.9502a4.4992 4.4992 0 0 1-6.1408-1.6464zM2.3408 7.8956a4.485 4.485 0 0 1 2.3655-1.9728V11.6a.7664.7664 0 0 0 .3879.6765l5.8144 3.3543-2.0201 1.1685a.0757.0757 0 0 1-.071 0l-4.8303-2.7865A4.504 4.504 0 0 1 2.3408 7.872zm16.5963 3.8558L13.1038 8.364 15.1192 7.2a.0757.0757 0 0 1 .071 0l4.8303 2.7913a4.4944 4.4944 0 0 1-.6765 8.1042v-5.6772a.79.79 0 0 0-.407-.667zm2.0107-3.0231l-.142-.0852-4.7735-2.7818a.7759.7759 0 0 0-.7854 0L9.409 9.2297V6.8974a.0662.0662 0 0 1 .0284-.0615l4.8303-2.7866a4.4992 4.4992 0 0 1 6.6802 4.66zM8.3065 12.863l-2.02-1.1638a.0804.0804 0 0 1-.038-.0567V6.0742a4.4992 4.4992 0 0 1 7.3757-3.4537l-.142.0805L8.704 5.459a.7948.7948 0 0 0-.3927.6813zm1.0976-2.3654l2.602-1.4998 2.6069 1.4998v2.9994l-2.5974 1.4997-2.6067-1.4997Z"/></svg>',
};

/* agent 图标 HTML：有真实应用图标用 <img>，否则用品牌 logo SVG */
function agentIconHTML(a, cls = "agent-icon") {
  if (a.iconImg) {
    return `<div class="${cls} icon-img"><img src="${a.iconImg}" alt="${a.name}"></div>`;
  }
  const bg = a.id === "codex" ? "#000" : `rgb(var(${a.brand}))`;
  return `<div class="${cls}" style="background: ${bg}">${ICONS[a.id] || ""}</div>`;
}

const STAT_KEYS = [
  ["total", "Token 总量"], ["peak", "峰值 Token"], ["task", "最长任务"],
  ["streakNow", "当前连续"], ["streakMax", "最长连续"], ["sessions", "会话数"],
];

/* ---------- 工具 ---------- */
const $ = (s) => document.querySelector(s);
const brandColor = (agent) =>
  getComputedStyle(document.documentElement).getPropertyValue(agent.brand).trim();

function tintFor(pct) {
  const css = getComputedStyle(document.documentElement);
  const token = pct >= 90 ? "--danger" : pct >= 65 ? "--warn" : "--ok";
  return css.getPropertyValue(token).trim();
}

/* 环形进度 SVG */
function ringSVG(size, stroke, pct, colorRGB) {
  const r = (size - stroke) / 2;
  const c = 2 * Math.PI * r;
  const off = c * (1 - pct / 100);
  const half = size / 2;
  return `
    <circle class="ring-track" cx="${half}" cy="${half}" r="${r}" fill="none" stroke-width="${stroke}"/>
    <circle cx="${half}" cy="${half}" r="${r}" fill="none"
      stroke="rgb(${colorRGB})" stroke-width="${stroke}" stroke-linecap="round"
      stroke-dasharray="${c}" stroke-dashoffset="${off}"
      transform="rotate(-90 ${half} ${half})"
      style="transition: stroke-dashoffset .8s cubic-bezier(.32,.72,0,1), stroke .3s"/>`;
}

function worstAgent() {
  const rated = AGENTS.filter((a) => a.detected && a.windows?.some((w) => w.pct != null))
    .map((a) => ({ a, pct: Math.max(...a.windows.filter((w) => w.pct != null).map((w) => w.pct)) }));
  return rated.sort((x, y) => y.pct - x.pct)[0];
}

function moodText(pct) {
  if (pct >= 90) return "额度告急，注意节流";
  if (pct >= 65) return "用量偏高，留意重置";
  return "运行状态稳定";
}

/* ---------- 菜单栏 & 英雄卡 ---------- */
function renderMenubar() {
  const { a, pct } = worstAgent();
  $("#menubarRing").innerHTML = ringSVG(18, 3, pct, tintFor(pct));
  $("#menubarPct").textContent = `${pct}%`;
  $("#statusItem").title = `Agent Pulse：${a.name} 已用 ${pct}%`;
}

function renderHero() {
  const { a, pct } = worstAgent();
  const win = a.windows.filter((w) => w.pct != null).reduce((m, w) => (w.pct > m.pct ? w : m));
  $("#heroRing").innerHTML = ringSVG(92, 8, pct, tintFor(pct));
  $("#heroPct").innerHTML = `${pct}<small>%</small>`;
  $("#heroEyebrow").textContent = `最紧张额度 · ${a.name.toUpperCase()}`;
  $("#heroTitle").textContent = moodText(pct);
  $("#heroDesc").textContent = `${win.name}已用 ${pct}% · ${win.reset}`;
}

/* ---------- Agent 列表 ---------- */
function renderAgentList() {
  const list = $("#agentList");
  list.innerHTML = AGENTS.filter((a) => a.detected)
    .map((a) => {
      let meter, sub;
      if (a.pending) {
        meter = `<span class="pending-tag">待接入</span>`;
        sub = a.todaySub;
      } else {
        const rated = a.windows.filter((w) => w.pct != null);
        if (rated.length) {
          const top = rated.reduce((m, w) => (w.pct > m.pct ? w : m));
          const rings = rated
            .map((w) => `<svg width="26" height="26" viewBox="0 0 26 26">${ringSVG(26, 3.4, w.pct, tintFor(w.pct))}</svg>`)
            .join("");
          meter = `${rings}<span class="agent-pct">${top.pct}%</span>`;
          sub = `${a.todaySub} · ${top.reset}`;
        } else {
          const cw = a.windows.find((w) => w.credits);
          meter = `<span class="agent-pct credits">${cw ? cw.credits : "—"}</span>`;
          sub = a.todaySub;
        }
      }
      return `
      <div class="agent-row" data-agent="${a.id}">
        ${agentIconHTML(a)}
        <div class="agent-main">
          <div class="agent-name">${a.name}${a.est ? '<span class="badge-est">估算</span>' : ""}</div>
          <div class="agent-sub">${sub}</div>
        </div>
        <div class="agent-meter">${meter}</div>
        <svg class="chevron" width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.6" stroke-linecap="round" stroke-linejoin="round"><polyline points="9 18 15 12 9 6"/></svg>
      </div>`;
    })
    .join("");

  list.querySelectorAll(".agent-row").forEach((row) =>
    row.addEventListener("click", () => openDetail(row.dataset.agent))
  );
}

/* ---------- 详情页 ---------- */
let currentAgent = AGENTS[0];
let currentSeg = "day";

/* 面板高度跟随当前页面，避免被最高页面撑出空白 */
function syncPanelHeight() {
  const page = { home: "#pageHome", detail: "#pageDetail", settings: "#pageSettings" }[$("#pages").dataset.page];
  $("#pages").style.height = Math.min($(page).scrollHeight, 640) + "px";
}

function goPage(name) {
  $("#pages").dataset.page = name;
  syncPanelHeight();
}

function openDetail(id) {
  currentAgent = AGENTS.find((a) => a.id === id);
  renderDetail();
  goPage("detail");
}

function renderDetail() {
  const a = currentAgent;
  $("#detailNavTitle").textContent = a.name;
  $("#detailName").textContent = a.name;
  const planText = a.planAuto ? `${a.plan} 订阅（自动识别）` : `订阅${a.plan}`;
  $("#detailPlan").textContent = a.pending
    ? "已安装 · 用量数据待接入"
    : `${planText} · ${a.official ? "官方额度数据" : "本地日志统计"}`;
  $("#detailIconWrap").innerHTML = agentIconHTML(a, "agent-icon detail-icon");

  if (a.pending) {
    $("#windowGrid").innerHTML = `
      <div class="card window-card pending-card" style="grid-column: 1 / -1">
        <div class="win-name">暂无可读的用量数据</div>
        <div class="win-reset">检测到应用已安装，但本地目录中尚未找到用量日志，后续版本接入</div>
      </div>`;
  } else {
    $("#windowGrid").innerHTML = a.windows
      .map((w) => {
        if (w.pct == null) {
          return `
      <div class="card window-card">
        <div class="credits-big">${w.credits}</div>
        <div class="win-name">${w.name}</div>
        <div class="win-reset">${w.reset}</div>
      </div>`;
        }
        return `
      <div class="card window-card">
        <div class="ring-wrap">
          <svg width="72" height="72" viewBox="0 0 72 72">${ringSVG(72, 7, w.pct, tintFor(w.pct))}</svg>
          <div class="ring-center">${w.pct}%</div>
        </div>
        <div class="win-name">${w.name}${a.official ? "" : " ≈"}</div>
        <div class="win-reset">${w.reset}</div>
      </div>`;
      })
      .join("");
  }

  renderStats();
  renderHeatmap();
}

function renderStats() {
  const s = currentAgent.stats?.[currentSeg];
  if (!s) {
    $("#statGrid").innerHTML = `<div class="stat-cell" style="grid-column: 1 / -1"><div class="k">暂无统计数据</div></div>`;
    return;
  }
  $("#statGrid").innerHTML = STAT_KEYS.map(
    ([k, label]) => `<div class="stat-cell"><div class="v">${s[k]}</div><div class="k">${label}</div></div>`
  ).join("");
}

/* 伪随机热力图（种子固定，同 agent 稳定） */
function renderHeatmap() {
  const a = currentAgent;
  document.documentElement.style.setProperty("--hm", `var(${a.brand})`);
  let seed = a.heatSeed;
  const rand = () => (seed = (seed * 9301 + 49297) % 233280) / 233280;
  const cells = [];
  for (let i = 0; i < 16 * 7; i++) {
    const v = rand();
    const lvl = v > 0.86 ? 4 : v > 0.68 ? 3 : v > 0.5 ? 2 : v > 0.34 ? 1 : 0;
    cells.push(`<i class="${lvl ? "l" + lvl : ""}"></i>`);
  }
  $("#heatmap").innerHTML = cells.join("");
}

/* ---------- 设置页：数据源（只展示检测到的 agent，订阅优先自动识别） ---------- */
function renderSources() {
  $("#sourceList").innerHTML = AGENTS.filter((a) => a.detected)
    .map((a) => {
      const planCell = a.planAuto
        ? `<span class="set-value auto-plan">${a.plan} · 自动识别</span>`
        : `<select class="pill">${a.planOptions
            .map((p) => `<option ${a.plan === p ? "selected" : ""}>${p}</option>`)
            .join("")}</select>`;
      return `
    <div class="set-row">
      ${agentIconHTML(a, "set-ic")}
      <div class="set-label">${a.name}<small>${a.source}</small></div>
      <span class="dot ${a.pending ? "off" : "ok"}"></span>
      ${planCell}
    </div>`;
    })
    .join("");
}

/* ---------- 交互绑定 ---------- */
function toast(msg) {
  const t = $("#toast");
  t.textContent = msg;
  t.classList.add("show");
  clearTimeout(t._h);
  t._h = setTimeout(() => t.classList.remove("show"), 1800);
}

$("#statusItem").addEventListener("click", () => {
  $("#panel").classList.toggle("hidden");
  $("#statusItem").classList.toggle("active");
});
$("#togglePanel").addEventListener("click", () => {
  $("#panel").classList.toggle("hidden");
  $("#statusItem").classList.toggle("active");
});

$("#settingsBtn").addEventListener("click", () => {
  renderSources();
  goPage("settings");
});
document.querySelectorAll("[data-back]").forEach((b) =>
  b.addEventListener("click", () => goPage("home"))
);

$("#refreshBtn").addEventListener("click", function () {
  this.classList.add("spinning");
  $("#syncText").textContent = "正在同步…";
  setTimeout(() => {
    this.classList.remove("spinning");
    $("#syncText").textContent = "同步于 刚刚";
    toast("已刷新全部 Agent 用量");
  }, 900);
});

$("#statSeg").addEventListener("click", (e) => {
  const btn = e.target.closest("button");
  if (!btn) return;
  currentSeg = btn.dataset.seg;
  $("#statSeg").querySelectorAll("button").forEach((b) => b.classList.toggle("on", b === btn));
  renderStats();
});

/* 菜单栏显示选项：动态插入所有识别到的 agent */
function populateMenubarModes() {
  const sel = $("#menubarMode");
  AGENTS.filter((a) => a.detected).forEach((a) => {
    const opt = document.createElement("option");
    opt.value = `agent:${a.id}`;
    opt.textContent = `仅 ${a.name}`;
    sel.insertBefore(opt, sel.querySelector('option[value="tokens"]'));
  });
}

$("#menubarMode").addEventListener("change", (e) => {
  const v = e.target.value;
  if (v === "tokens") {
    $("#menubarRing").innerHTML = "";
    $("#menubarPct").textContent = "0";
  } else if (v.startsWith("agent:")) {
    const a = AGENTS.find((x) => x.id === v.slice(6));
    const rated = a.windows.filter((w) => w.pct != null);
    if (rated.length) {
      const pct = Math.max(...rated.map((w) => w.pct));
      $("#menubarRing").innerHTML = ringSVG(18, 3, pct, tintFor(pct));
      $("#menubarPct").textContent = `${pct}%`;
    } else {
      // 无百分比额度的 agent（如 WorkBuddy）显示 credits 数
      const cw = a.windows.find((w) => w.credits);
      $("#menubarRing").innerHTML = "";
      $("#menubarPct").textContent = cw ? cw.credits : "—";
    }
  } else {
    renderMenubar();
  }
  toast("菜单栏显示方式已更新");
});

$("#themeToggle").addEventListener("click", () => {
  const dark = document.body.classList.toggle("dark");
  $("#themeLabel").textContent = dark ? "浅色模式" : "深色模式";
  renderAll();
});

$("#quitBtn").addEventListener("click", () => toast("演示：这里会彻底退出 Agent Pulse"));

/* 时钟 */
function tickClock() {
  const d = new Date();
  const wd = ["周日", "周一", "周二", "周三", "周四", "周五", "周六"][d.getDay()];
  $("#clock").textContent =
    `${d.getMonth() + 1}月${d.getDate()}日 ${wd} ` +
    `${String(d.getHours()).padStart(2, "0")}:${String(d.getMinutes()).padStart(2, "0")}`;
}
setInterval(tickClock, 10_000);

/* ---------- 启动 ---------- */
function renderAll() {
  renderMenubar();
  renderHero();
  renderAgentList();
  renderDetail();
  renderSources();
  syncPanelHeight();
}
populateMenubarModes();
tickClock();
renderAll();
