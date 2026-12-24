#!/usr/bin/env python3
"""
MeowTok Web Patcher — Local browser UI to patch & download MeowTok.ipa without hassle.
Created by m3owmeres (@m3owmeres). GNU GPL v3.

Run: python meowtok-patcher/web_patcher.py
"""

import argparse
import atexit
import http.server
import json
import os
import re
import secrets
import shutil
import socketserver
import tempfile
import threading
import time
import urllib.parse
import uuid
import webbrowser
from pathlib import Path
from typing import Dict

from meowtok_patcher import (
    DEFAULT_DISPLAY_NAME,
    DEFAULT_GITHUB_REPO,
    MAX_DOWNLOAD_BYTES,
    download_file,
    fetch_github_releases,
    patch_ipa,
    pick_mod_asset,
)

JOBS: Dict[str, dict] = {}
JOBS_LOCK = threading.Lock()
JOB_SEMAPHORE = threading.BoundedSemaphore(value=2)
WORK_ROOT = Path(tempfile.mkdtemp(prefix="meowtok_web_"))
CSRF_TOKEN = secrets.token_urlsafe(32)
MAX_UPLOAD_BYTES = 1024 * 1024 * 1024  # 1 GiB
JOB_TTL_SECONDS = 3600


def _cleanup_work_root() -> None:
    shutil.rmtree(WORK_ROOT, ignore_errors=True)


atexit.register(_cleanup_work_root)


def _prune_old_jobs() -> None:
    now = time.time()
    stale = []
    with JOBS_LOCK:
        for jid, info in list(JOBS.items()):
            if (
                info.get("state") != "running"
                and info.get("downloading", 0) == 0
                and now - info.get("created_at", now) > JOB_TTL_SECONDS
            ):
                stale.append(jid)
                JOBS.pop(jid, None)
        # Cap total finished jobs retained on disk to avoid filling tmpfs under repeated builds.
        idle = [
            (info.get("created_at", 0.0), jid)
            for jid, info in JOBS.items()
            if info.get("state") != "running" and info.get("downloading", 0) == 0
        ]
        if len(idle) > 10:
            idle.sort()
            for _ts, jid in idle[: len(idle) - 10]:
                stale.append(jid)
                JOBS.pop(jid, None)
    for jid in stale:
        shutil.rmtree(WORK_ROOT / jid, ignore_errors=True)


def _safe_filename(name: str, fallback: str) -> str:
    base = os.path.basename((name or "").strip())
    clean = re.sub(r"[^A-Za-z0-9._-]", "_", base).lstrip(".")
    return clean[:120] if clean else fallback

