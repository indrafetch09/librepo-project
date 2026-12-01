# Frontend architecture

How the public and staff interface is assembled in this repository. Read this
with `docs/editing-example.md` (one worked change) and the two diagrams
`docs/diagrams/frontend-files.html` and `docs/diagrams/frontend-scope.html`
(where every editable file lives).

## The model

EPrints has **no frontend build step and no client-side app**. Every page is
HTML produced on the server:

- a **screen plugin** (Perl) builds an XHTML DOM for the page body;
- the **page template** wraps that body in the site shell (head, header,
  top navigation bar, footer) using named *pins*;
- **CSS and JS are concatenated** from `static/**/auto/` directories into two
  bundles at build time;
- **static pages** (`index.html`, `information.html`, …) are pre-rendered from
  `.xpage` sources into `html/en/`.

So "the frontend" is four different things: the shell, the assets, the
per-page HTML, and the pre-built pages. Each has its own source location.

## The pipeline

Dynamic page (search, deposit form, staff screens):

```
browser
  → Apache + mod_perl
  → EPrints::Apache::Rewrite        maps /style/auto-3.4.7.css → style/auto.css
  → cgi/users/home?screen=…         (or /cgi/search, /cgi/oai2 …)
  → EPrints::ScreenProcessor        ?screen= → plugin class, _action_* → method
  → EPrints::Plugin::Screen::*      builds the body DOM
  → cfg/templates/default.xml       pins: title, head, page, pagetop, login_status
  → XHTML response
```

Static page (homepage, help, policies):

```
cfg/lang/en/static/index.xpage
  → bin/generate_static  (make static)
  → html/en/index.html   ← the file Apache serves
```

The homepage is the one page where both paths matter: the `.xpage` produces the
body, the template produces the shell, and the result is written to disk.

## The layers

### Shell and assets

| Layer | Source | Merge rule | Apply |
|---|---|---|---|
| Page template | `archives/<id>/cfg/templates/default.xml` | by filename; archive replaces the theme's `default.xml` | `make reload` |
| Theme | `lib/themes/apw_themes/` (selected in `cfg.d/branding.pl`) | one theme at a time, `$c->{theme}` | `make reload` |
| Core CSS | `lib/static/style/auto/*.css` | concatenated in filename order | `make static` |
| Local CSS | `archives/<id>/cfg/static/style/auto/zzz_local.css` | same bundle, `zzz_` sorts last | `make static` |
| Theme CSS | `lib/themes/apw_themes/static/apw_template/styles/*.css` | loaded by the template **after** the bundle | copy into `cfg/static/apw_template/styles/` to override |
| Core JS | `lib/static/javascript/auto/*.js` | concatenated in filename order | `make static` |
| Local JS | `archives/<id>/cfg/static/javascript/auto/*.js` | same bundle, sorted last | `make static` |
| Theme JS | `apw_template/scripts/{skel,util,main}.js` | separate `<script>` tags after the bundle | copy into `cfg/static/apw_template/scripts/` |
| Images | `archives/<id>/cfg/static/images/` | by path; archive wins | `make static` |
| Favicon | `cfg/static/images/favicon.{ico,png}` | referenced by the template, **not** cache-busted automatically | `make static` |

### Content sources

| Layer | Source | Merge rule | Apply |
|---|---|---|---|
| Static pages | `cfg/lang/en/static/*.xpage` | by filename; archive overrides `flavours/pub_lib/...` | `make static` |
| Phrases (all UI text) | `cfg/lang/en/phrases/*.xml` | by phrase `id`; archive wins | `make reload` |
| Citations (record page) | `cfg/citations/eprint/default.xml` | by dataset name | `make reload` + `make citations` |
| Deposit / edit forms | `cfg/workflows/eprint/default.xml` | by dataset name | `make reload` |
| Browse views | `cfg/cfg.d/zz_mvp_views.pl` (`$c->{browse_views}`) | whole array replaced | `make views` |
| Summary page fields | `cfg/cfg.d/zz_mvp_render.pl` (`$c->{summary_page_metadata}`) | whole list replaced | `make reload` + `make abstracts` |
| Per-page HTML | `perl_lib/EPrints/Plugin/Screen/*.pm` | code, one class per screen | `make restart` |

The last row is the important one: **there is no template file per page**. The
search page, the deposit form, and the staff screens generate their HTML in
Perl. If a change needs new markup rather than new text or styling, it is a
screen plugin override, not a template edit.

### Generated output (never edit)

| Path | Produced by |
|---|---|
| `archives/<id>/html/en/*.html` | `make static` |
| `archives/<id>/html/en/style/auto.css` | `make static` |
| `archives/<id>/html/en/javascript/auto.js` | `make static` |
| `archives/<id>/html/en/images/`, `apw_template/` | `make static` (copied) |
| `archives/<id>/var/` | runtime (caches, indexer queue) |
| `archives/<id>/documents/` | uploaded files |
| `cfg/` at repo root | `make apache` |

## The head, in order

This is what the browser actually receives, and why overrides behave the way
they do:

