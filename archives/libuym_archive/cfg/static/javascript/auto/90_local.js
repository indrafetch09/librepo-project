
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
document.observe("dom:loaded", function () {
  if (typeof eprints_logged_in_usertype !== "undefined" &&
      eprints_logged_in_usertype === "user") {
    var bar = document.querySelector(".ep_import_bar");
    if (bar) { bar.style.display = "none"; }
  }
});