HTML_PAGE = """<!doctype html>
<html lang="ru">
<head>
<meta charset="utf-8" />
<meta name="viewport" content="width=device-width, initial-scale=1" />
<title>MeowTok Patcher — by m3owmeres</title>
<style>
  :root {
    --bg: #0b0e17; --card: #131928; --border: #25304a;
    --accent: #a78bfa; --accent2: #f472b6; --text: #f1f5f9; --muted: #94a3b8;
    --ok: #34d399; --err: #f87171;
  }
  * { box-sizing: border-box; }
  body {
    margin: 0; font-family: -apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, sans-serif;
    background: radial-gradient(circle at top, #1b1635 0%, var(--bg) 55%);
    color: var(--text); min-height: 100vh; padding: 32px 16px;
  }
  .wrap { max-width: 720px; margin: 0 auto; }
  header { text-align: center; margin-bottom: 24px; }
  header h1 {
    margin: 0; font-size: 32px; letter-spacing: -0.5px;
    background: linear-gradient(90deg, var(--accent), var(--accent2));
    -webkit-background-clip: text; -webkit-text-fill-color: transparent;
  }
  header p { margin: 8px 0 0; color: var(--muted); font-size: 14px; }
  .card {
    background: var(--card); border: 1px solid var(--border);
    border-radius: 18px; padding: 22px; margin-bottom: 16px;
    box-shadow: 0 12px 40px rgba(0,0,0,0.35);
  }
  .card h2 { margin: 0 0 14px; font-size: 16px; color: #e2e8f0; }
  label { display: block; font-size: 13px; color: var(--muted); margin: 10px 0 6px; }
  input[type=text], input[type=url], input[type=file] {
    width: 100%; padding: 11px 13px; border-radius: 10px;
    border: 1px solid var(--border); background: #0d1220; color: var(--text);
    font-size: 14px;
  }
  .row { display: grid; grid-template-columns: 1fr 1fr; gap: 12px; }
  @media (max-width: 600px) { .row { grid-template-columns: 1fr; } }
  .check { display: flex; align-items: center; gap: 10px; margin-top: 14px; font-size: 14px; color: var(--text); }
  button.primary {
    width: 100%; padding: 14px; border: 0; border-radius: 12px; cursor: pointer;
    font-size: 16px; font-weight: 600; color: #0b0e17;
    background: linear-gradient(90deg, var(--accent), var(--accent2));
    transition: opacity .15s;
  }
  button.primary:disabled { opacity: 0.45; cursor: not-allowed; }
  .log {
    background: #080b12; border: 1px solid var(--border); border-radius: 12px;
    padding: 12px; font-family: ui-monospace, Consolas, monospace; font-size: 12px;
    color: #cbd5e1; max-height: 220px; overflow-y: auto; white-space: pre-wrap;
  }
  .bar { height: 8px; background: #1e293b; border-radius: 99px; overflow: hidden; margin: 12px 0; }
  .bar > div { height: 100%; width: 0%; background: linear-gradient(90deg, var(--accent), var(--accent2)); transition: width .2s; }
  .dl {
    display: inline-block; margin-top: 14px; padding: 13px 22px; border-radius: 12px;
    background: var(--ok); color: #052e16; font-weight: 700; text-decoration: none;
  }
  .err { color: var(--err); margin-top: 10px; font-size: 14px; }
  footer { text-align: center; color: var(--muted); font-size: 12px; margin-top: 24px; }
</style>
</head>
<body>
<div class="wrap">
  <header>
    <h1>MeowTok Patcher</h1>
    <p>Создатель: <b>m3owmeres</b> · Собери и скачай <code>MeowTok.ipa</code> без проблем</p>
  </header>

  <form id="patchForm" class="card">
    <h2>1. Исходный TikTok (.ipa)</h2>
    <label>Загрузи расшифрованный TikTok .ipa с диска:</label>
    <input type="file" name="ipa_file" id="ipa_file" accept=".ipa" />
    <label>Или вставь прямую ссылку на расшифрованный TikTok .ipa:</label>
    <input type="url" name="ipa_url" id="ipa_url" placeholder="https://example.com/TikTok_47.9.0.ipa" />

    <h2 style="margin-top:22px;">2. Мод MeowTok (.zip или .dylib)</h2>
    <label>Локальный файл <code>meowtok-mod-*.zip</code> или <code>MeowTok.dylib</code> (необязательно, если качать с GitHub):</label>
    <input type="file" name="mod_file" id="mod_file" accept=".zip,.dylib" />
    <label>Или GitHub-репозиторий для автозагрузки последнего релиза:</label>
    <input type="text" name="github_repo" id="github_repo" value="MrNoCat/MeowTok" />

    <h2 style="margin-top:22px;">3. Параметры IPA</h2>
    <div class="row">
      <div>
        <label>Название приложения</label>
        <input type="text" name="display_name" value="MeowTok" />
      </div>
      <div>
        <label>Bundle ID (оставь пустым для сохранения входа)</label>
        <input type="text" name="bundle_id" placeholder="com.zhiliaoapp.musically" />
      </div>
    </div>
    <label class="check">
      <input type="checkbox" name="strip_extensions" checked />
      Удалить расширения (нужно для AltStore / SideStore / бесплатного Apple ID)
    </label>

    <div style="margin-top:18px;">
      <button type="submit" class="primary" id="goBtn">Собрать MeowTok.ipa</button>
    </div>
  </form>

  <div class="card" id="statusCard" style="display:none;">
    <h2 id="statusTitle">Сборка...</h2>
    <div class="bar"><div id="barFill"></div></div>
    <div class="log" id="logBox"></div>
    <div id="resultBox"></div>
  </div>

  <footer>
    MeowTok &amp; MeowPatcher 2.0 — © 2026 m3owmeres · GNU GPL v3
  </footer>
</div>

<script>
const form = document.getElementById('patchForm');
const btn = document.getElementById('goBtn');
const card = document.getElementById('statusCard');
const logBox = document.getElementById('logBox');
const barFill = document.getElementById('barFill');
const statusTitle = document.getElementById('statusTitle');
const resultBox = document.getElementById('resultBox');

const CSRF_TOKEN = '__CSRF_TOKEN__';

function showError(msg) {
  resultBox.textContent = '';
  const div = document.createElement('div');
  div.className = 'err';
  div.textContent = msg || 'Неизвестная ошибка';
  resultBox.appendChild(div);
}

form.addEventListener('submit', async (e) => {
  e.preventDefault();
  btn.disabled = true;
  card.style.display = 'block';
  logBox.textContent = 'Отправка данных на локальный патчер...\\n';
  barFill.style.width = '5%';
  resultBox.textContent = '';
  statusTitle.textContent = 'Сборка MeowTok.ipa...';

  const fd = new FormData(form);
  try {
    const r = await fetch('/api/patch', {
      method: 'POST',
      headers: { 'X-Patcher-Token': CSRF_TOKEN },
      body: fd
    });
    const data = await r.json();
    if (!r.ok) throw new Error(data.error || 'Ошибка запуска');
    poll(data.job_id);
  } catch (err) {
    statusTitle.textContent = 'Ошибка';
    showError(err.message);
    btn.disabled = false;
  }
});

async function poll(id) {
  try {
    const r = await fetch('/api/status/' + encodeURIComponent(id));
    const j = await r.json();
    logBox.textContent = (j.logs || []).join('\\n');
    logBox.scrollTop = logBox.scrollHeight;
    barFill.style.width = (j.progress || 0) + '%';
    if (j.state === 'running') {
      setTimeout(() => poll(id), 450);
    } else if (j.state === 'done') {
      statusTitle.textContent = 'Готово!';
      barFill.style.width = '100%';
      resultBox.textContent = '';
      const a = document.createElement('a');
      a.className = 'dl';
      a.href = '/api/download/' + encodeURIComponent(id);
      a.textContent = '⬇ Скачать ' + (j.filename || 'MeowTok.ipa');
      resultBox.appendChild(a);
      btn.disabled = false;
    } else {
      statusTitle.textContent = 'Ошибка сборки';
      showError(j.error || 'Неизвестная ошибка');
      btn.disabled = false;
    }
  } catch (err) {
    statusTitle.textContent = 'Ошибка соединения';
    showError(err && err.message ? err.message : 'Потеряна связь с локальным патчером');
    btn.disabled = false;
  }
}
</script>
</body>
</html>
"""


