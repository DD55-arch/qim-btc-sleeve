// www/nav.js: the top menu of every page (local app and static copy): a gold coin logo (drawn in SVG, no image
// file, no brand logo) and five tabs. The RU/EN switch (i18n.js) is placed at the right end of this bar.
// Load it after vendor/chart.umd.min.js and before i18n.js. No numbers here: it sets chart colours for the dark
// theme only (text and grid lines), the data of every chart stays as the API gives it.

"use strict";

(function () {
  const TABS = [
    ["index.html", "nav.ga1", "Portfolio (GA1)"],
    ["rule_lab.html", "nav.ga2", "Rule Lab (GA2)"],
    ["final.html", "nav.final", "Final"],
    ["calculator.html", "nav.calc", "Calculator"],
    ["about.html", "nav.about", "About"],
  ];
  const file = window.location.pathname.split("/").pop() || "index.html";
  const COIN = `<svg class="coin" viewBox="0 0 40 40" width="36" height="36" aria-hidden="true">
      <defs><radialGradient id="coin-face" cx="35%" cy="30%" r="75%">
        <stop offset="0" stop-color="#ffe08a"/><stop offset="0.55" stop-color="#f7b733"/><stop offset="1" stop-color="#c9850c"/>
      </radialGradient></defs>
      <circle cx="20" cy="20" r="19" fill="#9a6408"/>
      <circle cx="20" cy="20" r="17" fill="url(#coin-face)"/>
      <circle cx="20" cy="20" r="13.5" fill="none" stroke="#b9770a" stroke-width="1" stroke-dasharray="1.5 1.5"/>
      <text x="20" y="26.5" text-anchor="middle" font-size="18" font-weight="700" fill="#5a3a00"
        font-family="system-ui, -apple-system, 'Segoe UI', Roboto, Arial, sans-serif">&#x20BF;</text>
    </svg>`;

  const nav = document.createElement("nav");
  nav.className = "topnav";
  nav.setAttribute("aria-label", "Main menu");
  nav.innerHTML = `<div class="wrap topnav-inner">
      <a class="brand" href="index.html">${COIN}<span class="brand-name" data-i18n="common.nav_main">Bitcoin Sleeve Lab</span></a>
      <div class="tabs"></div>
      <div class="nav-lang"></div>
    </div>`;
  const box = nav.querySelector(".tabs");
  for (const [href, key, text] of TABS) {
    const a = document.createElement("a");
    a.className = "tab";
    a.href = href;
    a.setAttribute("data-i18n", key);
    a.textContent = text;
    if (href === file) a.setAttribute("aria-current", "page");
    box.appendChild(a);
  }
  document.body.insertBefore(nav, document.body.firstChild);

  // Chart.js defaults for the dark background (colours only).
  if (window.Chart && window.Chart.defaults) {
    window.Chart.defaults.color = "#d8d0bf";
    window.Chart.defaults.borderColor = "rgba(247, 147, 26, 0.14)";
  }
}());
