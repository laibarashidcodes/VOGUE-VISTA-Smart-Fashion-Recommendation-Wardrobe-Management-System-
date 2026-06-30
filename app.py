# ==============================================================
# app.py  —  StyleSync Flask Backend
# ==============================================================
#
# WHY JWT INSTEAD OF SESSION COOKIES?
#   Flask sessions use cookies. When your HTML files are opened
#   directly in a browser (file:// or Live Server on a different
#   port) the browser blocks cross-origin cookies — that is why
#   login worked but every other page kept saying "please log in".
#   JWT tokens are stored in localStorage instead, so they travel
#   in an Authorization header and are never blocked.
#
# HOW TO RUN:
#   1. Fill in backend/.env  (DB password + API keys)
#   2. cd backend
#   3. pip install -r requirements.txt
#   4. python app.py
#   Server starts at  http://localhost:5000
# ==============================================================

from flask import Flask, request, jsonify
from flask_cors import CORS
import mysql.connector
import bcrypt
import requests
import jwt          # PyJWT  — signs tokens
import os
import datetime
from dotenv import load_dotenv
from functools import wraps

load_dotenv()   # reads backend/.env

app = Flask(__name__)

# ------------------------------------------------------------------
# CONFIG  — all sensitive values come from .env (never hardcode!)
# ------------------------------------------------------------------
JWT_SECRET  = os.getenv("JWT_SECRET",  "CHANGE_THIS_JWT_SECRET_123!")
# ^^^ CHANGE THIS in .env — any long random string

DB_HOST     = os.getenv("DB_HOST",     "localhost")
DB_USER = "root"
DB_PASSWORD = ""         # your MySQL password
DB_NAME     = os.getenv("DB_NAME",     "Vogue_Vista")

# HOW TO GET YOUR FREE WEATHER KEY:
#   1. Go to https://openweathermap.org/
#   2. Sign Up (free) → verify email
#   3. Log in → click your name (top right) → "My API keys"
#   4. Copy the "Default" key
#   5. Paste it in backend/.env as:  WEATHER_API_KEY=xxxxxxxxxxxx
#   NOTE: New keys take ~10 minutes to activate!
WEATHER_KEY = os.getenv("WEATHER_API_KEY", "cecb51fcaefa94b461d058b7a1f51eff")

# ------------------------------------------------------------------
# CORS — allow the frontend (any localhost port) to call this API
# ------------------------------------------------------------------
CORS(app, resources={r"/api/*": {"origins": "*"}})
# origins="*" is fine here because we authenticate via JWT header,
# not via cookies, so there is no CSRF risk.


# ==============================================================
# DATABASE HELPER
# ==============================================================
def get_db():
    try:
        return mysql.connector.connect(
            host=DB_HOST,
            user=DB_USER,
            password=DB_PASSWORD,
            database=DB_NAME,
            port=3306,
            autocommit=True
        )
    except mysql.connector.Error as err:
        print("DATABASE CONNECTION ERROR:")
        print(err)
        raise

# ==============================================================
# JWT HELPERS
# ==============================================================
def make_token(user_id, username):
    """Create a signed JWT that expires in 7 days."""
    payload = {
        "user_id":  user_id,
        "username": username,
        # token expires 7 days from now
        "exp": datetime.datetime.utcnow() + datetime.timedelta(days=7)
    }
    return jwt.encode(payload, JWT_SECRET, algorithm="HS256")


def token_required(f):
    """
    Decorator — put @token_required above any route that needs login.
    The frontend sends the token in the header:
        Authorization: Bearer <token>
    If the token is missing or invalid, we return 401 Unauthorized.
    """
    @wraps(f)
    def decorated(*args, **kwargs):
        auth_header = request.headers.get("Authorization", "")
        if not auth_header.startswith("Bearer "):
            return jsonify({"error": "Login required"}), 401
        token = auth_header.split(" ", 1)[1]
        try:
            payload = jwt.decode(token, JWT_SECRET, algorithms=["HS256"])
        except jwt.ExpiredSignatureError:
            return jsonify({"error": "Session expired — please log in again"}), 401
        except jwt.InvalidTokenError:
            return jsonify({"error": "Invalid token — please log in again"}), 401
        # Attach user info to the request so route functions can use it
        request.user_id  = payload["user_id"]
        request.username = payload["username"]
        return f(*args, **kwargs)
    return decorated


