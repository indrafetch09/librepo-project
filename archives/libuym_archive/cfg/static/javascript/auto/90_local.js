/*
 * This javascript file will be loaded after all the system files.
 * (so other javascript functions will already be loaded)
 *
 * Javascript files are loaded in alphabetic order, hence the "90"
 * in the filename to force it to load after the other files!
 *
 * To totally replace a system js file, create a file of the same
 * name in this directory. eg. 50_preview.js
 *
 */

(function () {
  "use strict";

  var ICON_MAP = {
    "message.png": "fa-info-circle ep-fa-msg-icon",
    "warning.png": "fa-exclamation-triangle ep-fa-msg-icon",
    "warning-icon.png": "fa-exclamation-triangle ep-fa-inline-warn",
    "error.png": "fa-times-circle ep-fa-msg-icon",
    "help.png": "fa-question-circle ep-fa-help",
    "help.gif": "fa-question-circle ep-fa-help",
    "plus.png": "fa-plus-square-o ep-fa-toggle",
    "minus.png": "fa-minus-square-o ep-fa-toggle",
    "required.png": "fa-asterisk ep-fa-required",
    "delete.png": "fa-times ep-fa-danger",
    "close.gif": "fa-times ep-fa-danger",
    "lightbox/close.gif": "fa-times ep-fa-danger",
    "left.png": "fa-arrow-left",
    "right.png": "fa-arrow-right",
    "multi_up.png": "fa-chevron-up",
    "multi_down.png": "fa-chevron-down",
    "multi_up_dim.png": "fa-chevron-up ep-fa-dim",
    "multi_down_dim.png": "fa-chevron-down ep-fa-dim",
    "sorting_up_arrow.gif": "fa-sort-asc",
    "sorting_down_arrow.gif": "fa-sort-desc",
    "loading.gif": "fa-spinner fa-spin ep-fa-loading",
    "lightbox/loading.gif": "fa-spinner fa-spin ep-fa-loading",
    "feed-icon-14x14.png": "fa-rss-square ep-fa-feed",
    "locked.png": "fa-lock",
    "tick.png": "fa-check-square-o",
    "checkbox_tick.png": "fa-check-square-o",
    "checkbox_empty.png": "fa-square-o",
    "checkbox_cross.png": "fa-times-rectangle-o ep-fa-danger",
    "reflink.png": "fa-external-link",
    "tool-icon.png": "fa-wrench",
    "action_view.png": "fa-eye",
    "action_edit.png": "fa-pencil",
    "action_deposit.png": "fa-upload",
    "action_approve.png": "fa-check",
    "action_bounce.png": "fa-undo",
    "action_reject.png": "fa-ban ep-fa-danger",
    "action_remove.png": "fa-trash-o ep-fa-danger",
    "action_convert.png": "fa-exchange",
    "action_extract.png": "fa-folder-open-o",
    "action_files.png": "fa-files-o",
    "action_unpack.png": "fa-archive",
    "action_up.png": "fa-arrow-up",
    "action_down.png": "fa-arrow-down",
    "action_deprecate.png": "fa-archive",
    "fileicons/application_pdf.png": "fa-file-pdf-o ep-fa-file",
    "fileicons/application_msword.png": "fa-file-word-o ep-fa-file",
    "fileicons/application_rtf.png": "fa-file-word-o ep-fa-file",
    "fileicons/application_vnd.ms-excel.png": "fa-file-excel-o ep-fa-file",
    "fileicons/application_vnd.ms-powerpoint.png": "fa-file-powerpoint-o ep-fa-file",
    "fileicons/slideshow.png": "fa-file-powerpoint-o ep-fa-file",
    "fileicons/application_zip.png": "fa-file-archive-o ep-fa-file",
    "fileicons/application_x-compressed.png": "fa-file-archive-o ep-fa-file",
    "fileicons/application_x-gzip.png": "fa-file-archive-o ep-fa-file",
    "fileicons/application_bzip2.png": "fa-file-archive-o ep-fa-file",
    "fileicons/archive.png": "fa-file-archive-o ep-fa-file",
    "fileicons/audio.png": "fa-file-audio-o ep-fa-file",
    "fileicons/video.png": "fa-file-video-o ep-fa-file",
    "fileicons/image.png": "fa-file-image-o ep-fa-file",
    "fileicons/text_html.png": "fa-file-code-o ep-fa-file",
    "fileicons/text_xml.png": "fa-file-code-o ep-fa-file",
    "fileicons/application_rdf+xml.png": "fa-file-code-o ep-fa-file",
    "fileicons/text_n3.png": "fa-file-code-o ep-fa-file",
    "fileicons/latex.png": "fa-file-code-o ep-fa-file",
    "fileicons/text.png": "fa-file-text-o ep-fa-file",
    "fileicons/text_plain.png": "fa-file-text-o ep-fa-file",
    "fileicons/application_postscript.png": "fa-file-o ep-fa-file",
    "fileicons/other.png": "fa-file-o ep-fa-file",
    "fileicons/unknown.png": "fa-file-o ep-fa-file"
  };

  function resolveIconClasses(src) {
    if (!src) return null;
    var idx = src.indexOf("/style/images/");
    if (idx === -1) return null;
    var rel = src.slice(idx + "/style/images/".length).split(/[?#]/)[0];
    if (ICON_MAP[rel]) return ICON_MAP[rel];
    if (rel.indexOf("fileicons/") === 0) return "fa-file-o ep-fa-file";
    return null;
  }

  function buildFaElement(iconClasses, extraClasses, title, id) {
    var i = document.createElement("i");
    i.className = "fa " + iconClasses + " ep-fa-icon" + (extraClasses ? " " + extraClasses : "");
    i.setAttribute("aria-hidden", "true");
    if (title) i.setAttribute("title", title);
    if (id) i.id = id;
    return i;
  }

  function upgradeImage(img) {
    if (!img || img.dataset.epFaReplaced === "1") return;
    var iconClasses = resolveIconClasses(img.getAttribute("src") || img.src);
    if (!iconClasses) return;

    var label = img.getAttribute("title") || img.getAttribute("alt") || "";
    var fa = buildFaElement(iconClasses, img.className, label, img.id);

    var parent = img.parentElement;
    if (parent && parent.tagName === "A" && !parent.getAttribute("aria-label") && label) {
      if (!parent.textContent.trim()) {
        parent.setAttribute("aria-label", label);
      }
      if (!parent.getAttribute("title")) {
        parent.setAttribute("title", label);
      }
    }

    img.dataset.epFaReplaced = "1";
    if (parent) {
      parent.replaceChild(fa, img);
    }
  }

  function upgradeImageInput(input) {
    if (!input || input.dataset.epFaReplaced === "1") return;
    var iconClasses = resolveIconClasses(input.getAttribute("src") || input.src);
    if (!iconClasses) return;

    var parent = input.parentElement;
    if (!parent || parent.classList.contains("ep-fa-input-wrap")) return;

    var label = input.getAttribute("title") || input.getAttribute("alt") || input.value || "";
    var wrap = document.createElement("span");
    wrap.className = "ep-fa-input-wrap";
    if (input.classList.contains("ep_form_action_icon")) {
      wrap.classList.add("ep-fa-action-wrap");
    }
    if (label) wrap.setAttribute("title", label);

    var fa = buildFaElement(iconClasses, "", label, "");
    input.dataset.epFaReplaced = "1";
    input.classList.add("ep-fa-native-input");

    parent.insertBefore(wrap, input);
    wrap.appendChild(fa);
    wrap.appendChild(input);
  }

  function upgradeInlineBackgrounds(root) {
    var selector = '[style*="style/images/warning-icon.png"]';
    var els = root.querySelectorAll ? root.querySelectorAll(selector) : [];
    for (var i = 0; i < els.length; i++) {
      var el = els[i];
      if (el.dataset.epFaReplaced === "1") continue;
      el.dataset.epFaReplaced = "1";
      el.style.backgroundImage = "none";
      el.style.paddingLeft = "0";
      var fa = buildFaElement("fa-exclamation-triangle ep-fa-inline-warn", "", "", "");
      el.insertBefore(document.createTextNode(" "), el.firstChild);
      el.insertBefore(fa, el.firstChild);
    }
  }

  function upgradeIcons(root) {
    if (!root || root.nodeType !== 1) return;

    if (root.tagName === "IMG") {
      upgradeImage(root);
      return;
    }
    if (root.tagName === "INPUT" && root.type === "image") {
      upgradeImageInput(root);
      return;
    }

    var imgs = root.querySelectorAll('img[src*="/style/images/"]');
    for (var i = 0; i < imgs.length; i++) {
      upgradeImage(imgs[i]);
    }

    var inputs = root.querySelectorAll('input[type="image"][src*="/style/images/"]');
    for (var j = 0; j < inputs.length; j++) {
      upgradeImageInput(inputs[j]);
    }

    upgradeInlineBackgrounds(root);
  }

  function init() {
    upgradeIcons(document.body);

    if (typeof MutationObserver === "undefined" || !document.body) return;
    var observer = new MutationObserver(function (mutations) {
      for (var i = 0; i < mutations.length; i++) {
        var added = mutations[i].addedNodes;
        for (var j = 0; j < added.length; j++) {
          if (added[j].nodeType === 1) {
            upgradeIcons(added[j]);
          }
        }
      }
    });
    observer.observe(document.body, { childList: true, subtree: true });
  }

  if (document.readyState === "loading") {
    document.addEventListener("DOMContentLoaded", init);
  } else {
    init();
  }
})();
