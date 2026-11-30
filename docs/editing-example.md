# Worked example: editing the homepage

This is a real change made to this repository, recorded file by file. It is
the shortest complete loop in the project: **text → page body → style**, three
files, two commands, about two seconds of build time.

Use it as the template for every frontend edit. The commands and the failure
modes are the same for the record page, the deposit form, and the browse views.

## Before and after

Before — EPrints placeholder copy, and the "Start customising" link is white on
a teal bar, so it is almost invisible:

![Homepage before the edit](images/homepage-before.png)

After — the real repository name, English copy that matches the rest of the UI,
and a readable welcome banner:

![Homepage after the edit](images/homepage-after.png)

## What changed

| Result | Layer | File |
|---|---|---|
| Site name becomes **Universitas Yatsi Madani Repository** everywhere | phrase | `archives/libuym_archive/cfg/lang/en/phrases/archive_name.xml` |
| Homepage heading, welcome text, footer, and menu labels rewritten | phrase + page body | `.../phrases/local.xml`, `.../lang/en/static/index.xpage` |
| Welcome banner restyled, invisible link fixed | style | `.../cfg/static/style/auto/zzz_local.css` |

Nothing in `lib/`, `flavours/`, or `perl_lib/` was touched. All three files are
inside the archive, which is the only place a change belongs.

---

## Step 1 — the site name (one line)

`archives/libuym_archive/cfg/lang/en/phrases/archive_name.xml`

```xml
<epp:phrase id="archive_name">Universitas Yatsi Madani Repository</epp:phrase>
```

`archive_name` is used by the page template (`<title>… - <archive_name>`), the
homepage heading, the OAI footer, and the RSS/Atom feed titles. One line, five
places updated.

> Phrases are merged by `id`. To change any built-in string, add an
> `<epp:phrase id="…">` with the same id to a file in `cfg/lang/en/phrases/`.
> Never edit `lib/lang/en/phrases/system.xml`.

## Step 2 — the page body (override by path)

The homepage is not generated from a template in `templates/`. It is a static
page, and its source is an `.xpage` file. The effective default is:

```
flavours/pub_lib/lang/en/static/index.xpage
```

To change it, copy it to the archive at the **same relative path**:

```bash
mkdir -p archives/libuym_archive/cfg/lang/en/static
cp flavours/pub_lib/lang/en/static/index.xpage \
   archives/libuym_archive/cfg/lang/en/static/index.xpage
```

Then edit the block inside `<xpage:body>`:

```xml
<div class="ep_msg_message">
  <div class="ep_msg_message_content">
    <div class="ep_msg_message_icon" style="width: 32px;">
      <img alt="Message" src="{$config{rel_path}}/style/images/message.png" />
    </div>
    <div class="ep_msg_message_text"><epc:phrase ref="archive_name" /> collects theses, dissertations, and other scholarly work from every faculty. Use the search box above, or browse by year, faculty, and study programme.</div>
  </div>
</div>
```

and the page title, which becomes the `<h1>`:

```xml
<xpage:title>Welcome to the <epc:phrase ref="archive_name" /></xpage:title>
```

and the OAI footer at the bottom of the same file:

```xml
<epc:phrase ref="archive_name" /> supports <a href="https://www.openarchives.org"><abbr title="Open Archives Protocol for Metadata Harvesting v2.0">OAI 2.0</abbr></a> with a base URL of <code><epc:print expr="$config{perl_url}" />/oai2</code>
```

Three things to notice:

- `<epc:phrase ref="archive_name" />` keeps the name dynamic. If the name
  changes again, all three places follow.
- The file is XML with EPrints control tags (`epc:`). An unclosed tag breaks
  the whole page with a 500, so keep the structure when editing.
- The heading comes from `<xpage:title>`, not from a separate `<h1>`. The
  template wraps that value in `<h1 class="ep_tm_pagetitle">`.

The build output is `archives/libuym_archive/html/en/index.html`. **Never edit
that file** — it is rewritten by `make static`.

## Step 3 — the menu labels (phrases)

The five homepage menu entries come from `system.xml`, so they are overridden
in `local.xml` by id:

```xml
<!-- Homepage menu -->
<epp:phrase id="homepage_menu_option_latest:title">Recent Submissions</epp:phrase>
<epp:phrase id="homepage_menu_option_latest:desc">Theses and papers deposited in the last seven days.</epp:phrase>
<epp:phrase id="homepage_menu_option_search:title">Search the Repository</epp:phrase>
<epp:phrase id="homepage_menu_option_search:desc">Search every metadata field, or use the quick search at the top of the page.</epp:phrase>
<epp:phrase id="homepage_menu_option_browse:title">Browse the Repository</epp:phrase>
<epp:phrase id="homepage_menu_option_browse:desc">Browse by year, faculty, study programme, subject, or author.</epp:phrase>
<epp:phrase id="homepage_menu_option_about:title">About the Repository</epp:phrase>
<epp:phrase id="homepage_menu_option_about:desc">What this repository holds and who runs it.</epp:phrase>
<epp:phrase id="homepage_menu_option_policies:title">Repository Policies</epp:phrase>
<epp:phrase id="homepage_menu_option_policies:desc">Deposit, access, and reuse rules for this repository.</epp:phrase>
```

Note the `:title` and `:desc` suffixes — they are part of the id, not a
namespace. A typo produces no error, just an unchanged label.

These ten lines are optional: without them the menu still renders in English,
using the built-in text. They exist to control the wording, which is what you
want when the repository has a house style ("study programme" vs "course",
"faculty" vs "division").

