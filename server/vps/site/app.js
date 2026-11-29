// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
// SkyTok site: language switch, the newest Sky Patcher (version + size from /patcher.json) and the newest public mod
// release with its changelog (from /releases.json, the same feed the patcher reads). Text only through textContent.
(() => {
  const T = {
    ru: {
      lead: "Мод TikTok для iPhone: пропуск рекламных вставок, пароль на приложение и чаты, папки чатов, скачивание видео и фото, свой дизайн.",
      download: "Скачать Sky Patcher", meta: "Версия %v · %s", "meta-loading": "Последняя версия",
      hint: "IPA патчера ставится через AltStore, SideStore, eSign, Feather или TrollStore. Дальше патчер сам скачает TikTok и мод.",
      telegram: "Канал в Telegram", source: "Исходный код", whatsnew: "Что нового в моде", loading: "Загружаю…",
      empty: "Список изменений появится позже.", failed: "Не удалось загрузить. Обнови страницу.",
      more: "Показать всё (%n)", less: "Свернуть",
      license: "GPL-3 с дополнительными условиями", logo: "Логотип SkyTok", group: "Язык",
    },
    uk: {
      lead: "Мод TikTok для iPhone: пропуск рекламних вставок, пароль на застосунок і чати, папки чатів, завантаження відео й фото, свій дизайн.",
      download: "Завантажити Sky Patcher", meta: "Версія %v · %s", "meta-loading": "Остання версія",
      hint: "IPA патчера встановлюється через AltStore, SideStore, eSign, Feather або TrollStore. Далі патчер сам завантажить TikTok і мод.",
      telegram: "Канал у Telegram", source: "Вихідний код", whatsnew: "Що нового в моді", loading: "Завантажую…",
      empty: "Список змін з'явиться пізніше.", failed: "Не вдалося завантажити. Онови сторінку.",
      more: "Показати все (%n)", less: "Згорнути",
      license: "GPL-3 з додатковими умовами", logo: "Логотип SkyTok", group: "Мова",
    },
    be: {
      lead: "Мод TikTok для iPhone: пропуск рэкламных уставак, пароль на праграму і чаты, папкі чатаў, спампоўка відэа і фота, свой дызайн.",
      download: "Спампаваць Sky Patcher", meta: "Версія %v · %s", "meta-loading": "Апошняя версія",
      hint: "IPA патчара ставіцца праз AltStore, SideStore, eSign, Feather або TrollStore. Далей патчар сам спампуе TikTok і мод.",
      telegram: "Канал у Telegram", source: "Зыходны код", whatsnew: "Што новага ў модзе", loading: "Загружаю…",
      empty: "Спіс змен з'явіцца пазней.", failed: "Не ўдалося загрузіць. Абнаві старонку.",
      more: "Паказаць усё (%n)", less: "Згарнуць",
      license: "GPL-3 з дадатковымі ўмовамі", logo: "Лагатып SkyTok", group: "Мова",
    },
    en: {
      lead: "A TikTok mod for iPhone: sponsor skip, a passcode for the app and chats, chat folders, video and photo downloads, your own design.",
      download: "Download Sky Patcher", meta: "Version %v · %s", "meta-loading": "Latest version",
      hint: "Install the patcher IPA with AltStore, SideStore, eSign, Feather or TrollStore. The patcher then downloads TikTok and the mod itself.",
      telegram: "Telegram channel", source: "Source code", whatsnew: "What's new in the mod", loading: "Loading…",
      empty: "The changelog will appear later.", failed: "Couldn't load. Refresh the page.",
      more: "Show all (%n)", less: "Show less",
      license: "GPL-3 with additional terms", logo: "SkyTok logo", group: "Language",
    },
  };
  const LOCALE = { ru: "ru-RU", uk: "uk-UA", be: "be-BY", en: "en-US" };
  const pick = () => {
    try { const s = localStorage.getItem("lang"); if (T[s]) return s; } catch (_) {}
    const nav = (navigator.languages || [navigator.language || "ru"]).map((l) => String(l).slice(0, 2).toLowerCase());
    return nav.find((l) => T[l]) || "ru";
  };
  let lang = pick();
  let patcher = null;
  let release = null;
  let releaseError = false;
  let showAll = false;
  const FIRST = 8;

  const $ = (id) => document.getElementById(id);
  const t = (k) => T[lang][k] || T.ru[k] || "";

  function size(bytes) {
    const mb = bytes / (1024 * 1024);
    return new Intl.NumberFormat(LOCALE[lang], { maximumFractionDigits: 1 }).format(mb) + (lang === "en" ? " MB" : " МБ");
  }

  function render() {
    document.documentElement.lang = lang;
    document.querySelectorAll("[data-i18n]").forEach((el) => {
      const k = el.getAttribute("data-i18n");
      if (k !== "meta-loading" && k !== "loading") el.textContent = t(k);
    });
    document.querySelector(".logo").alt = t("logo");
    $("langs").setAttribute("aria-label", t("group"));
    document.querySelectorAll("[data-lang]").forEach((b) => b.setAttribute("aria-pressed", String(b.dataset.lang === lang)));

    const meta = $("patcher-meta");
    meta.textContent = patcher ? t("meta").replace("%v", patcher.version).replace("%s", size(patcher.size)) : t("meta-loading");

    const title = $("release-title");
    const list = $("release-notes");
    list.replaceChildren();
    title.classList.toggle("error", releaseError);
    $("release-more").hidden = true;
    if (releaseError) { title.textContent = t("failed"); return; }
    if (!release) { title.textContent = t("loading"); return; }
    const date = release.published_at ? new Date(release.published_at) : null;
    const when = date && !isNaN(date) ? new Intl.DateTimeFormat(LOCALE[lang], { day: "numeric", month: "long", year: "numeric" }).format(date) : "";
    title.textContent = [release.name || release.tag_name, when].filter(Boolean).join(" · ");
    const i18n = release.notes_i18n || {};
    const text = lang !== "ru" && i18n[lang] ? i18n[lang] : (release.body || "");
    const lines = text.split("\n").map((l) => l.trim())
      .filter((l) => l.startsWith("- ") && !/^-\s*(sha256 |patcher:|tiktok:)/i.test(l))
      .map((l) => l.slice(2));
    if (!lines.length) { const li = document.createElement("li"); li.textContent = t("empty"); list.append(li); return; }
    for (const l of showAll ? lines : lines.slice(0, FIRST)) { const li = document.createElement("li"); li.textContent = l; list.append(li); }
    const more = $("release-more");
    more.hidden = lines.length <= FIRST;
    more.textContent = showAll ? t("less") : t("more").replace("%n", String(lines.length));
    more.setAttribute("aria-expanded", String(showAll));
  }

  $("release-more").addEventListener("click", () => { showAll = !showAll; render(); });
  document.querySelectorAll("[data-lang]").forEach((b) => b.addEventListener("click", () => {
    lang = b.dataset.lang;
    try { localStorage.setItem("lang", lang); } catch (_) {}
    render();
  }));

  render();
  fetch("/patcher.json", { cache: "no-store" }).then((r) => (r.ok ? r.json() : null))
    .then((j) => { if (j && j.version) { patcher = j; render(); } }).catch(() => {});
  fetch("/releases.json", { cache: "no-store" }).then((r) => { if (!r.ok) throw new Error(r.status); return r.json(); })
    .then((j) => { release = Array.isArray(j) && j.length ? j[0] : null; if (!release) releaseError = true; render(); })
    .catch(() => { releaseError = true; render(); });
})();
