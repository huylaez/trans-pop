// Shows the latest release version next to the download button.
// The download links themselves never change: they point at
// releases/latest/download/TransPop.dmg, so the page works without this script.

(async () => {
  const labels = document.querySelectorAll(".release-version");
  if (labels.length === 0) return;

  try {
    const response = await fetch("https://api.github.com/repos/huylaez/trans-pop/releases/latest", {
      headers: { Accept: "application/vnd.github+json" },
    });
    if (!response.ok) return;

    const release = await response.json();
    const version = String(release.tag_name || "").replace(/^v/, "");
    if (!version) return;

    const date = release.published_at
      ? new Date(release.published_at).toLocaleDateString("en", { year: "numeric", month: "short", day: "numeric" })
      : null;

    for (const label of labels) {
      label.textContent = date ? `Version ${version} · ${date}` : `Version ${version}`;
    }
  } catch {
    // Offline or rate-limited: keep the static label.
  }
})();