# ==============================================================
# ROUTE — Signup
# POST /api/signup
# Body JSON: { username, email, password }
# ==============================================================
@app.route("/api/signup", methods=["POST"])
def signup():
    data = request.get_json() or {}
    username = (data.get("username") or "").strip()
    email    = (data.get("email")    or "").strip().lower()
    password = (data.get("password") or "").strip()

    # --- Validation ---
    if not username or not email or not password:
        return jsonify({"error": "All fields are required"}), 400
    if len(username) < 3:
        return jsonify({"error": "Username must be at least 3 characters"}), 400
    if "@" not in email or "." not in email:
        return jsonify({"error": "Enter a valid email address"}), 400
    if len(password) < 6:
        return jsonify({"error": "Password must be at least 6 characters"}), 400

    # Hash password with bcrypt (never store plain text!)
    hashed = bcrypt.hashpw(password.encode(), bcrypt.gensalt()).decode()

    db = get_db(); cur = db.cursor()
    try:
        cur.execute(
            "INSERT INTO users (username, email, password_hash) VALUES (%s,%s,%s)",
            (username, email, hashed)
        )
        return jsonify({"message": "Account created! Please log in."}), 201
    except mysql.connector.errors.IntegrityError as e:
        msg = "Username already taken" if "username" in str(e) else "Email already registered"
        return jsonify({"error": msg}), 409
    finally:
        cur.close(); db.close()


# ==============================================================
# ROUTE — Login
# POST /api/login
# Body JSON: { email, password }
# Returns: { token, username, user_id }
# ==============================================================
@app.route("/api/login", methods=["POST"])
def login():
    data = request.get_json() or {}
    email    = (data.get("email")    or "").strip().lower()
    password = (data.get("password") or "").strip()

    if not email or not password:
        return jsonify({"error": "Email and password are required"}), 400

    db = get_db(); cur = db.cursor(dictionary=True)
    try:
        cur.execute("SELECT * FROM users WHERE email = %s", (email,))
        user = cur.fetchone()
        if not user:
            return jsonify({"error": "No account found with that email"}), 404
        if not bcrypt.checkpw(password.encode(), user["password_hash"].encode()):
            return jsonify({"error": "Incorrect password"}), 401

        token = make_token(user["user_id"], user["username"])
        return jsonify({
            "token":    token,
            "username": user["username"],
            "user_id":  user["user_id"]
        }), 200
    finally:
        cur.close(); db.close()


# ==============================================================
# ROUTE — Verify token (used by pages on load)
# GET /api/me
# Header: Authorization: Bearer <token>
# ==============================================================
@app.route("/api/me", methods=["GET"])
@token_required
def me():
    return jsonify({
        "logged_in": True,
        "user_id":   request.user_id,
        "username":  request.username
    }), 200


# ==============================================================
# ROUTE — Get live weather
# GET /api/weather?city=London
# ==============================================================
@app.route("/api/weather", methods=["GET"])
@token_required
def weather():
    city = (request.args.get("city") or "").strip()
    if not city:
        return jsonify({"error": "City name is required"}), 400

    url = (f"https://api.openweathermap.org/data/2.5/weather"
           f"?q={city}&units=metric&appid={WEATHER_KEY}")
    try:
        r = requests.get(url, timeout=5)
        if r.status_code == 404:
            return jsonify({"error": "City not found — check spelling"}), 404
        if r.status_code == 401:
            return jsonify({"error": "Invalid weather API key — check your .env file"}), 401
        w = r.json()
        return jsonify({
            "city":        w["name"],
            "country":     w["sys"]["country"],
            "temp_c":      round(w["main"]["temp"]),
            "feels_like":  round(w["main"]["feels_like"]),
            "description": w["weather"][0]["description"].title(),
            "is_raining":  "rain" in w["weather"][0]["main"].lower()
        }), 200
    except requests.exceptions.ConnectionError:
        return jsonify({"error": "Cannot reach weather service"}), 503


