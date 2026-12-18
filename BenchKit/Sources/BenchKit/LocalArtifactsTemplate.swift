import Foundation

extension LocalArtifacts {
    /// A new page: complete and good-looking before the agent touches it,
    /// so the result is decent even when only part of it gets rewritten.
    /// Light and dark come from the same tokens, so a page can't end up
    /// with dark text on a dark background.
    public static func template(_ info: Info) -> String {
        let title = escape(info.title)
        return """
        <!doctype html>
        <html lang="en">
        <head>
        <meta charset="utf-8">
        <meta name="viewport" content="width=device-width, initial-scale=1">
        <title>\(title)</title>
        \(info.metaTag)
        <!--
          Made with `bench artifact new`. Run `bench artifact guide` for the rules.
          Replace the sample content in <main> with the real thing. Keep the
          tokens and base styles, and delete the sample blocks you don't use.
        -->
        <style>
        :root {
          color-scheme: light dark;
          --bg: #faf9f7;
          --surface: #ffffff;
          --surface-2: #f2f0ec;
          --text: #1d1b18;
          --muted: #6b665e;
          --border: #e4e0d8;
          --accent: #3b5bdb;
          --accent-soft: #e7ecff;
          --good: #2f9e44;
          --warn: #e67700;
          --bad: #e03131;
          --radius: 12px;
          --shadow: 0 1px 2px rgb(0 0 0 / 0.05), 0 4px 16px rgb(0 0 0 / 0.04);
          --font: -apple-system, BlinkMacSystemFont, "SF Pro Text", "Inter", "Segoe UI", system-ui, sans-serif;
          --mono: ui-monospace, "SF Mono", Menlo, monospace;
        }
        @media (prefers-color-scheme: dark) {
          :root {
            --bg: #161513;
            --surface: #1f1e1b;
            --surface-2: #2a2825;
            --text: #edeae4;
            --muted: #a29d94;
            --border: #34312d;
            --accent: #8ca2ff;
            --accent-soft: #232a45;
            --good: #69db7c;
            --warn: #ffa94d;
            --bad: #ff8787;
            --shadow: 0 1px 2px rgb(0 0 0 / 0.4);
          }
        }
        * { box-sizing: border-box; }
        html { -webkit-text-size-adjust: 100%; }
        body {
          margin: 0;
          background: var(--bg);
          color: var(--text);
          font: 15px/1.55 var(--font);
          -webkit-font-smoothing: antialiased;
        }
        main { max-width: 960px; margin: 0 auto; padding: 48px 16px 80px; }
        h1, h2, h3 { line-height: 1.2; letter-spacing: -0.01em; margin: 0 0 8px; }
        h1 { font-size: clamp(28px, 4vw, 36px); }
        h2 { font-size: 20px; margin-top: 40px; }
        h3 { font-size: 15px; }
        p { margin: 0 0 12px; }
        a { color: var(--accent); }
        code { font: 0.9em var(--mono); background: var(--surface-2); padding: 1px 5px; border-radius: 5px; }
        .eyebrow { color: var(--accent); font-size: 12px; font-weight: 600; text-transform: uppercase; letter-spacing: 0.08em; margin-bottom: 8px; }
        .lede { color: var(--muted); font-size: 17px; max-width: 62ch; }
        .grid { display: grid; gap: 12px; grid-template-columns: repeat(auto-fit, minmax(220px, 1fr)); margin-top: 16px; }
        .card { background: var(--surface); border: 1px solid var(--border); border-radius: var(--radius); padding: 16px; box-shadow: var(--shadow); }
        .card p { color: var(--muted); margin: 0; }
        .stat { font-size: 28px; font-weight: 650; letter-spacing: -0.02em; }
        .pill { display: inline-block; font-size: 12px; font-weight: 600; padding: 2px 8px; border-radius: 999px; background: var(--accent-soft); color: var(--accent); }
        .callout { border-left: 3px solid var(--accent); background: var(--accent-soft); padding: 12px 16px; border-radius: 0 var(--radius) var(--radius) 0; margin: 16px 0; }
        .table-wrap { overflow-x: auto; margin-top: 16px; border: 1px solid var(--border); border-radius: var(--radius); }
        table { width: 100%; border-collapse: collapse; background: var(--surface); }
        th, td { text-align: left; padding: 10px 14px; border-bottom: 1px solid var(--border); white-space: nowrap; }
        th { font-size: 12px; color: var(--muted); font-weight: 600; background: var(--surface-2); }
        tr:last-child td { border-bottom: 0; }
        /* A phone for app mockups: put a screen's content inside .screen.
           It starts phone-shaped and grows with a long screen, so nothing is cut off. */
        .device { width: 300px; max-width: 100%; border-radius: 44px; padding: 10px; background: #111; box-shadow: 0 0 0 1px var(--border), var(--shadow); margin: 16px auto; }
        .device .screen { min-height: 610px; border-radius: 34px; overflow: hidden; background: var(--surface); display: flex; flex-direction: column; }
        .row { display: flex; gap: 12px; flex-wrap: wrap; align-items: flex-start; }
        @media (max-width: 600px) { main { padding-top: 32px; } }
        </style>
        </head>
        <body>
        <main>
          <header>
            <div class="eyebrow">Mockup</div>
            <h1>\(title)</h1>
            <p class="lede">One or two sentences on what this page shows and why it matters. Lead with the point.</p>
          </header>

          <h2>Sample cards</h2>
          <div class="grid">
            <div class="card"><div class="stat">42</div><p>A number that matters</p></div>
            <div class="card"><h3>A short title</h3><p>A line of detail that explains it.</p></div>
            <div class="card"><span class="pill">Status</span><p style="margin-top:8px">Something with a state.</p></div>
          </div>

          <div class="callout">A callout for the one thing a reader must not miss.</div>

          <h2>Sample table</h2>
          <div class="table-wrap">
            <table>
              <thead><tr><th>Item</th><th>Owner</th><th>Status</th></tr></thead>
              <tbody>
                <tr><td>First item</td><td>Someone</td><td><span class="pill">In progress</span></td></tr>
                <tr><td>Second item</td><td>Someone else</td><td><span class="pill">Done</span></td></tr>
              </tbody>
            </table>
          </div>

          <h2>Sample phone screen</h2>
          <div class="device"><div class="screen">
            <div style="padding:52px 16px 12px"><h3 style="font-size:22px">Screen title</h3></div>
            <div style="padding:0 16px"><div class="card"><p>Real content from the app goes here.</p></div></div>
          </div></div>
        </main>
        </body>
        </html>

        """
    }