def _run_job(job_id: str, params: dict) -> None:
    def log(msg: str) -> None:
        with JOBS_LOCK:
            JOBS[job_id]["logs"].append(msg)

    def prog(stage: str, done: int, total: int) -> None:
        pct = 0
        if total > 0:
            frac = min(1.0, done / total)
            if stage == "extract":
                pct = int(15 + frac * 25)
            elif stage == "inject":
                pct = int(40 + frac * 20)
            elif stage == "pack":
                pct = int(60 + frac * 38)
        with JOBS_LOCK:
            JOBS[job_id]["progress"] = max(JOBS[job_id]["progress"], pct)

    job_dir = WORK_ROOT / job_id
    ipa_path = params.get("ipa_path")
    mod_path = params.get("mod_path")
    failed = False
    try:
        job_dir.mkdir(parents=True, exist_ok=True)

        if not ipa_path and params.get("ipa_url"):
            ipa_path = str(job_dir / "TikTok.ipa")
            download_file(params["ipa_url"], ipa_path, on_log=log)
        if not ipa_path or not os.path.isfile(ipa_path):
            raise ValueError("Не указан TikTok .ipa (загрузите файл или укажите ссылку)")

        display_version = None
        if not mod_path:
            repo = params.get("github_repo") or DEFAULT_GITHUB_REPO
            log(f"Ищу последний релиз MeowTok в GitHub ({repo})...")
            releases = fetch_github_releases(repo)
            rel, asset = pick_mod_asset(releases)
            safe_asset = _safe_filename(asset.get("name", ""), "meowtok-mod.zip")
            mod_path = str(job_dir / safe_asset)
            digest = asset.get("digest") or ""
            sha = digest[7:] if digest.startswith("sha256:") else None
            download_file(asset["browser_download_url"], mod_path, on_log=log, expected_sha256=sha)
            if rel.get("tag_name"):
                raw_ver = str(rel["tag_name"]).lstrip("v")
                display_version = re.sub(r"[^A-Za-z0-9._-]", "_", raw_ver)[:40]

        ver_suffix = f"_{display_version}" if display_version else ""
        filename = _safe_filename(f"MeowTok{ver_suffix}.ipa", "MeowTok.ipa")
        output_path = (job_dir / filename).resolve()
        if not str(output_path).startswith(str(job_dir.resolve()) + os.sep):
            raise ValueError("Invalid output path")
        output_ipa = str(output_path)

        repo_icons = Path(__file__).resolve().parent.parent / "build" / "icons"
        patch_ipa(
            ipa_path=ipa_path,
            mod_path=mod_path,
            output_ipa=output_ipa,
            display_name=params.get("display_name") or DEFAULT_DISPLAY_NAME,
            bundle_id=params.get("bundle_id") or None,
            strip_extensions=bool(params.get("strip_extensions", True)),
            display_version=display_version,
            icons_dir=str(repo_icons) if repo_icons.is_dir() else None,
            on_log=log,
            on_progress=prog,
        )
        with JOBS_LOCK:
            JOBS[job_id]["state"] = "done"
            JOBS[job_id]["progress"] = 100
            JOBS[job_id]["output"] = output_ipa
            JOBS[job_id]["filename"] = filename
    except ValueError as e:
        failed = True
        log(f"ERROR: {e}")
        with JOBS_LOCK:
            JOBS[job_id]["state"] = "error"
            JOBS[job_id]["error"] = str(e)
    except Exception as e:
        failed = True
        print(f"[MeowTok Web Patcher] job {job_id} failed: {e}", flush=True)
        log("ERROR: Внутренняя ошибка сборки (подробности в консоли сервера)")
        with JOBS_LOCK:
            JOBS[job_id]["state"] = "error"
            JOBS[job_id]["error"] = "Ошибка сборки IPA"
    finally:
        # Delete bulky uploaded/downloaded inputs immediately (and entire job_dir on failure).
        if failed:
            shutil.rmtree(job_dir, ignore_errors=True)
        else:
            for p in (ipa_path, mod_path):
                if p and os.path.isfile(p):
                    try:
                        os.remove(p)
                    except OSError:
                        pass
        JOB_SEMAPHORE.release()