# ==============================================================
# ROUTE — Browse catalog
# GET /api/items?category=Top&style=casual
# ==============================================================
@app.route("/api/items", methods=["GET"])
@token_required
def get_items():
    cat   = request.args.get("category") or ""
    style = request.args.get("style")    or ""

    db = get_db(); cur = db.cursor(dictionary=True)
    try:
        q = """
            SELECT ci.item_id, ci.item_name, ci.fabric_weight, ci.style_type,
                   ci.min_temp_c, ci.max_temp_c, ci.is_waterproof, ci.image_filename,
                   cc.category_name,
                   co.color_name, co.color_hex, co.color_family
            FROM   clothing_items ci
            JOIN   clothing_categories cc ON ci.category_id = cc.category_id
            JOIN   colors co              ON ci.color_id    = co.color_id
            WHERE  1=1
        """
        params = []
        if cat:   q += " AND cc.category_name = %s"; params.append(cat)
        if style: q += " AND ci.style_type = %s";    params.append(style)
        q += " ORDER BY cc.category_name, ci.item_name"
        cur.execute(q, params)
        return jsonify(cur.fetchall()), 200
    finally:
        cur.close(); db.close()


# ==============================================================
# ROUTE — Recommend an outfit
# POST /api/recommend
# Body JSON: { city, event_type, skin_tone }
# ==============================================================
@app.route("/api/recommend", methods=["POST"])
@token_required
def recommend():
    data       = request.get_json() or {}
    city       = (data.get("city")       or "").strip()
    event_type = (data.get("event_type") or "").strip()
    skin_tone  = (data.get("skin_tone")  or "").strip()  # fair/medium/olive/deep

    if not city or not event_type:
        return jsonify({"error": "City and event type are required"}), 400

    # --- 1. Get weather ---
    url = (f"https://api.openweathermap.org/data/2.5/weather"
           f"?q={city}&units=metric&appid={WEATHER_KEY}")
    try:
        r = requests.get(url, timeout=5)
        if r.status_code != 200:
            return jsonify({"error": "Could not fetch weather for that city"}), 400
        w           = r.json()
        temp_c      = round(w["main"]["temp"])
        weather_desc = w["weather"][0]["description"].title()
        is_raining  = "rain" in w["weather"][0]["main"].lower()
    except Exception:
        return jsonify({"error": "Weather service unavailable"}), 503

    db = get_db(); cur = db.cursor(dictionary=True)
    try:
        uid = request.user_id

        # --- 2. Get skin-tone preferred color families if skin tone given ---
        preferred_families = []
        if skin_tone:
            cur.execute("""
                SELECT preferred_color_family
                FROM   skin_tone_colors
                WHERE  skin_tone = %s
            """, (skin_tone,))
            preferred_families = [row["preferred_color_family"] for row in cur.fetchall()]

        # --- 3. Check if user has wardrobe items ---
        cur.execute("SELECT COUNT(*) AS cnt FROM user_wardrobe WHERE user_id=%s", (uid,))
        wardrobe_count = cur.fetchone()["cnt"]

        waterproof_clause = "AND ci.is_waterproof = TRUE" if is_raining else ""

        outfit = {}
        categories = ["Top", "Bottom", "Outerwear", "Footwear", "Accessory"]

        for cat in categories:
            # Base query — wardrobe items preferred, else full catalog
            if wardrobe_count > 0:
                source_join  = "JOIN user_wardrobe uw ON ci.item_id=uw.item_id AND uw.user_id=%s"
                source_param = [uid]
            else:
                source_join  = ""
                source_param = []

            # Try skin-tone colour preference first
            item = None
            if preferred_families:
                families_placeholder = ",".join(["%s"] * len(preferred_families))
                q = f"""
                    SELECT ci.item_id, ci.item_name, ci.style_type, ci.fabric_weight,
                           ci.min_temp_c, ci.max_temp_c, ci.is_waterproof, ci.image_filename,
                           co.color_name, co.color_hex, co.color_id, co.color_family,
                           cc.category_name
                    FROM   clothing_items ci
                    JOIN   clothing_categories cc ON ci.category_id=cc.category_id
                    JOIN   colors co              ON ci.color_id=co.color_id
                    {source_join}
                    WHERE  cc.category_name=%s
                      AND  ci.style_type=%s
                      AND  ci.min_temp_c<=%s AND ci.max_temp_c>=%s
                      AND  co.color_family IN ({families_placeholder})
                      {waterproof_clause}
                    ORDER BY RAND() LIMIT 1
                """
                params = source_param + [cat, event_type, temp_c, temp_c] + preferred_families
                cur.execute(q, params)
                item = cur.fetchone()

            # Fallback: ignore skin-tone filter
            if not item:
                q = f"""
                    SELECT ci.item_id, ci.item_name, ci.style_type, ci.fabric_weight,
                           ci.min_temp_c, ci.max_temp_c, ci.is_waterproof, ci.image_filename,
                           co.color_name, co.color_hex, co.color_id, co.color_family,
                           cc.category_name
                    FROM   clothing_items ci
                    JOIN   clothing_categories cc ON ci.category_id=cc.category_id
                    JOIN   colors co              ON ci.color_id=co.color_id
                    {source_join}
                    WHERE  cc.category_name=%s
                      AND  ci.style_type=%s
                      AND  ci.min_temp_c<=%s AND ci.max_temp_c>=%s
                      {waterproof_clause}
                    ORDER BY RAND() LIMIT 1
                """
                params = source_param + [cat, event_type, temp_c, temp_c]
                cur.execute(q, params)
                item = cur.fetchone()

            # Last resort: just match category + temperature
            if not item:
                q = f"""
                    SELECT ci.item_id, ci.item_name, ci.style_type, ci.fabric_weight,
                           ci.min_temp_c, ci.max_temp_c, ci.is_waterproof, ci.image_filename,
                           co.color_name, co.color_hex, co.color_id, co.color_family,
                           cc.category_name
                    FROM   clothing_items ci
                    JOIN   clothing_categories cc ON ci.category_id=cc.category_id
                    JOIN   colors co              ON ci.color_id=co.color_id
                    WHERE  cc.category_name=%s
                      AND  ci.min_temp_c<=%s AND ci.max_temp_c>=%s
                    ORDER BY RAND() LIMIT 1
                """
                cur.execute(q, [cat, temp_c, temp_c])
                item = cur.fetchone()

            if item:
                outfit[cat] = item

        # --- 4. Color compatibility check (Top vs Bottom) ---
        compat_note = None
        if "Top" in outfit and "Bottom" in outfit:
            c1, c2 = outfit["Top"]["color_id"], outfit["Bottom"]["color_id"]
            if c1 != c2:
                cur.execute("""
                    SELECT compatibility_score FROM color_compatibility
                    WHERE LEAST(color_id_1,color_id_2)    = LEAST(%s,%s)
                      AND GREATEST(color_id_1,color_id_2) = GREATEST(%s,%s)
                """, (c1, c2, c1, c2))
                row = cur.fetchone()
                if row:
                    compat_note = {3:"✅ Great color match!", 2:"👍 Good combo", 1:"⚠️ Okay combo — consider swapping"}.get(row["compatibility_score"])
                else:
                    compat_note = "💡 No rule defined for this color pair — try mixing neutrals"

        # --- 5. Log to outfit_history ---
        cur.execute("""
            INSERT INTO outfit_history
                  (user_id, event_type, skin_tone_used, weather_temp_c, weather_desc, city_searched)
            VALUES (%s,%s,%s,%s,%s,%s)
        """, (uid, event_type, skin_tone or None, temp_c, weather_desc, city))
        history_id = cur.lastrowid

        for item in outfit.values():
            cur.execute("INSERT INTO outfit_history_items (history_id, item_id) VALUES (%s,%s)",
                        (history_id, item["item_id"]))

        return jsonify({
            "weather":          {"city": city, "temp_c": temp_c, "description": weather_desc, "is_raining": is_raining},
            "event_type":       event_type,
            "skin_tone":        skin_tone,
            "outfit":           outfit,
            "compatibility_note": compat_note,
            "source":           "wardrobe" if wardrobe_count > 0 else "catalog"
        }), 200
    finally:
        cur.close(); db.close()


