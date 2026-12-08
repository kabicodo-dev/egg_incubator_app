/* SmartHatch footer: one-time, viewport-triggered entrance animations + smooth Back-to-top.
   Pure vanilla JS. Animations are CSS; this only toggles a class once.
   - Footer is fully visible by default; if JS/reduced-motion, nothing is hidden.
   - IntersectionObserver adds `sh-visible` once, then disconnects (never restarts).
   - Respects prefers-reduced-motion.
   - Back-to-top returns to scrollY 0, which is an existing scroll-snap point. */
(function () {
  "use strict";

  var reduceMotion =
    typeof window.matchMedia === "function" &&
    window.matchMedia("(prefers-reduced-motion: reduce)").matches;

  /* ---------- One-time viewport-triggered footer reveal ---------- */
  var footer = document.querySelector(".website-footer");
  if (footer) {
    if (reduceMotion || !("IntersectionObserver" in window)) {
      footer.classList.add("sh-visible");
    } else {
      var revealed = false;
      var observer = new IntersectionObserver(
        function (entries) {
          for (var i = 0; i < entries.length; i++) {
            if (entries[i].isIntersecting && !revealed) {
              revealed = true;
              footer.classList.add("sh-visible");
              observer.disconnect();
              return;
            }
          }
        },
        { root: null, threshold: 0.12, rootMargin: "0px 0px -8% 0px" }
      );
      observer.observe(footer);
    }
  }

  /* ---------- Back to top ---------- */
  var topLink = document.getElementById("back-to-top");
  if (topLink) {
    topLink.addEventListener("click", function (event) {
      event.preventDefault();
      var reduce =
        typeof window.matchMedia === "function" &&
        window.matchMedia("(prefers-reduced-motion: reduce)").matches;
      window.scrollTo({ top: 0, left: 0, behavior: reduce ? "auto" : "smooth" });
    });
  }
})();