## Step 4 — the style (and the trap)

`archives/libuym_archive/cfg/static/style/auto/zzz_local.css`

The obvious rule does **not** work:

```css
/* loses — the theme is loaded later */
.ep_msg_message_content { background-color: #f5f5f5; }
```

The theme (`apw_themes`) styles the same class in
`apw_template/styles/site.css` with a teal background. Our stylesheet is
compiled into `/style/auto-3.4.7.css`, and the page template loads it **before**
the theme:

```html
<link rel="stylesheet" href="/style/auto-3.4.7.css">          <!-- ours, first -->
<link rel="stylesheet" href="/apw_template/styles/site.css">  <!-- theme, last -->
```

So a plain class selector loses on source order. Raising the specificity wins:

```css
#main .ep_msg_message .ep_msg_message_content {
  background-color: #f5f5f5;
  background-image: none;
  border: 1px solid #dcdcdc;
  border-left: 4px solid #bf4520;
  border-radius: 3px;
  color: #2d3142;
}

#main .ep_msg_message .ep_msg_message_text {
  color: #2d3142;
  font-size: 0.95rem;
  line-height: 1.6;
}

#main .ep_msg_message .ep_msg_message_text a {
  color: #2e5aa8;
  font-weight: 600;
}
```

`#main` is the page wrapper in `cfg/templates/default.xml`. It is enough to beat
`.ep_msg_message_content` (1 id + 2 classes vs 1 class).

If you ever need to override a lot of theme rules, the cleaner fix is to add a
last `<link>` to the archive's own stylesheet in
`cfg/templates/default.xml` — that is a template edit, one level harder.

---

## The commands

```bash
make reload    # phrases, config — ~1.0 s
make static    # rebuild html/en/index.html and the compiled CSS — ~1.2 s
```

Then reload the page in the browser. If the CSS looks stale, hard-refresh
(`Ctrl+Shift+R`); the combined stylesheet is cached by the browser.

## When the page still shows the old text

Three caches sit between the file on disk and what you see:

| Cache | What it holds | Clear it |
|---|---|---|
| Browser | the built `index.html` and `/style/auto-3.4.7.css` | `Ctrl+Shift+R` |
| mod_perl (dynamic pages) | phrases and config loaded on first request | `make restart` (about 10 s) |
| Static build | `html/en/index.html`, the combined CSS | `make static` |

So the reliable sequence after any text change is:

```bash
make reload     # write the config cache
make restart    # clear mod_perl's in-memory phrases
make static     # rebuild the static pages
```

and then a hard refresh. `curl` bypasses the browser cache, so if this

```bash
curl -s http://localhost/ | grep -o '<title>[^<]*</title>'
```

shows the new title but the browser does not, the problem is the browser, not
the server.

Static pages are the worst case: `index.html` is a plain file with its own
cache headers, so a normal reload can keep the old copy for minutes. A hard
refresh is not optional there.

`make static` prints:

```
Unrecognised file in website: .../html/en/images/epm/orcid.png
```

That warning is unrelated and harmless — it is a leftover from an EPM install.

## How to verify without a browser

```bash
curl -s http://localhost/ | grep -o '<title>[^<]*</title>'
# <title>Welcome to the Universitas Yatsi Madani Repository - Universitas Yatsi Madani Repository</title>

curl -s http://localhost/ | grep -A1 'ep_tm_pagetitle'
# <h1 class="ep_tm_pagetitle">
#   Welcome to the Universitas Yatsi Madani Repository
```

If the old text is still there, you edited a file that is not in the config
chain, or you forgot `make static` — phrases are baked into the static page.

The tab title repeats the repository name because the template renders
`<title>{page title} - {archive_name}</title>`. To change that, edit
`cfg/templates/default.xml`.

## How to undo

```bash
git checkout -- \
  archives/libuym_archive/cfg/lang/en/phrases/archive_name.xml \
  archives/libuym_archive/cfg/lang/en/phrases/local.xml \
  archives/libuym_archive/cfg/static/style/auto/zzz_local.css
rm -r archives/libuym_archive/cfg/lang/en/static
make reload && make static
```

Nothing else in the repository was modified, and no database row changed — this
is why frontend edits are safe.

## What is still not English

The public homepage is now English, but `cfg/lang/en/phrases/local.xml` still
carries Indonesian overrides for the staff side:

- deposit and edit form labels — `Judul`, `Penulis`, `Fakultas`,
  `Program Studi`, `Pembimbing`, `Bahasa`;
- browse view names — `Tahun`, `Jenis Karya`, `Fakultas`, …;
- record page buttons — `Unduh`, `Minta salinan`.

To switch them, edit the values in the same file; the ids stay unchanged. Do
**not** simply delete the block: the custom fields (`study_program`, `advisor`,
`language`) have no built-in English phrase, so they would lose their label.
For the core fields, deleting the override falls back to `system.xml`, which is
already English.

Two blocks on every page are hard-coded in `cfg/templates/default.xml`, not in
phrases: the `USER MENU` label above the sidebar and the top navigation links
(`home`, `about`, `Browse`, `Help`, `Policies`, `Statistic`). Changing those is
a template edit — same path-override rule, but a mistake there breaks every
page, so test on one screen first and keep the XML structure intact.

## Exercise

1. Change only the welcome paragraph — one file, `make static`.
2. Change the accent on the banner from `#bf4520` to the faculty colour — one
   file, `make static`.
3. Add a sixth menu entry — this needs `homepage_menu()` in `cfg.d`, not a
   phrase; start from `docs/editing-backend.md`.
