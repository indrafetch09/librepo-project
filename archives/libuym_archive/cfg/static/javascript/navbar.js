/*
 * Top navigation bar behaviour:
 * - Highlights the active link (and dropdown item) for the current path.
 * - Toggles the Browse dropdown on click/touch and closes it on outside click.
 * - Collapses the logged-in EPrints key-tools toolbar into an Account menu.
 */
(function () {
  "use strict";

  function normalizePath(path) {
    return (path || "/")
      .replace(/\/index\.html$/, "/")
      .replace(/(.+)\/+$/, "$1");
  }

  function directChildLink(el) {
    for (var i = 0; i < el.children.length; i++) {
      if (el.children[i].tagName === "A") {
        return el.children[i];
      }
    }
    return null;
  }

  function initActiveNav() {
    var currentPath = normalizePath(window.location.pathname);

    function matchesPath(linkPath) {
      if (linkPath === "/") {
        return currentPath === "/";
      }
      return (
        currentPath === linkPath || currentPath.indexOf(linkPath + "/") === 0
      );
    }

    var items = document.querySelectorAll("#navbar .navbar-menu > li");
    for (var i = 0; i < items.length; i++) {
      var item = items[i];
      var topLink = directChildLink(item);
      if (!topLink) {
        continue;
      }

      var childMatched = false;
      var dropdownLinks = item.querySelectorAll(".dropdown a");
      for (var j = 0; j < dropdownLinks.length; j++) {
        var childLink = dropdownLinks[j];
        if (matchesPath(normalizePath(childLink.pathname))) {
          childLink.classList.add("active");
          childLink.setAttribute("aria-current", "page");
          childMatched = true;
        }
      }

      if (childMatched || matchesPath(normalizePath(topLink.pathname))) {
        item.classList.add("active");
        if (!childMatched) {
          topLink.setAttribute("aria-current", "page");
        }
      }
    }
  }

  function initBrowseDropdown() {
    var openers = document.querySelectorAll("#navbar .has-dropdown .opener");
    for (var i = 0; i < openers.length; i++) {
      openers[i].addEventListener("click", function (event) {
        event.preventDefault();
        if (this.parentElement) {
          var isOpen = this.parentElement.classList.toggle("open");
          this.setAttribute("aria-expanded", isOpen ? "true" : "false");
          if (!isOpen) {
            this.blur();
          }
        }
      });
    }

    document.addEventListener("click", function (event) {
      if (event.target && event.target.closest("#navbar .has-dropdown")) {
        return;
      }
      var openDropdowns = document.querySelectorAll(
        "#navbar .has-dropdown.open",
      );
      for (var j = 0; j < openDropdowns.length; j++) {
        openDropdowns[j].classList.remove("open");
      }
    });
  }

  function initAccountMenu() {
    var tools = document.querySelector("#navbar .navbar-user .ep_tm_key_tools");
    if (!tools || !tools.querySelector(".logged_in_as")) {
      return;
    }

    var account = document.createElement("div");
    account.className = "navbar-account";

    var toggle = document.createElement("button");
    toggle.type = "button";
    toggle.className = "navbar-account-toggle";
    toggle.innerHTML = 'Akun <i class="fa fa-angle-down"></i>';

    var menu = document.createElement("ul");
    menu.className = "navbar-account-menu";

    var who = tools.querySelector(".logged_in_as .ep_name_citation");
    if (who) {
      var nameLi = document.createElement("li");
      nameLi.className = "account-name";
      nameLi.innerHTML = "Masuk sebagai " + who.innerHTML;
      menu.appendChild(nameLi);
    }

    var toolItems = tools.querySelectorAll("li");
    for (var i = 0; i < toolItems.length; i++) {
      var li = toolItems[i];
      if (li.querySelector(".logged_in_as")) {
        continue;
      }
      var link = li.querySelector("a");
      if (link) {
        var itemLi = document.createElement("li");
        itemLi.appendChild(link.cloneNode(true));
        menu.appendChild(itemLi);
      }
    }

    account.appendChild(toggle);
    account.appendChild(menu);
    tools.style.display = "none";
    tools.parentNode.insertBefore(account, tools.nextSibling);

    toggle.addEventListener("click", function (event) {
      event.preventDefault();
      event.stopPropagation();
      account.classList.toggle("open");
    });

    document.addEventListener("click", function (event) {
      if (!event.target || !event.target.closest(".navbar-account")) {
        account.classList.remove("open");
      }
    });
  }

  function initMobileBurger() {
    var navbar = document.getElementById("navbar");
    var burger = navbar ? navbar.querySelector(".navbar-burger") : null;
    if (!navbar || !burger) {
      return;
    }

    function setOpen(open) {
      navbar.classList.toggle("menu-open", open);
      burger.setAttribute("aria-expanded", open ? "true" : "false");
    }

    burger.addEventListener("click", function (event) {
      event.preventDefault();
      event.stopPropagation();
      setOpen(!navbar.classList.contains("menu-open"));
    });

    document.addEventListener("click", function (event) {
      if (event.target && !event.target.closest("#navbar")) {
        setOpen(false);
      }
    });

    document.addEventListener("keydown", function (event) {
      if (event.key === "Escape") {
        setOpen(false);
      }
    });
  }

  function initAuthButtonIcons() {
    var tools = document.querySelector("#navbar .navbar-user .ep_tm_key_tools");
    if (!tools || tools.querySelector(".logged_in_as")) {
      return;
    }

    var links = tools.querySelectorAll("a");
    for (var i = 0; i < links.length; i++) {
      var link = links[i];
      if (link.querySelector("i.fa")) {
        continue;
      }

      var href = link.getAttribute("href") || "";
      var iconClass = "";
      if (href.indexOf("/cgi/register") !== -1) {
        iconClass = "fa fa-user-plus";
      } else if (href.indexOf("/cgi/users/home") !== -1) {
        iconClass = "fa fa-sign-in";
      }

      if (iconClass) {
        var icon = document.createElement("i");
        icon.className = iconClass;
        icon.setAttribute("aria-hidden", "true");
        link.insertBefore(icon, link.firstChild);
      }
    }
  }

  function initBackLink() {
    var backLink = document.getElementById("page-back-link");
    var backBar = backLink ? backLink.closest(".page-back-bar") : null;
    if (!backLink || !backBar) {
      return;
    }

    var isUsersHome = window.location.pathname.indexOf("/cgi/users/home") === 0;
    var isLoggedIn =
      window.eprints_logged_in === true ||
      !!document.querySelector("#navbar .navbar-user .logged_in_as");

    if (!isUsersHome || !isLoggedIn) {
      return;
    }

    backBar.classList.add("is-visible");

    backLink.addEventListener("click", function (event) {
      if (event.metaKey || event.ctrlKey || event.shiftKey || event.altKey) {
        return;
      }
      if (window.history.length > 1 && document.referrer) {
        try {
          var refUrl = new URL(document.referrer, window.location.href);
          if (
            refUrl.origin === window.location.origin &&
            refUrl.href !== window.location.href
          ) {
            event.preventDefault();
            window.history.back();
          }
        } catch (err) {
          /* Fall back to href navigation */
        }
      }
    });
  }

  function initAuthEnhancements() {
    var loginUser = document.getElementById("login_username");
    if (loginUser && !loginUser.getAttribute("placeholder")) {
      loginUser.setAttribute("placeholder", "Masukkan nama pengguna");
    }

    var loginPass = document.getElementById("login_password");
    if (loginPass && !loginPass.getAttribute("placeholder")) {
      loginPass.setAttribute("placeholder", "••••••••");
    }

    var regForm = document.querySelector('form[action$="/cgi/register"]');
    if (regForm) {
      var placeholders = {
        c1_name_honourific: "Gelar (opsional)",
        c1_name_given: "Masukkan nama depan",
        c1_name_family: "Masukkan nama keluarga",
        c1_newemail: "nama@uym.ac.id",
        c1_username: "Masukkan nama pengguna",
        c1_newpassword: "Buat kata sandi",
      };
      for (var fieldId in placeholders) {
        if (Object.prototype.hasOwnProperty.call(placeholders, fieldId)) {
          var input = document.getElementById(fieldId);
          if (input && !input.getAttribute("placeholder")) {
            input.setAttribute("placeholder", placeholders[fieldId]);
          }
        }
      }

      if (!regForm.querySelector(".auth-switch")) {
        var switchP = document.createElement("p");
        switchP.className = "auth-switch";
        switchP.innerHTML =
          'Sudah punya akun? <a href="/cgi/users/home">Masuk</a>';
        regForm.appendChild(switchP);
      }
    }
  }

  function initNavbar() {
    initActiveNav();
    initBrowseDropdown();
    initAccountMenu();
    initAuthButtonIcons();
    initMobileBurger();
    initBackLink();
    initAuthEnhancements();
  }

  if (document.readyState === "loading") {
    document.addEventListener("DOMContentLoaded", initNavbar);
  } else {
    initNavbar();
  }
})();
