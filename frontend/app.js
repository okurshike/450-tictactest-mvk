const { consoleUrl, versionUrl, environment } = window.TICTACTEST_CONFIG;

// The notice comes from config.js (written per environment by OpenTofu), not from the artifact
if (environment && environment !== "prod") {
  const notice = document.createElement("p");
  notice.className = "env-notice";
  notice.textContent = environment.toUpperCase();
  document.body.prepend(notice);
}

document.getElementById("console").src = consoleUrl;

// textContent, not innerHTML: the fetched text is shown as text and can never inject HTML
async function showVersion(elementId, url) {
  const element = document.getElementById(elementId);
  try {
    const response = await fetch(url, { cache: "no-store" });
    if (!response.ok) {
      throw new Error("HTTP " + response.status);
    }
    element.textContent = (await response.text()).trim();
  } catch (error) {
    // e.g. CORS blocked, server down or file missing; the browser console shows the exact reason
    element.textContent = "unbekannt";
    console.warn("Version von " + url + " nicht lesbar:", error);
  }
}

showVersion("backend-version", versionUrl);
// version.txt is written by the release workflow, so it is missing in a local checkout
showVersion("frontend-version", "version.txt");
