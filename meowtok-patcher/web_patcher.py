#!/usr/bin/env python3
"""
MeowTok Web Patcher — Local browser UI to patch & download MeowTok.ipa without hassle.
Created by m3owmeres (@m3owmeres). GNU GPL v3.
Использует код SkyTok — © @nebeesny (небесный).

Run: python meowtok-patcher/web_patcher.py
"""

import argparse
from email.parser import BytesParser
from email.policy import default as email_default_policy
import http.server
import json
import os
import shutil
import socketserver
import tempfile
import threading
import uuid
import webbrowser
from pathlib import Path
from typing import Dict

from meowtok_patcher import (
    DEFAULT_DISPLAY_NAME,
    DEFAULT_GITHUB_REPO,
    download_file,
    fetch_github_releases,
    patch_ipa,
    pick_mod_asset,
)

JOBS: Dict[str, dict] = {}
JOBS_LOCK = threading.Lock()
WORK_ROOT = Path(tempfile.mkdtemp(prefix="meowtok_web_"))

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
    <input type="text" name="github_repo" id="github_repo" value="m3owmeres/MeowTok" />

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
    MeowTok &amp; Meow Patcher — © 2026 m3owmeres · GNU GPL v3 · Использует код SkyTok — © @nebeesny (небесный)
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

form.addEventListener('submit', async (e) => {
  e.preventDefault();
  btn.disabled = true;
  card.style.display = 'block';
  logBox.textContent = 'Отправка данных на локальный патчер...\\n';
  barFill.style.width = '5%';
  resultBox.innerHTML = '';
  statusTitle.textContent = 'Сборка MeowTok.ipa...';

  const fd = new FormData(form);
  try {
    const r = await fetch('/api/patch', { method: 'POST', body: fd });
    const data = await r.json();
    if (!r.ok) throw new Error(data.error || 'Ошибка запуска');
    poll(data.job_id);
  } catch (err) {
    statusTitle.textContent = 'Ошибка';
    resultBox.innerHTML = '<div class="err">' + err.message + '</div>';
    btn.disabled = false;
  }
});

