"use strict";

(function () {
  const root = document.documentElement;
  const themeBtn = document.getElementById("theme-toggle");
  const langBtn = document.getElementById("lang-toggle");
  const copyBtn = document.getElementById("copy-quickstart");
  const quickstartCode = document.getElementById("quickstart-code");

  function getCurrentLang() {
    return root.getAttribute("data-ui-lang") === "en" ? "en" : "ja";
  }

  function isLightTheme() {
    return root.getAttribute("data-theme") === "light";
  }

  function syncToggleControls() {
    const lang = getCurrentLang();
    const isLight = isLightTheme();

    if (themeBtn) {
      if (lang === "en") {
        themeBtn.textContent = isLight ? "Dark" : "Light";
        themeBtn.setAttribute(
          "aria-label",
          isLight ? "Switch to dark theme" : "Switch to light theme"
        );
      } else {
        themeBtn.textContent = isLight ? "ダーク" : "ライト";
        themeBtn.setAttribute(
          "aria-label",
          isLight ? "ダークテーマに切り替え" : "ライトテーマに切り替え"
        );
      }
    }

    if (langBtn) {
      langBtn.textContent = lang === "en" ? "日本語" : "EN";
      langBtn.setAttribute(
        "aria-label",
        lang === "en" ? "日本語に切り替え" : "Switch language to English"
      );
    }
  }

  function applyTheme(nextTheme) {
    if (nextTheme === "light") {
      root.setAttribute("data-theme", "light");
    } else {
      root.removeAttribute("data-theme");
    }
    syncToggleControls();
  }

  function applyLang(nextLang) {
    const lang = nextLang === "en" ? "en" : "ja";
    root.setAttribute("data-ui-lang", lang);
    root.setAttribute("lang", lang);

    const nodes = document.querySelectorAll("[data-en][data-ja]");
    for (let i = 0; i < nodes.length; i += 1) {
      const node = nodes[i];
      const value = node.getAttribute(lang === "en" ? "data-en" : "data-ja");
      if (value !== null) {
        node.textContent = value;
      }
    }

    syncToggleControls();
    document.dispatchEvent(new CustomEvent("proteus:langchange", { detail: { lang: lang } }));
  }

  if (themeBtn) {
    themeBtn.addEventListener("click", function () {
      applyTheme(isLightTheme() ? "dark" : "light");
    });
  }

  if (langBtn) {
    langBtn.addEventListener("click", function () {
      applyLang(getCurrentLang() === "en" ? "ja" : "en");
    });
  }

  syncToggleControls();

  const tabButtons = Array.prototype.slice.call(
    document.querySelectorAll("[role='tab'][data-tab-target]")
  );
  const tabPanels = Array.prototype.slice.call(
    document.querySelectorAll("[role='tabpanel']")
  );

  function activateTab(selectedButton) {
    const targetId = selectedButton.getAttribute("data-tab-target");
    for (let i = 0; i < tabButtons.length; i += 1) {
      const btn = tabButtons[i];
      const active = btn === selectedButton;
      btn.setAttribute("aria-selected", String(active));
      btn.setAttribute("tabindex", active ? "0" : "-1");
    }
    for (let j = 0; j < tabPanels.length; j += 1) {
      const panel = tabPanels[j];
      panel.hidden = panel.id !== targetId;
    }
  }

  for (let i = 0; i < tabButtons.length; i += 1) {
    const btn = tabButtons[i];
    btn.addEventListener("click", function () {
      activateTab(btn);
    });
    btn.addEventListener("keydown", function (event) {
      const currentIndex = tabButtons.indexOf(btn);
      let nextIndex = -1;
      if (event.key === "ArrowRight") {
        nextIndex = (currentIndex + 1) % tabButtons.length;
      } else if (event.key === "ArrowLeft") {
        nextIndex = (currentIndex - 1 + tabButtons.length) % tabButtons.length;
      } else if (event.key === "Home") {
        nextIndex = 0;
      } else if (event.key === "End") {
        nextIndex = tabButtons.length - 1;
      }
      if (nextIndex >= 0) {
        event.preventDefault();
        tabButtons[nextIndex].focus();
        activateTab(tabButtons[nextIndex]);
      }
    });
  }

  function showCopyFeedback(enLabel, jaLabel) {
    if (!copyBtn) {
      return;
    }
    const lang = getCurrentLang();
    copyBtn.textContent = lang === "en" ? enLabel : jaLabel;
    window.setTimeout(function () {
      copyBtn.textContent = getCurrentLang() === "en" ? "Copy" : "コピー";
    }, 1800);
  }

  if (copyBtn && quickstartCode) {
    copyBtn.addEventListener("click", function () {
      const text = quickstartCode.textContent || "";
      if (!navigator.clipboard || typeof navigator.clipboard.writeText !== "function") {
        showCopyFeedback("Unavailable", "コピー不可");
        return;
      }
      navigator.clipboard.writeText(text).then(
        function () {
          showCopyFeedback("Copied", "コピー済み");
        },
        function () {
          showCopyFeedback("Unavailable", "コピー不可");
        }
      );
    });
  }
})();