def _extract_boundary(ctype: str) -> bytes:
    if "\r" in ctype or "\n" in ctype or not ctype.lower().startswith("multipart/form-data"):
        raise ValueError("Invalid Content-Type header")
    m = re.search(r'boundary=(?:"([^"]+)"|([^;\s]+))', ctype, flags=re.IGNORECASE)
    if not m:
        raise ValueError("Missing multipart boundary")
    b = (m.group(1) or m.group(2) or "").strip()
    if not b or len(b) > 128:
        raise ValueError("Invalid multipart boundary")
    return b.encode("ascii", errors="strict")


def _parse_part_headers(header_blob: bytes):
    name = None
    fname = None
    for line in header_blob.decode("utf-8", errors="replace").split("\r\n"):
        if line.lower().startswith("content-disposition:"):
            mn = re.search(r'\bname="([^"]*)"', line)
            if mn:
                name = mn.group(1)
            mf = re.search(r'\bfilename="([^"]*)"', line)
            if mf:
                fname = mf.group(1)
    return name, fname


def _stream_multipart_to_dir(rfile, ctype: str, clen: int, job_dir: Path):
    """Stream multipart/form-data parts directly to disk in O(1) memory (never buffers 1 GiB IPA in RAM)."""
    boundary = _extract_boundary(ctype)
    first_delim = b"--" + boundary
    delim = b"\r\n--" + boundary
    keep_tail = len(delim) + 4

    remaining = clen
    buf = bytearray()

    def fill(min_bytes: int) -> bool:
        nonlocal remaining
        while len(buf) < min_bytes and remaining > 0:
            chunk = rfile.read(min(1024 * 1024, remaining))
            if not chunk:
                raise ValueError("Unexpected EOF while reading upload")
            buf.extend(chunk)
            remaining -= len(chunk)
        return len(buf) >= min_bytes

    fill(len(first_delim) + 2)
    idx = buf.find(first_delim)
    if idx < 0:
        raise ValueError("Malformed multipart body: opening boundary not found")
    del buf[: idx + len(first_delim)]

    fields: Dict[str, str] = {}
    ipa_path = None
    mod_path = None
    part_count = 0

    while True:
        fill(2)
        if buf[:2] == b"--":
            break
        if buf[:2] != b"\r\n":
            raise ValueError("Malformed multipart boundary delimiter")
        del buf[:2]

        part_count += 1
        if part_count > 64:
            raise ValueError("Too many multipart fields")

        # Read part headers (capped at 64 KiB)
        hdr_end = -1
        while True:
            hdr_end = buf.find(b"\r\n\r\n")
            if hdr_end >= 0:
                break
            if len(buf) > 65536:
                raise ValueError("Multipart part headers too large")
            if remaining <= 0:
                raise ValueError("Unexpected EOF in multipart headers")
            fill(len(buf) + min(4096, remaining))

        hdr_blob = bytes(buf[:hdr_end])
        del buf[: hdr_end + 4]
        name, fname = _parse_part_headers(hdr_blob)

        out_file = None
        out_path = None
        field_buf = bytearray() if not fname else None
        written = 0
        if name == "ipa_file" and fname:
            out_path = str(job_dir / "input.ipa")
            out_file = open(out_path, "wb")
        elif name == "mod_file" and fname:
            safe_mod = _safe_filename(fname, "mod.zip")
            out_path = str(job_dir / f"mod_{safe_mod}")
            out_file = open(out_path, "wb")

        try:
            while True:
                pos = buf.find(delim)
                if pos >= 0:
                    chunk_out = bytes(buf[:pos])
                    if out_file is not None:
                        out_file.write(chunk_out)
                        written += len(chunk_out)
                    elif field_buf is not None and len(field_buf) + len(chunk_out) <= 65536:
                        field_buf.extend(chunk_out)
                    del buf[: pos + len(delim)]
                    break
                if len(buf) > keep_tail:
                    flush_n = len(buf) - keep_tail
                    chunk_out = bytes(buf[:flush_n])
                    if out_file is not None:
                        out_file.write(chunk_out)
                        written += len(chunk_out)
                    elif field_buf is not None and len(field_buf) + len(chunk_out) <= 65536:
                        field_buf.extend(chunk_out)
                    del buf[:flush_n]
                if remaining <= 0:
                    raise ValueError("Unexpected EOF before closing multipart boundary")
                fill(len(buf) + min(1024 * 1024, remaining))
        finally:
            if out_file is not None:
                out_file.close()

        if out_path is not None:
            if written > 0:
                if name == "ipa_file":
                    ipa_path = out_path
                elif name == "mod_file":
                    mod_path = out_path
            else:
                try:
                    os.remove(out_path)
                except OSError:
                    pass
        elif name and field_buf is not None:
            fields[name] = field_buf.decode("utf-8", errors="replace").strip()

    # Drain any tiny trailing epilogue bytes cleanly
    while remaining > 0:
        chunk = rfile.read(min(65536, remaining))
        if not chunk:
            break
        remaining -= len(chunk)

    return fields, ipa_path, mod_path