# ==============================================================
# ROUTE — View user's wardrobe
# GET /api/wardrobe
# ==============================================================
@app.route("/api/wardrobe", methods=["GET"])
@token_required
def get_wardrobe():
    db = get_db(); cur = db.cursor(dictionary=True)
    try:
        cur.execute("""
            SELECT ci.item_id, ci.item_name, ci.fabric_weight, ci.style_type,
                   ci.min_temp_c, ci.max_temp_c, ci.is_waterproof, ci.image_filename,
                   cc.category_name, co.color_name, co.color_hex
            FROM   user_wardrobe uw
            JOIN   clothing_items ci      ON uw.item_id    =ci.item_id
            JOIN   clothing_categories cc ON ci.category_id=cc.category_id
            JOIN   colors co              ON ci.color_id   =co.color_id
            WHERE  uw.user_id=%s
            ORDER BY cc.category_name, ci.item_name
        """, (request.user_id,))
        return jsonify(cur.fetchall()), 200
    finally:
        cur.close(); db.close()


# ==============================================================
# ROUTE — Add item to wardrobe
# POST /api/wardrobe   body: { item_id }
# ==============================================================
@app.route("/api/wardrobe", methods=["POST"])
@token_required
def add_to_wardrobe():
    item_id = (request.get_json() or {}).get("item_id")
    if not item_id:
        return jsonify({"error": "item_id is required"}), 400
    db = get_db(); cur = db.cursor()
    try:
        cur.execute("INSERT INTO user_wardrobe (user_id, item_id) VALUES (%s,%s)",
                    (request.user_id, item_id))
        return jsonify({"message": "Added to wardrobe"}), 201
    except mysql.connector.errors.IntegrityError:
        return jsonify({"error": "Already in your wardrobe"}), 409
    finally:
        cur.close(); db.close()


