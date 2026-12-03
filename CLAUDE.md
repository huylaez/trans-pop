# TransPop landing page

This is the `landing` branch: an orphan branch (no shared history with `main`) that holds only the static landing page for TransPop, served by GitHub Pages. The app's code, docs and rules live on `main`.

## Rules

- Never merge `main` into this branch or this branch into `main`, and never start app work from here: feature branches come from `main`.
- The branch is protected: no deletion, no force push.
- Plain static HTML, CSS and JS. No build step, no frameworks, no third-party code, fonts, CDNs or analytics.
- Everything is in English. Don't name other apps, projects or libraries.
- Download links always point at `https://github.com/huylaez/trans-pop/releases/latest/download/TransPop.dmg`, never at a versioned file. The page must work without JavaScript; `main.js` only adds the version label.

## Content

- Facts (features, shortcuts, requirements, install steps, privacy) come from `main`'s README: `git show main:README.md`. Don't invent or promise features the app doesn't have.
- Screenshots in `assets/images/` are copies of `main`'s `docs/images/`. To refresh one: `git show main:docs/images/<name>.png > assets/images/<name>.png`.

## Preview

```bash
python3 -m http.server 8000
```

Then open http://localhost:8000.