class PatcherHandler(http.server.BaseHTTPRequestHandler):
    def setup(self):
        super().setup()
        try:
            self.request.settimeout(60)
        except OSError:
            pass

    def log_message(self, fmt, *args):
        pass

    def _allowed_hosts(self) -> set:
        bind_host, bind_port = self.server.server_address[:2]
        if bind_host in ("127.0.0.1", "localhost", "::1", "0.0.0.0", "::"):
            allowed = {
                f"127.0.0.1:{bind_port}",
                f"localhost:{bind_port}",
                f"[::1]:{bind_port}",
                f"{bind_host}:{bind_port}",
            }
            if bind_port == 80:
                allowed.update({"127.0.0.1", "localhost", "[::1]", bind_host})
            return allowed
        return {f"{bind_host}:{bind_port}", bind_host} if bind_port == 80 else {f"{bind_host}:{bind_port}"}

    def _check_host_header(self) -> bool:
        host_hdr = (self.headers.get("Host") or "").strip().lower()
        return host_hdr in self._allowed_hosts()

    def _send_json(self, code: int, obj: dict) -> None:
        raw = json.dumps(obj, ensure_ascii=False).encode("utf-8")
        self.send_response(code)
        self.send_header("Content-Type", "application/json; charset=utf-8")
        self.send_header("X-Content-Type-Options", "nosniff")
        self.send_header("Cache-Control", "no-store")
        self.send_header("Content-Length", str(len(raw)))
        self.end_headers()
        self.wfile.write(raw)

    def do_GET(self):
        if not self._check_host_header():
            self.send_error(403, "Invalid Host header")
            return
        req_path = self.path.split("?", 1)[0]
        if req_path == "/":
            raw = HTML_PAGE.replace("__CSRF_TOKEN__", CSRF_TOKEN).encode("utf-8")
            self.send_response(200)
            self.send_header("Content-Type", "text/html; charset=utf-8")
            self.send_header("X-Content-Type-Options", "nosniff")
            self.send_header("X-Frame-Options", "DENY")
            self.send_header("Cache-Control", "no-store")
            self.send_header(
                "Content-Security-Policy",
                "default-src 'self'; style-src 'unsafe-inline'; script-src 'unsafe-inline'; frame-ancestors 'none'",
            )
            self.send_header("Content-Length", str(len(raw)))
            self.end_headers()
            self.wfile.write(raw)
            return

        if req_path.startswith("/api/status/"):
            job_id = req_path.split("/")[-1]
            with JOBS_LOCK:
                job = JOBS.get(job_id)
                snap = None if not job else {
                    "state": job["state"],
                    "progress": job["progress"],
                    "logs": list(job["logs"]),
                    "filename": job.get("filename"),
                    "error": job.get("error"),
                }
            if not snap:
                self._send_json(404, {"error": "Job not found"})
                return
            self._send_json(200, snap)
            return

        if req_path.startswith("/api/download/"):
            job_id = req_path.split("/")[-1]
            with JOBS_LOCK:
                job = JOBS.get(job_id)
                if not job or job.get("state") != "done" or not job.get("output"):
                    self.send_error(404, "IPA not ready")
                    return
                path = job["output"]
                fname = _safe_filename(job.get("filename", ""), "MeowTok.ipa")
                job["downloading"] = job.get("downloading", 0) + 1
            try:
                with open(path, "rb") as f:
                    size = os.fstat(f.fileno()).st_size
                    self.send_response(200)
                    self.send_header("Content-Type", "application/octet-stream")
                    self.send_header("X-Content-Type-Options", "nosniff")
                    self.send_header("Cache-Control", "no-store")
                    self.send_header("Content-Disposition", f'attachment; filename="{fname}"')
                    self.send_header("Content-Length", str(size))
                    self.end_headers()
                    shutil.copyfileobj(f, self.wfile, length=1024 * 1024)
            except FileNotFoundError:
                self.send_error(404, "IPA not ready")
            finally:
                with JOBS_LOCK:
                    j2 = JOBS.get(job_id)
                    if j2 and j2.get("downloading", 0) > 0:
                        j2["downloading"] -= 1
            return

        self.send_error(404)

    def do_POST(self):
        if not self._check_host_header():
            self._send_json(403, {"error": "Invalid Host header"})
            return
        if self.path != "/api/patch":
            self.send_error(404)
            return
        # CSRF + same-origin verification
        token = self.headers.get("X-Patcher-Token", "")
        if not secrets.compare_digest(token, CSRF_TOKEN):
            self._send_json(403, {"error": "Invalid or missing CSRF token"})
            return
        origin = self.headers.get("Origin")
        if origin:
            o = urllib.parse.urlparse(origin)
            host_hdr = (self.headers.get("Host") or "").strip().lower()
            if o.scheme != "http" or (o.netloc or "").lower() != host_hdr:
                self._send_json(403, {"error": "Cross-origin request rejected"})
                return
        if not JOB_SEMAPHORE.acquire(blocking=False):
            self._send_json(429, {"error": "Too many concurrent patching jobs; please wait"})
            return
        _prune_old_jobs()
        job_dir = None
        registered = False
        try:
            ctype = self.headers.get("Content-Type", "")
            clen = int(self.headers.get("Content-Length") or 0)
            if clen <= 0 or clen > MAX_UPLOAD_BYTES:
                self._send_json(413, {"error": "Upload size out of allowed bounds"})
                return

            job_id = uuid.uuid4().hex[:12]
            job_dir = WORK_ROOT / job_id
            job_dir.mkdir(parents=True, exist_ok=True)
            fields, ipa_path, mod_path = _stream_multipart_to_dir(self.rfile, ctype, clen, job_dir)

            params = {
                "ipa_path": ipa_path,
                "ipa_url": fields.get("ipa_url", ""),
                "mod_path": mod_path,
                "github_repo": fields.get("github_repo") or DEFAULT_GITHUB_REPO,
                "display_name": fields.get("display_name") or DEFAULT_DISPLAY_NAME,
                "bundle_id": fields.get("bundle_id", ""),
                "strip_extensions": "strip_extensions" in fields,
            }
            with JOBS_LOCK:
                JOBS[job_id] = {
                    "state": "running",
                    "progress": 10,
                    "logs": ["Старт сборки MeowTok..."],
                    "created_at": time.time(),
                    "downloading": 0,
                }
            threading.Thread(target=_run_job, args=(job_id, params), daemon=True).start()
            registered = True
        except ValueError as e:
            self._send_json(400, {"error": str(e)})
            return
        except Exception as e:
            print(f"[MeowTok Web Patcher] POST /api/patch error: {e}", flush=True)
            self._send_json(400, {"error": "Invalid patch request"})
            return
        finally:
            if not registered:
                JOB_SEMAPHORE.release()
                if job_dir is not None:
                    shutil.rmtree(job_dir, ignore_errors=True)
        self._send_json(200, {"job_id": job_id})


class ThreadedTCPServer(socketserver.ThreadingMixIn, socketserver.TCPServer):
    allow_reuse_address = True
    daemon_threads = True


def main() -> None:
    ap = argparse.ArgumentParser(description="MeowTok Web Patcher by m3owmeres")
    ap.add_argument("--host", default="127.0.0.1")
    ap.add_argument("--port", type=int, default=8787)
    ap.add_argument("--no-browser", action="store_true")
    args = ap.parse_args()

    url = f"http://{args.host}:{args.port}"
    print(f"MeowTok Web Patcher (by m3owmeres) listening on {url}")
    if not args.no_browser:
        threading.Timer(0.6, lambda: webbrowser.open(url)).start()
    with ThreadedTCPServer((args.host, args.port), PatcherHandler) as srv:
        try:
            srv.serve_forever()
        except KeyboardInterrupt:
            print("\nStopped.")


if __name__ == "__main__":
    main()
