/* =============================================================
   js/auth.js  —  Shared authentication utilities
   Include this script in EVERY app page (not login/signup).

   HOW JWT WORKS IN THIS APP:
   - When the user logs in, the server returns a "token" (a long string).
   - We save that token in localStorage (it stays even after closing browser).
   - Every API call sends the token in an Authorization header.
   - The server checks the token to know who is making the request.
   - This is why the "login required" bug from before is now fixed —
     cookies were blocked cross-origin, but headers never are.
   ============================================================= */

/* ── WHERE YOUR FLASK SERVER RUNS ───────────────────────────
   If you change the port in app.py, update this too.         */
const API_BASE = "http://localhost:5000/api";

/* ── TOKEN STORAGE ── */
function saveToken(token, username) {
  localStorage.setItem("ss_token",    token);
  localStorage.setItem("ss_username", username);
}
function getToken()    { return localStorage.getItem("ss_token"); }
function getUsername() { return localStorage.getItem("ss_username"); }
function clearToken()  { localStorage.removeItem("ss_token"); localStorage.removeItem("ss_username"); }

/* ── API FETCH HELPER ───────────────────────────────────────
   Use this instead of plain fetch() so the token is always
   included automatically in every request.
   Usage:
     const data = await apiFetch("/items?category=Top");
     const data = await apiFetch("/wardrobe", { method:"POST", body:{item_id:3} });
   ────────────────────────────────────────────────────────── */
async function apiFetch(path, options = {}) {
  const token = getToken();
  const headers = { "Content-Type": "application/json" };
  if (token) headers["Authorization"] = "Bearer " + token;

  const res = await fetch(API_BASE + path, {
    ...options,
    headers,
    body: options.body ? JSON.stringify(options.body) : undefined
  });
  return res;   // caller checks res.ok and calls res.json()
}

/* ── GUARD: redirect to login if not logged in ──────────────
   Call this at the top of every app page's script.           */
async function requireLogin() {
  const token = getToken();
  if (!token) {
    window.location.href = "login.html";
    return false;
  }
  // Verify token is still valid with the server
  try {
    const res = await apiFetch("/me");
    if (!res.ok) {
      clearToken();
      window.location.href = "login.html";
      return false;
    }
    return true;
  } catch {
    // Server not reachable — still let them in (they have a token)
    return true;
  }
}

/* ── LOGOUT ── */
async function logout() {
  clearToken();
  window.location.href = "login.html";
}

/* ── POPULATE NAV ───────────────────────────────────────────
   Call this in every app page to show the username and
   highlight which nav link is currently active.
   Pass the filename of the current page, e.g. "recommend.html"
   ────────────────────────────────────────────────────────── */
function initNav(activePage) {
  const usernameEl = document.getElementById("nav-username");
  if (usernameEl) usernameEl.textContent = "Hi, " + (getUsername() || "");

  // Highlight active nav link
  document.querySelectorAll(".nav-links a[data-page]").forEach(link => {
    if (link.dataset.page === activePage) link.classList.add("active-nav");
  });

  // Mobile hamburger toggle
  const toggle = document.getElementById("nav-toggle");
  const links  = document.querySelector(".nav-links");
  if (toggle && links) {
    toggle.addEventListener("click", () => links.classList.toggle("open"));
  }
}

/* ── ALERT HELPER ── */
function showAlert(elementId, message, type = "error") {
  const el = document.getElementById(elementId);
  if (!el) return;
  el.textContent = message;
  el.className = `alert alert-${type} show`;
  setTimeout(() => el.classList.remove("show"), 4500);
}