# ==============================================================
# ROUTE — Remove item from wardrobe
# DELETE /api/wardrobe/<item_id>
# ==============================================================
@app.route("/api/wardrobe/<int:item_id>", methods=["DELETE"])
@token_required
def remove_from_wardrobe(item_id):
    db = get_db(); cur = db.cursor()
    try:
        cur.execute("DELETE FROM user_wardrobe WHERE user_id=%s AND item_id=%s",
                    (request.user_id, item_id))
        return jsonify({"message": "Removed"}), 200
    finally:
        cur.close(); db.close()


# ==============================================================
# ROUTE — Outfit history
# GET /api/history
# ==============================================================
@app.route("/api/history", methods=["GET"])
@token_required
def get_history():
    db = get_db(); cur = db.cursor(dictionary=True)
    try:
        cur.execute("""
            SELECT history_id, event_type, skin_tone_used,
                   weather_temp_c, weather_desc, city_searched, recommended_at
            FROM   outfit_history
            WHERE  user_id=%s
            ORDER BY recommended_at DESC LIMIT 20
        """, (request.user_id,))
        return jsonify(cur.fetchall()), 200
    finally:
        cur.close(); db.close()


# ==============================================================
# ROUTE — Skin tones list
# GET /api/skin-tones
# ==============================================================
@app.route("/api/skin-tones", methods=["GET"])
def get_skin_tones():
    db = get_db(); cur = db.cursor(dictionary=True)
    try:
        cur.execute("SELECT DISTINCT skin_tone FROM skin_tone_colors ORDER BY skin_tone")
        return jsonify([r["skin_tone"] for r in cur.fetchall()]), 200
    finally:
        cur.close(); db.close()


if __name__ == "__main__":
    # debug=True → auto-reloads on code changes. Turn off before submitting.
    app.run(debug=True, port=5000)