async function poll(id) {
  const r = await fetch('/api/status/' + id);
  const j = await r.json();
  logBox.textContent = (j.logs || []).join('\\n');
  logBox.scrollTop = logBox.scrollHeight;
  barFill.style.width = (j.progress || 0) + '%';
  if (j.state === 'running') {
    setTimeout(() => poll(id), 450);
  } else if (j.state === 'done') {
    statusTitle.textContent = 'Готово!';
    barFill.style.width = '100%';
    resultBox.innerHTML = '<a class="dl" href="/api/download/' + id + '">⬇ Скачать ' + j.filename + '</a>';
    btn.disabled = false;
  } else {
    statusTitle.textContent = 'Ошибка сборки';
    resultBox.innerHTML = '<div class="err">' + (j.error || 'Неизвестная ошибка') + '</div>';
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

    try:
        job_dir = WORK_ROOT / job_id
        job_dir.mkdir(parents=True, exist_ok=True)

        ipa_path = params.get("ipa_path")
        if not ipa_path and params.get("ipa_url"):
            ipa_path = str(job_dir / "TikTok.ipa")
            download_file(params["ipa_url"], ipa_path, on_log=log)
        if not ipa_path or not os.path.isfile(ipa_path):
            raise ValueError("Не указан TikTok .ipa (загрузите файл или укажите ссылку)")

        mod_path = params.get("mod_path")
        display_version = None
        if not mod_path:
            repo = params.get("github_repo") or DEFAULT_GITHUB_REPO
            log(f"Ищу последний релиз MeowTok в GitHub ({repo})...")
            releases = fetch_github_releases(repo)
            rel, asset = pick_mod_asset(releases)
            mod_path = str(job_dir / asset["name"])
            digest = asset.get("digest") or ""
            sha = digest[7:] if digest.startswith("sha256:") else None
            download_file(asset["browser_download_url"], mod_path, on_log=log, expected_sha256=sha)
            if rel.get("tag_name"):
                display_version = rel["tag_name"].lstrip("v")

        ver_suffix = f"_{display_version}" if display_version else ""
        filename = f"MeowTok{ver_suffix}.ipa"
        output_ipa = str(job_dir / filename)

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
    except Exception as e:
        log(f"ERROR: {e}")
        with JOBS_LOCK:
            JOBS[job_id]["state"] = "error"
            JOBS[job_id]["error"] = str(e)


class PatcherHandler(http.server.BaseHTTPRequestHandler):
    def log_message(self, fmt, *args):
        pass

    def _send_json(self, code: int, obj: dict) -> None:
        raw = json.dumps(obj, ensure_ascii=False).encode("utf-8")
        self.send_response(code)
        self.send_header("Content-Type", "application/json; charset=utf-8")
        self.send_header("Content-Length", str(len(raw)))
        self.end_headers()
        self.wfile.write(raw)

    def do_GET(self):
        if self.path == "/" or self.path.startswith("/?"):
            raw = HTML_PAGE.encode("utf-8")
            self.send_response(200)
            self.send_header("Content-Type", "text/html; charset=utf-8")
            self.send_header("Content-Length", str(len(raw)))
            self.end_headers()
            self.wfile.write(raw)
            return

        if self.path.startswith("/api/status/"):
            job_id = self.path.split("/")[-1]
            with JOBS_LOCK:
                job = JOBS.get(job_id)
            if not job:
                self._send_json(404, {"error": "Job not found"})
                return
            self._send_json(200, {
                "state": job["state"],
                "progress": job["progress"],
                "logs": job["logs"],
                "filename": job.get("filename"),
                "error": job.get("error"),
            })
            return

        if self.path.startswith("/api/download/"):
            job_id = self.path.split("/")[-1]
            with JOBS_LOCK:
                job = JOBS.get(job_id)
            if not job or job.get("state") != "done" or not os.path.isfile(job["output"]):
                self.send_error(404, "IPA not ready")
                return
            path = job["output"]
            fname = job["filename"]
            size = os.path.getsize(path)
            self.send_response(200)
            self.send_header("Content-Type", "application/octet-stream")
            self.send_header("Content-Disposition", f'attachment; filename="{fname}"')
            self.send_header("Content-Length", str(size))
            self.end_headers()
            with open(path, "rb") as f:
                shutil.copyfileobj(f, self.wfile, length=1024 * 1024)
            return

        self.send_error(404)

    def do_POST(self):
        if self.path != "/api/patch":
            self.send_error(404)
            return
        try:
            ctype = self.headers.get("Content-Type", "")
            clen = int(self.headers.get("Content-Length") or 0)
            body = self.rfile.read(clen)
            msg = BytesParser(policy=email_default_policy).parsebytes(
                f"Content-Type: {ctype}\r\nMIME-Version: 1.0\r\n\r\n".encode("utf-8") + body
            )

            job_id = uuid.uuid4().hex[:12]
            job_dir = WORK_ROOT / job_id
            job_dir.mkdir(parents=True, exist_ok=True)

            fields = {}
            ipa_path = None
            mod_path = None
            for part in msg.iter_parts():
                name = part.get_param("name", header="content-disposition")
                fname = part.get_filename()
                payload = part.get_payload(decode=True) or b""
                if name == "ipa_file" and fname and payload:
                    ipa_path = str(job_dir / "input.ipa")
                    with open(ipa_path, "wb") as out:
                        out.write(payload)
                elif name == "mod_file" and fname and payload:
                    mod_path = str(job_dir / os.path.basename(fname))
                    with open(mod_path, "wb") as out:
                        out.write(payload)
                elif name:
                    fields[name] = payload.decode("utf-8", errors="replace").strip()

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
                JOBS[job_id] = {"state": "running", "progress": 10, "logs": ["Старт сборки MeowTok..."]}
            threading.Thread(target=_run_job, args=(job_id, params), daemon=True).start()
            self._send_json(200, {"job_id": job_id})
        except Exception as e:
            self._send_json(400, {"error": str(e)})


class ThreadedTCPServer(socketserver.ThreadingMixIn, socketserver.TCPServer):
    allow_reuse_address = True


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
