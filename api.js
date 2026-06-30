/* ================================================================
   frontend/js/api.js
   Shared utilities: token storage, API fetch wrapper, nav init.
   Include this via <script src="js/api.js"></script>
   in EVERY app page (recommend, catalog, wardrobe, history).
   Do NOT include in login.html or signup.html.
   ================================================================

   HOW JWT FIXES THE "LOGIN REQUIRED" BUG:
   ─────────────────────────────────────────
   Old code used Flask session cookies. Browsers BLOCK cookies
   when the page is on a different origin/port to the server
   (e.g. Live Server port 5500 vs Flask port 5000). That is
   why you kept getting "login required" after redirecting.

   JWT tokens are stored in localStorage and sent in an
   Authorization header — headers are NEVER blocked by CORS.
   So the fix is complete and permanent.
   ================================================================ */

/* ── SERVER URL ────────────────────────────────────────────────
   If you change the port in app.py, update this line too.      */
const API = "http://localhost:5000/api";


/* ── TOKEN HELPERS ─────────────────────────────────────────── */

/** Save token + username after a successful login. */
function saveAuth(token, username) {
  localStorage.setItem("ss_token",    token);
  localStorage.setItem("ss_username", username);
}

/** Get the stored JWT token (or null if not logged in). */
function getToken() { return localStorage.getItem("ss_token"); }

/** Get the stored username. */
function getUsername() { return localStorage.getItem("ss_username") || ""; }

/** Remove stored credentials (used on logout). */
function clearAuth() {
  localStorage.removeItem("ss_token");
  localStorage.removeItem("ss_username");
}


/* ── API FETCH WRAPPER ─────────────────────────────────────────
   Always sends the JWT token in the Authorization header.
   Usage:
     const res  = await apiFetch("/wardrobe");
     const data = await res.json();

   To send a body (POST/DELETE):
     const res = await apiFetch("/wardrobe", {
       method: "POST",
       body: { item_id: 5 }     ← plain object, NOT JSON.stringify()
     });
   ─────────────────────────────────────────────────────────── */
async function apiFetch(path, opts = {}) {
  const headers = { "Content-Type": "application/json" };
  const token   = getToken();
  if (token) headers["Authorization"] = "Bearer " + token;

  const res = await fetch(API + path, {
    method:  opts.method || "GET",
    headers,
    body:    opts.body ? JSON.stringify(opts.body) : undefined,
  });
  return res;
}


/* ── AUTH GUARD ────────────────────────────────────────────────
   Call at the top of every app page script.
   Redirects to login.html if no token is found or token is bad.
   Usage at top of page:
     await guardLogin();
   ─────────────────────────────────────────────────────────── */
async function guardLogin() {
  if (!getToken()) {
    window.location.href = "login.html";
    return;
  }
  // Verify with server (catches expired tokens)
  try {
    const res = await apiFetch("/me");
    if (!res.ok) { clearAuth(); window.location.href = "login.html"; }
  } catch {
    // Server unreachable — still let them in if token exists
  }
}


/* ── LOGOUT ── */
function logout() {
  clearAuth();
  window.location.href = "login.html";
}


/* ── NAV INIT ──────────────────────────────────────────────────
   Call after guardLogin() in every app page.
   Pass the current HTML filename so the right nav link is bold.
   Usage:
     initNav("recommend.html");
   ─────────────────────────────────────────────────────────── */
function initNav(activePage) {
  // Show username
  const el = document.getElementById("nav-username");
  if (el) el.textContent = "Hi, " + getUsername();

  // Highlight active link
  document.querySelectorAll(".nav-links a[data-page]").forEach(a => {
    if (a.dataset.page === activePage) a.classList.add("active-nav");
  });

  // Mobile hamburger
  const toggle = document.getElementById("nav-toggle");
  const links  = document.querySelector(".nav-links");
  if (toggle && links) {
    toggle.addEventListener("click", () => links.classList.toggle("open"));
  }
}


/* ── ALERT HELPER ──────────────────────────────────────────────
   Shows a temporary alert inside an element with the given id.
   type: "error" | "success" | "info"
   ─────────────────────────────────────────────────────────── */
function showAlert(elementId, message, type = "error") {
  const el = document.getElementById(elementId);
  if (!el) return;
  el.textContent = message;
  el.className   = `alert alert-${type} show`;
  clearTimeout(el._timer);
  el._timer = setTimeout(() => el.classList.remove("show"), 5000);
}