```html
<title>… - <archive_name></title>
<link rel="icon" href="/images/favicon.png?v=2">
<link rel="icon" href="/images/favicon.ico?v=2">
<link rel="stylesheet" href="/style/auto-3.4.7.css?1795534236">   <!-- 1. our CSS bundle -->
<link rel="stylesheet" href="/apw_template/styles/font-awesome.min.css">
<link rel="stylesheet" href="//fonts.googleapis.com/…">
<script src="//ajax.googleapis.com/…/jquery-1.12.4.min.js"></script>
<link rel="stylesheet" href="/apw_template/styles/base.css">      <!-- 2. theme -->
<link rel="stylesheet" href="/apw_template/styles/site.css">      <!-- 3. theme -->
<link rel="stylesheet" href="/apw_template/styles/apw_main.css">  <!-- 4. theme -->
<script src="/javascript/auto-3.4.7.js?1794301810"></script>      <!-- 5. our JS bundle -->
<script src="/apw_template/scripts/skel.min.js"></script>
<script src="/apw_template/scripts/util.js"></script>
<script src="/apw_template/scripts/main.js"></script>
```

Two consequences:

1. **Our CSS loads before the theme.** A plain class selector in
   `zzz_local.css` loses to an equal-specificity rule in `site.css`. Raise
   specificity (`#main .ep_msg_message …`) or add a last `<link>` in the
   template.
2. **The bundles are cache-busted by mtime**, not by filename. The
   `?1795534236` is `auto_timestamp`, so any rebuild changes the URL and the
   browser refetches. Standalone files (images, favicon) get no such
   treatment — Apache sends `Expires` +30 days, which is why a replaced favicon
   needs `?v=2` in the template.

## Precedence, per type

The rule is always "same relative path, later directory wins", but the unit of
merge differs:

| Unit | Example | Conflict rule |
|---|---|---|
| filename | `cfg.d/*.pl`, `templates/*.xml` | later dir replaces the file; `cfg.d` then runs files in sorted name order |
| phrase id | `eprint_fieldname_title` | later definition wins |
| static path | `images/logo.png` | later dir wins |
| bundle filename | `style/auto/*.css` | later dir replaces the file with the same name; otherwise concatenated in name order |
| dataset name | `citations/eprint/default.xml` | later dir wins |

Directory order is: `lib/` → `flavours/pub_lib/` → `archives/<id>/cfg/`.

## Change map

| You want to change | Edit | Then |
|---|---|---|
| Logo, header, navigation bar, footer markup | `cfg/templates/default.xml` | `make reload` |
| Colours, spacing, banner | `cfg/static/style/auto/zzz_local.css` | `make static` |
| Page behaviour in the browser | `cfg/static/javascript/auto/*.js` | `make static` |
| A label or message | `cfg/lang/en/phrases/local.xml` | `make reload` + `make static` |
| Homepage body | `cfg/lang/en/static/index.xpage` | `make static` |
| Record page layout | `cfg/citations/eprint/default.xml` | `make reload` + `make citations` |
| Deposit form fields and order | `cfg/workflows/eprint/default.xml` | `make reload` |
| Browse pages | `cfg/cfg.d/zz_mvp_views.pl` | `make views` |
| Which fields the record page lists | `cfg/cfg.d/zz_mvp_render.pl` | `make reload` + `make abstracts` |
| A whole new page's HTML | a Screen plugin in `cfg/plugins/` | `make reload` + `make restart` |

## Caching

Three layers, each with its own invalidation:

| Layer | Holds | Invalidate |
|---|---|---|
| Browser | `index.html`, bundles, images | bundle URL changes on rebuild; static pages and images need a hard refresh |
| mod_perl | phrases, templates, config | `make restart` (10 s) |
| Static build | `html/en/` | `make static` |

`curl` bypasses the browser, so it is the quickest way to tell which layer is
stale.

## Traps

1. **The theme loads after us.** Specificity or a template `<link>`; see above.
2. **Static pages are files.** `index.html` keeps its old copy until a hard
   refresh, even after `make static`.
3. **`make static` only rewrites `auto.js` / `auto.css` when a source is
   *newer*** (`EPrints::Update::Static::update_auto` compares mtimes). A JS file
   copied in with an old timestamp is silently skipped. If a new file does not
   appear in the bundle, `touch` it (or delete `html/en/javascript/auto.js`)
   and run `make static` again.
   *Current state:* `99_uploadmethod_file_max_size.js` is not in the bundle for
   this reason. It is harmless — it sets the same value as the default
   (`1024 * 1024 * 1024`) — but it is a live example of the trap.
4. **Generated HTML looks editable and is not.** `html/en/*.html` is rewritten
   on every build.
5. **`cfg/` at the repo root is Apache config**, not site config. Site config is
   `archives/<id>/cfg/`.

## Boundaries

- Text, colour, layout of existing pages → the archive `cfg/` tree.
- New markup for a page that already exists → override its Screen plugin.
- New page type, new route, new export → plugin + `make restart`.
- Never patch `lib/`, `flavours/`, `perl_lib/`, or `cgi/`; copy the file into
  `archives/<id>/cfg/` at the same relative path.