    /// The rules a page is made by, printed by `bench artifact new` and
    /// `bench artifact guide` so they cost a session nothing until it
    /// makes a page.
    public static let guide = """
        How to make a good artifact

        What it is: one self-contained HTML file the user looks at in a Workbench tab. \
        It reloads by itself each time you save, so edit it in place with your normal file tools.

        1. Pick the shape before writing:
           - Mockup: the real screen, at real size, with the app's real names, copy and data. \
        Use the .device frame for phone screens; it grows to fit, so show the whole screen rather than scrolling inside it. \
        Show 2 or 3 states side by side when the question is about a flow.
           - Explainer: start with the one-sentence answer, then a diagram (inline SVG) or numbered steps, then detail.
           - Report or dashboard: the headline numbers first as cards, then a table or chart. Label units.
           - Plan or comparison: a table people can scan, a clear recommendation, and the open questions.
        2. Use real content from this project. Read the code, docs or data first. Never lorem ipsum or "Item 1".
        3. Keep the template's tokens (--bg, --text, --accent and the rest) and base styles. \
        Use the tokens for every color so light and dark mode both work. Never hard-code a dark text color.
        4. One file: CSS and JS inline. Scripts only from cdnjs.cloudflare.com, cdn.jsdelivr.net or unpkg.com, \
        with an exact version. No build step. Images as inline SVG or data: URIs.
        5. It must work at phone width (no sideways scrolling) and at a wide window.
        6. Keep it focused: one page answers one ask. Cut sections that don't serve it.
        7. Look at it before you say it's done: `bench page shot --tab <file name>` saves a picture you can read. \
        Fix what looks wrong, then look again.
        8. An artifact isn't part of the code: don't commit it, make a branch for it, or build it somewhere else and \
        copy it in. Write it straight into the file `bench artifact new` made.
        9. Tell the user it's open in a tab and what to look at. Don't paste the HTML into the chat.
        10. When they ask for changes, edit the same file. Make a new artifact only for a different thing.
        """
}
